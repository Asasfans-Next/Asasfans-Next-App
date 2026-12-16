#!/usr/bin/env python3
"""Mirror release files to the download CDN (DogeCloud object storage).

    python3 tool/publish_cdn.py --version 3.1.6 [--dry-run] dist

Every regular file in the directory except *.sha256 goes to
<prefix>/shell/v<version>/<sha16>/<file name>, <sha16> being the first 16 hex
digits of its SHA-256: a rebuilt file always gets a new URL, so objects are
cached as immutable.

Environment (empty values count as unset, as unset GitHub secrets arrive empty):
    DOGE_ACCESS_KEY, DOGE_SECRET_KEY, DOGE_BUCKET   none set: warn and exit 0; some set: fail
    CDN_PREFIX          key prefix in the bucket, default "asasfans"
    ASASFANS_CDN_BASE   public URL of the prefix, default https://dl.len5010.top/asasfans

Uploads with the `aws` CLI using a temporary key limited to `<bucket>:<prefix>/*`,
reads every file back through the CDN by Content-Length, then queues a prefetch
(a failed prefetch only warns). --dry-run needs no network or credentials.
"""
from __future__ import annotations

import argparse
import hashlib
import hmac
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

DOGE_API = "https://api.dogecloud.com"
DOGE_VARS = ("DOGE_ACCESS_KEY", "DOGE_SECRET_KEY", "DOGE_BUCKET")
DEFAULT_PREFIX = "asasfans"
DEFAULT_CDN_BASE = "https://dl.len5010.top/asasfans"
VERSION = re.compile(r"^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$")
CONTENT_ID_LEN = 16
CACHE_CONTROL = "public, max-age=31536000, immutable"
CONTENT_TYPES = {
    ".apk": "application/vnd.android.package-archive",
    ".exe": "application/vnd.microsoft.portable-executable",
    ".zip": "application/zip",
}  # anything else, such as .ipa, goes up as application/octet-stream
# COS rejects parts that upload too slowly (UserNetworkTooSlow); from distant
# runners, aws's default ten 8 MB parts at once crawl, so send fewer, smaller parts.
FILE_CONCURRENCY = 2
FILE_CHUNK = "5MB"
RETRY_PAUSES = (10, 30)
VERIFY_ROUNDS = 5
VERIFY_WAIT_S = 30
USER_AGENT = "AsasfansNext-release (+https://github.com/Asasfans-Next/Asasfans-Next-App)"


class CdnError(Exception):
    pass


def env_value(key: str) -> str:
    return (os.environ.get(key) or "").strip()


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def doge_call(path: str, body: str, kind: str) -> dict:
    """POST to the DogeCloud API and return `data`; a code other than 200 raises."""
    sign = hmac.new(env_value("DOGE_SECRET_KEY").encode(), f"{path}\n{body}".encode(), hashlib.sha1).hexdigest()
    req = urllib.request.Request(DOGE_API + path, data=body.encode(), method="POST", headers={
        "Content-Type": kind, "Authorization": f"TOKEN {env_value('DOGE_ACCESS_KEY')}:{sign}"})
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            payload = json.loads(res.read())
    except urllib.error.HTTPError as e:
        raise CdnError(f"DogeCloud {path}: HTTP {e.code} {e.read().decode(errors='replace')[:300]}") from None
    except (urllib.error.URLError, TimeoutError, ValueError) as e:
        raise CdnError(f"DogeCloud {path}: {e}") from None
    if not isinstance(payload, dict) or payload.get("code") != 200:
        code, msg = (payload.get("code"), payload.get("msg")) if isinstance(payload, dict) else (None, payload)
        raise CdnError(f"DogeCloud {path}: code {code} {msg}")
    data = payload.get("data")
    return data if isinstance(data, dict) else {}


