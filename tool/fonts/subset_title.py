#!/usr/bin/env python3
"""Subset and rename Douyin Sans Bold for Asasfans Next root page titles.

Source:
  DouyinSans/DouyinSansBold.ttf from https://github.com/bytedance/fonts
  (Version 1.01, SHA-256:
  fbecfacdfac33982774e301073a8d357a09c698cd3134bb6ddec0f5bfc268fa1).

License:
  SIL Open Font License 1.1 (full text in assets/fonts/DouyinSans-OFL.txt).
  The upstream Reserved Font Names are "Douyin", "抖音", and "抖音美好".
  Under the OFL, this modified subset cannot use any Reserved Font Name as its
  font name, so the family, full, and unique names are renamed to
  "Asasfans Title" and the PostScript name to "AsasfansTitle-Bold". All
  copyright, trademark, and license name records are preserved.

Why GSUB is stripped:
  The upstream font's GSUB table is structurally corrupted and cannot be parsed
  by fontTools. It only holds vertical substitution rules unused by horizontal
  titles, so GSUB (together with vertical metric tables vhea and vmtx) is
  removed before subsetting.

Output format:
  TrueType (.ttf), because Flutter does not load woff2 fonts. The character set
  is read directly from AppTheme.titleGlyphs in lib/app/theme/app_theme.dart.

How to regenerate:
  python3 -m venv "$TMPDIR/ft"
  "$TMPDIR/ft/bin/pip" install fonttools
  "$TMPDIR/ft/bin/python" tool/fonts/subset_title.py \\
      /path/to/DouyinSansBold.ttf assets/fonts/asasfans_title.ttf
"""

from __future__ import annotations

import argparse
import re
import sys
import tempfile
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

REPO_ROOT = Path(__file__).resolve().parents[2]
APP_THEME_PATH = REPO_ROOT / "lib/app/theme/app_theme.dart"

FAMILY_NAME = "Asasfans Title"
POSTSCRIPT_NAME = "AsasfansTitle-Bold"
STRIP_TABLES = ("GSUB", "vhea", "vmtx")
IDENTIFYING_NAME_IDS = (1, 3, 4, 6, 16)
RESERVED_NAMES = ("douyin", "抖音", "抖音美好")


def read_title_glyphs(theme_path: Path) -> str:
    """Extract AppTheme.titleGlyphs from app_theme.dart."""
    source = theme_path.read_text(encoding="utf-8")
    match = re.search(
        r"static\s+const\s+(?:String\s+)?titleGlyphs\s*=\s*"
        r"((?:(?:'[^']*'|\"[^\"]*\")\s*)+);",
        source,
    )
    if match is None:
        raise ValueError(f"Could not find titleGlyphs in {theme_path}")
    parts = [
        single or double
        for single, double in re.findall(r"'([^']*)'|\"([^\"]*)\"", match.group(1))
    ]
    glyphs = "".join(parts)
    if not glyphs:
        raise ValueError(f"titleGlyphs is empty in {theme_path}")
    return glyphs


def rename_font(font: TTFont) -> None:
    """Replace identifying name records while keeping copyright and license."""
    name_table = font["name"]
    for record in list(name_table.names):
        if record.nameID in (1, 3, 4, 16):
            name_table.setName(
                FAMILY_NAME,
                record.nameID,
                record.platformID,
                record.platEncID,
                record.langID,
            )
        elif record.nameID == 6:
            name_table.setName(
                POSTSCRIPT_NAME,
                record.nameID,
                record.platformID,
                record.platEncID,
                record.langID,
            )


def verify_font(font: TTFont, glyphs: str) -> None:
    """Verify every requested glyph is present and reserved names are absent."""
    cmap = font.getBestCmap() or {}
    missing = [ch for ch in dict.fromkeys(glyphs) if ord(ch) not in cmap]
    if missing:
        raise ValueError(f"Source font is missing glyphs: {''.join(missing)}")

    for record in font["name"].names:
        if record.nameID not in IDENTIFYING_NAME_IDS:
            continue
        value = record.toUnicode().casefold()
        for reserved in RESERVED_NAMES:
            if reserved in value:
                raise ValueError(
                    f"Reserved name {reserved!r} remained in nameID "
                    f"{record.nameID}: {record.toUnicode()!r}"
                )


def build_subset(source: Path, output: Path, glyphs: str) -> int:
    """Strip GSUB, subset to glyphs, rename under OFL, and write TTF."""
    with tempfile.TemporaryDirectory() as tmp_dir:
        stripped_path = Path(tmp_dir) / "stripped.ttf"
        raw = TTFont(str(source), lazy=True)
        for tag in STRIP_TABLES:
            if tag in raw:
                del raw[tag]
        raw.save(str(stripped_path))
        raw.close()

        options = subset.Options()
        options.name_IDs = ["*"]
        options.name_languages = ["*"]
        options.name_legacy = True
        options.flavor = None

        font = subset.load_font(str(stripped_path), options)
        try:
            subsetter = subset.Subsetter(options=options)
            subsetter.populate(text=glyphs)
            subsetter.subset(font)
            rename_font(font)
            verify_font(font, glyphs)
            output.parent.mkdir(parents=True, exist_ok=True)
            subset.save_font(font, str(output), options)
        finally:
            font.close()

    return output.stat().st_size


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Subset Douyin Sans Bold to AppTheme.titleGlyphs as TTF.",
    )
    parser.add_argument("source", type=Path, help="Path to DouyinSansBold.ttf")
    parser.add_argument("output", type=Path, help="Output TTF path")
    args = parser.parse_args(argv)

    glyphs = read_title_glyphs(APP_THEME_PATH)
    size = build_subset(args.source, args.output, glyphs)
    unique_count = len(dict.fromkeys(glyphs))
    print(f"Wrote {args.output} ({unique_count} glyphs, {size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
