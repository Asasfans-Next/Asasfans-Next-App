import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';
import '../application/main_account_providers.dart';
import '../domain/main_account.dart';
import 'main_account_tile.dart';
import 'tappo_card.dart';

enum _Mode { login, register, reset }

/// Native sign-in, registration, email binding and password reset for the
/// dynamic_asoul account. An account without a verified email can only bind
/// one or sign out.
class MainAccountPage extends ConsumerStatefulWidget {
  const MainAccountPage({super.key});
  @override
  ConsumerState<MainAccountPage> createState() => _MainAccountPageState();
}

class _MainAccountPageState extends ConsumerState<MainAccountPage> {
  var _mode = _Mode.login;
  final _account = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  String? _codeSentTo;
  String? _signupSentTo;
  bool _resetSent = false;
  bool _changingEmail = false;
  String? _notice;
  String? _formError;
  bool _showPassword = false;

  /// Seconds before another code may be requested.
  int _cooldown = 0;

  /// A code request is running: it solves a proof of work first, which can
  /// take seconds, so the spinner sits on the code button.
  bool _sending = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // An address verified on the website reaches this device here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final account = ref.read(mainAccountControllerProvider);
      if (mounted && !account.loading && account.session?.user.email == null) {
        if (account.session != null) account.refresh(_chooseImport);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    for (final controller in [
      _account,
      _username,
      _email,
      _password,
      _confirm,
      _code,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool> _chooseImport() => showAppConfirm(
    context,
    title: '本机收藏的歌',
    confirmLabel: '把它们带进这个账号',
    cancelLabel: '从空白开始',
    barrierDismissible: false,
  );

  void _clearSecrets() {
    _password.clear();
    _confirm.clear();
    _code.clear();
  }

  /// Applies [done] when the action succeeded; the controller reports failures.
  Future<void> _act(Future<bool> Function() action, VoidCallback done) async {
    setState(() {
      _notice = null;
      _formError = null;
    });
    if (await action() && mounted) setState(done);
  }

  void _startCooldown() {
    _ticker?.cancel();
    _cooldown = 60;
    // Counted from the clock, not from ticks: a phone that puts the app
    // to sleep while the mail is read stops the ticks, not the time.
    final until = DateTime.now().add(const Duration(seconds: 60));
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      final left = until.difference(DateTime.now()).inMilliseconds;
      setState(() => _cooldown = left <= 0 ? 0 : (left / 1000).ceil());
      if (_cooldown <= 0) timer.cancel();
    });
  }

  void _switch(_Mode mode) => setState(() {
    _mode = mode;
    _resetSent = false;
    _notice = null;
    _formError = null;
  });

  bool _matching() {
    if (_password.text == _confirm.text) return true;
    setState(() => _formError = '两次输入的密码不一致');
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(mainAccountControllerProvider);
    final session = account.session;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppPageBar(title: Text('账号')),
      body: Builder(
        builder: (context) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: AutofillGroup(
              child: ListView(
                padding: pageInsets(context, top: 8),
                children: [
                  if (account.loading)
                    const AppLoading.section(height: 200)
                  else if (session == null)
                    _card(_signIn(account.busy))
                  else ...[
                    if (session.user.email != null)
                      _card(_accountSummary(session.user, account.busy)),
                    // Under the button that opens it.
                    if (session.user.email == null || _changingEmail) ...[
                      if (session.user.email != null)
                        const SizedBox(height: AppTokens.itemGap),
                      _card(_bindEmail(session.user, account.busy)),
                    ],
                    if (session.user.email != null) ...[
                      const SizedBox(height: AppTokens.itemGap),
                      const TappoCard(),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) => AppCard(
    padding: const EdgeInsets.all(AppTokens.cardPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: children,
    ),
  );

  /// The failure or the last confirmation, inside the form it belongs to.
  Widget? _message() {
    final account = ref.read(mainAccountControllerProvider);
    final error = _formError ?? account.error;
    final text = error ?? _notice;
    if (text == null) return null;
    final colors = Theme.of(context).colorScheme;
    final color = error != null ? colors.error : colors.onSurfaceVariant;
    return Semantics(
      liveRegion: true,
      child: _status(
        error != null ? AppIcons.error : AppIcons.confirmed,
        text,
        color,
      ),
    );
  }

  Widget _status(IconData icon, String text, Color color) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: color),
          ),
        ),
      ],
    ),
  );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool secret = false,
    TextInputType? keyboard,
    Iterable<String>? autofill,
    int? maxLength,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final suffix = secret
        ? AppButton.icon(
            tooltip: _showPassword ? '隐藏密码' : '显示密码',
            onPressed: () => setState(() => _showPassword = !_showPassword),
            icon: Icon(
              _showPassword ? AppIcons.hidePassword : AppIcons.showPassword,
              color: colors.onSurfaceVariant,
            ),
          )
        : trailing;
    return TextField(
      controller: controller,
      obscureText: secret && !_showPassword,
      keyboardType: keyboard,
      autofillHints: autofill,
      maxLength: maxLength,
      inputFormatters: keyboard == TextInputType.number
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      style: theme.textTheme.bodyLarge,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: label,
        hintStyle: theme.textTheme.bodyLarge?.copyWith(
          color: colors.onSurfaceVariant,
        ),
        counterText: '',
        constraints: const BoxConstraints(minHeight: 52),
        contentPadding: const EdgeInsets.fromLTRB(0, 14, 12, 14),
        // 16 in and, with the decorator's own 4, 12 before the text.
        prefixIconConstraints: const BoxConstraints(),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: Icon(icon, size: 20),
        ),
        prefixIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? colors.primary
              : colors.onSurfaceVariant,
        ),
        suffixIconConstraints: const BoxConstraints(),
        // One node for the field's own button, as AppSearchField has it.
        suffixIcon: suffix == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 4),
                child: MergeSemantics(child: suffix),
              ),
      ),
    );
  }

  /// A code field with its send button inside, counting down after a send.
  Widget _codeField(bool busy, bool sent, Future<void> Function() send) {
    final waiting = busy || _cooldown > 0;
    return _field(
      _code,
      '邮箱验证码',
      AppIcons.verificationCode,
      keyboard: TextInputType.number,
      maxLength: 6,
      trailing: AppButton(
        onPressed: waiting
            ? null
            : () async {
                setState(() => _sending = true);
                await send();
                if (mounted) setState(() => _sending = false);
              },
        child: _sending
            ? const AppLoading.inline()
            : Text(
                _cooldown > 0
                    ? '$_cooldown 秒'
                    : sent
                    ? '重新发送'
                    : '发送验证码',
                style: TextStyle(
                  color: waiting ? null : Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
      ),
    );
  }

  /// The form's one main action, the width of the form.
  Widget _primary(String label, bool busy, VoidCallback onPressed) =>
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: AppButton(
          primary: true,
          onPressed: busy ? null : onPressed,
          child: busy && !_sending
              ? const AppLoading.inline(size: 20)
              : Text(label),
        ),
      );

  Widget _link(String label, VoidCallback? onPressed) => Center(
    child: AppButton(onPressed: onPressed, child: Text(label)),
  );

  List<Widget> _signIn(bool busy) {
    final controller = ref.read(mainAccountControllerProvider);
    final message = _message();
    if (_mode == _Mode.reset) {
      return [
        _title('重设密码'),
        _field(
          _account,
          '用户名或邮箱',
          AppIcons.user,
          autofill: [AutofillHints.username],
        ),
        _codeField(
          busy,
          _resetSent,
          () => _act(
            () => controller.requestPasswordReset(_account.text.trim()),
            () {
              _resetSent = true;
              _startCooldown();
              _notice = '如果该账号已绑定邮箱，验证码已发送到邮箱';
            },
          ),
        ),
        _field(
          _password,
          '新密码',
          AppIcons.password,
          secret: true,
          autofill: [AutofillHints.newPassword],
        ),
        _field(_confirm, '确认新密码', AppIcons.password, secret: true),
        ?message,
        _primary('重设密码', busy, () {
          if (!_matching()) return;
          _act(
            () => controller.confirmPasswordReset(
              _account.text.trim(),
              _code.text.trim(),
              _password.text,
            ),
            () {
              _clearSecrets();
              _resetSent = false;
              _mode = _Mode.login;
              _notice = '密码已重设，请用新密码登录';
            },
          );
        }),
        _link('返回登录', busy ? null : () => _switch(_Mode.login)),
      ];
    }
    final register = _mode == _Mode.register;
    return [
      AppSegments<_Mode>(
        values: const [_Mode.login, _Mode.register],
        labelOf: (mode) => mode == _Mode.login ? '登录' : '注册',
        selected: _mode,
        onChanged: busy ? null : _switch,
      ),
      if (register) ...[
        _field(
          _username,
          '用户名',
          AppIcons.user,
          autofill: [AutofillHints.newUsername],
        ),
        _field(
          _email,
          '邮箱',
          AppIcons.email,
          keyboard: TextInputType.emailAddress,
          autofill: [AutofillHints.email],
        ),
        _codeField(busy, _signupSentTo != null, () {
          final email = _email.text.trim();
          return _act(() => controller.sendRegistrationCode(email), () {
            _signupSentTo = email;
            _startCooldown();
            _notice = '验证码已发送到 $email';
          });
        }),
        _field(
          _password,
          '密码',
          AppIcons.password,
          secret: true,
          autofill: [AutofillHints.newPassword],
        ),
        _field(_confirm, '确认密码', AppIcons.password, secret: true),
        ?message,
        _primary('注册', busy, () {
          if (!_matching()) return;
          _act(
            () => controller.register(
              _username.text.trim(),
              _email.text.trim(),
              _code.text.trim(),
              _password.text,
              _chooseImport,
            ),
            () {
              _clearSecrets();
              _signupSentTo = null;
            },
          );
        }),
      ] else ...[
        _field(
          _account,
          '用户名或邮箱',
          AppIcons.user,
          autofill: [AutofillHints.username],
        ),
        _field(
          _password,
          '密码',
          AppIcons.password,
          secret: true,
          autofill: [AutofillHints.password],
        ),
        ?message,
        _primary(
          '登录',
          busy,
          () => _act(
            () => controller.login(
              _account.text.trim(),
              _password.text,
              _chooseImport,
            ),
            _clearSecrets,
          ),
        ),
        _link('忘记密码', busy ? null : () => _switch(_Mode.reset)),
      ],
    ];
  }

  List<Widget> _bindEmail(MainUser user, bool busy) {
    final controller = ref.read(mainAccountControllerProvider);
    final replacing = user.email != null;
    final message = _message();
    Future<void> send() {
      final email = _email.text.trim();
      return _act(
        () => controller.sendEmailCode(
          email,
          currentPassword: replacing ? _password.text : null,
        ),
        () {
          _codeSentTo = email;
          _startCooldown();
          _notice = '验证码已发送到 $email，10 分钟内有效';
        },
      );
    }

    return [
      _title(replacing ? '更换邮箱' : '绑定邮箱'),
      if (!replacing)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '账号 ${user.username} 需要绑定邮箱，用于同步收藏和找回密码。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      _field(
        _email,
        '邮箱',
        AppIcons.email,
        keyboard: TextInputType.emailAddress,
        autofill: [AutofillHints.email],
      ),
      if (replacing)
        _field(
          _password,
          '当前密码',
          AppIcons.password,
          secret: true,
          autofill: [AutofillHints.password],
        ),
      _codeField(busy, _codeSentTo != null, send),
      ?message,
      _primary('完成绑定', busy, () {
        // The code binds the address it was sent to, not what the field
        // says now.
        if (_codeSentTo case final sent? when _email.text.trim() != sent) {
          setState(() {
            _notice = null;
            _formError = '邮箱已修改，请重新获取验证码';
          });
          return;
        }
        _act(
          () => controller.verifyEmail(_code.text.trim(), _chooseImport),
          () {
            _clearSecrets();
            _codeSentTo = null;
            _changingEmail = false;
            _notice = '邮箱已绑定';
          },
        );
      }),
      if (!replacing) _link('退出登录', busy ? null : controller.logout),
    ];
  }

  List<Widget> _accountSummary(MainUser user, bool busy) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final controller = ref.read(mainAccountControllerProvider);
    final sync = ref.watch(collectionSyncProvider);
    final (icon, status) = sync == null
        ? (null, null)
        : sync.busy
        ? (AppIcons.sync, '正在同步收藏的歌…')
        : sync.error != null
        ? (AppIcons.error, sync.error)
        : sync.syncedAt == null
        ? (null, null)
        : sync.unknownCount > 0
        ? (AppIcons.syncPending, '${sync.unknownCount} 项收藏等待云端收录')
        : (AppIcons.synced, '收藏的歌已同步');
    final message = _changingEmail ? null : _message();
    return [
      Row(
        children: [
          AccountAvatar(name: user.username, size: 56),
          const SizedBox(width: AppTokens.rowLeadingGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  user.email!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      if (icon != null && status != null)
        _status(
          icon,
          status,
          sync?.error != null ? colors.error : colors.onSurfaceVariant,
        ),
      ?message,
      _primary('同步收藏', sync == null || sync.busy, () => sync?.sync()),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: AppButton(
              tonal: true,
              selected: _changingEmail,
              onPressed: busy
                  ? null
                  : () => setState(() {
                      _changingEmail = !_changingEmail;
                      _codeSentTo = null;
                      _notice = null;
                      _formError = null;
                    }),
              child: Text(_changingEmail ? '取消更换' : '更换邮箱'),
            ),
          ),
          Expanded(
            child: AppButton(
              tonal: true,
              onPressed: busy ? null : controller.logout,
              child: const Text('退出登录'),
            ),
          ),
        ],
      ),
    ];
  }
}