def upload_target(prefix: str) -> dict[str, str]:
    """Temporary S3 credentials and the bucket's S3 name and endpoint."""
    bucket = env_value("DOGE_BUCKET")
    body = json.dumps({"channel": "OSS_UPLOAD", "scopes": [f"{bucket}:{prefix}/*"], "ttl": 7200})
    data = doge_call("/auth/tmp_token.json", body, "application/json")
    creds = data.get("Credentials") or {}
    match = next((b for b in data.get("Buckets") or [] if isinstance(b, dict) and b.get("name") == bucket), {})
    target = {
        "key_id": creds.get("accessKeyId"), "secret": creds.get("secretAccessKey"),
        "token": creds.get("sessionToken"), "bucket": match.get("s3Bucket"), "endpoint": match.get("s3Endpoint"),
    }
    missing = [k for k, v in target.items() if not v]
    if missing:
        raise CdnError(f"DogeCloud tmp_token: no {', '.join(missing)} for bucket {bucket!r}")
    # Tencent COS signs with its own region and refuses path-style requests.
    found = re.match(r"^https?://cos\.([a-z0-9-]+)\.myqcloud\.com/?$", target["endpoint"])
    target["region"] = found.group(1) if found else "automatic"
    return target


def aws_env(target: dict[str, str], config: Path) -> dict[str, str]:
    config.write_text("\n".join([
        "[default]", "s3 =", "    addressing_style = virtual", "    preferred_transfer_client = classic",
        f"    max_concurrent_requests = {FILE_CONCURRENCY}", f"    multipart_chunksize = {FILE_CHUNK}", ""]))
    env = {k: v for k, v in os.environ.items() if k not in ("AWS_PROFILE", "AWS_SESSION_TOKEN")}
    env.update({
        "AWS_ACCESS_KEY_ID": target["key_id"], "AWS_SECRET_ACCESS_KEY": target["secret"],
        "AWS_SESSION_TOKEN": target["token"], "AWS_DEFAULT_REGION": target["region"], "AWS_REGION": target["region"],
        # Recent aws-cli v2 adds CRC checksums that COS rejects.
        "AWS_REQUEST_CHECKSUM_CALCULATION": "when_required", "AWS_RESPONSE_CHECKSUM_VALIDATION": "when_required",
        "AWS_EC2_METADATA_DISABLED": "true", "AWS_CONFIG_FILE": str(config),
    })
    return env


def upload(target: dict[str, str], local: Path, key: str, dry_run: bool) -> None:
    kind = CONTENT_TYPES.get(local.suffix.lower(), "application/octet-stream")
    cmd = ["aws", "s3", "cp", str(local), f"s3://{target['bucket']}/{key}", "--cache-control", CACHE_CONTROL,
           "--content-type", kind, "--endpoint-url", target["endpoint"], "--only-show-errors"]
    print(f"upload {local.name} -> {key}", flush=True)
    if dry_run:
        print("  " + shlex.join(cmd), flush=True)
        return
    for pause in (*RETRY_PAUSES, None):
        with tempfile.TemporaryDirectory(prefix="aws-") as tmp:
            code = subprocess.run(cmd, env=aws_env(target, Path(tmp) / "config"), check=False).returncode
        if code == 0:
            return
        if pause is None:
            raise CdnError(f"aws s3 cp {local.name} failed with exit code {code}")
        print(f"::warning::aws s3 cp {local.name} failed with exit code {code}; again in {pause}s", flush=True)
        time.sleep(pause)


def served_length(url: str) -> str | None:
    """Content-Length from HEAD, or the total from a one-byte range request when HEAD has none."""
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=60) as res:
        length = res.headers.get("Content-Length")
    if length is not None:
        return length
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Range": "bytes=0-0"})
    with urllib.request.urlopen(req, timeout=60) as res:
        found = re.fullmatch(r"bytes 0-0/(\d+)", (res.headers.get("Content-Range") or "").strip())
        return found.group(1) if res.status == 206 and found else res.headers.get("Content-Length")


def verify(files: dict[str, Path]) -> None:
    """Read every URL back until each serves the uploaded size, or raise after VERIFY_ROUNDS rounds."""
    pending = dict(files)
    for attempt in range(1, VERIFY_ROUNDS + 1):
        problems: dict[str, str] = {}
        for url, local in pending.items():
            try:
                length = served_length(url)
            except (urllib.error.URLError, TimeoutError, OSError) as e:
                problems[url] = str(e)
                continue
            if length != str(local.stat().st_size):
                problems[url] = f"Content-Length {length}, expected {local.stat().st_size}"
        if not problems:
            print(f"CDN serves all {len(files)} file(s)", flush=True)
            return
        pending = {url: pending[url] for url in problems}
        if attempt < VERIFY_ROUNDS:
            print(f"CDN check {attempt}/{VERIFY_ROUNDS}: {len(problems)} not right yet; again in {VERIFY_WAIT_S}s",
                  flush=True)
            time.sleep(VERIFY_WAIT_S)
    raise CdnError("the CDN does not serve the uploaded files: " +
                   "; ".join(f"{url}: {why}" for url, why in problems.items()))


def main() -> int:
    ap = argparse.ArgumentParser(description="Mirror release files to the download CDN.")
    ap.add_argument("--version", required=True, help="release version, with or without a leading v")
    ap.add_argument("--dry-run", action="store_true", help="print the aws commands and URLs; no network")
    ap.add_argument("dir", type=Path, help="directory holding the release files")
    args = ap.parse_args()
    prefix = (env_value("CDN_PREFIX") or DEFAULT_PREFIX).strip("/")
    base = env_value("ASASFANS_CDN_BASE") or DEFAULT_CDN_BASE
    try:
        version = args.version.strip().removeprefix("v")
        if not VERSION.match(version):
            raise CdnError(f"not a version: {args.version!r}")
        present = [k for k in DOGE_VARS if env_value(k)]
        if present and len(present) < len(DOGE_VARS):
            raise CdnError(f"DogeCloud credentials are partly set; missing "
                           f"{', '.join(k for k in DOGE_VARS if k not in present)}")
        if not present and not args.dry_run:
            print(f"::warning::{', '.join(DOGE_VARS)} not set; skipping the CDN upload", flush=True)
            return 0
        if not args.dir.is_dir():
            raise CdnError(f"{args.dir} is not a directory")
        files = sorted(p for p in args.dir.iterdir() if p.is_file() and not p.name.endswith(".sha256"))
        if not files:
            raise CdnError(f"{args.dir} has no files to upload")
        if args.dry_run:
            target = {"bucket": "<s3Bucket>", "endpoint": "<s3Endpoint>"}
        else:
            if shutil.which("aws") is None:
                raise CdnError("the aws CLI is not installed")
            target = upload_target(prefix)
        urls: dict[str, Path] = {}
        for local in files:
            rel = f"shell/v{version}/{sha256_of(local)[:CONTENT_ID_LEN]}/{local.name}"
            upload(target, local, f"{prefix}/{rel}", args.dry_run)
            urls[f"{base.rstrip('/')}/{urllib.parse.quote(rel, safe='/')}"] = local
        print(f"{'would upload' if args.dry_run else 'uploaded'} {len(files)} file(s):", *urls, sep="\n  ",
              flush=True)
        if args.dry_run:
            return 0
        verify(urls)
    except CdnError as e:
        print(f"::error::publish_cdn: {e}", flush=True)
        return 1
    try:
        body = urllib.parse.urlencode({"rtype": "prefetch", "urls": json.dumps(list(urls))})
        doge_call("/cdn/refresh/add.json", body, "application/x-www-form-urlencoded")
        print(f"CDN prefetch queued for {len(urls)} URL(s)", flush=True)
    except CdnError as e:
        print(f"::warning::CDN prefetch failed: {e}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
