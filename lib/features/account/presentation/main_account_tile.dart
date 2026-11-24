import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_pressable.dart';
import '../../../shared/widgets/member_tone.dart';
import '../application/main_account_providers.dart';

/// The account at the top of 我的: who is signed in and whether the
/// collection is in sync, or a way to sign in.
class MainAccountCard extends ConsumerWidget {
  const MainAccountCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final account = ref.watch(mainAccountControllerProvider);
    final sync = ref.watch(collectionSyncProvider);
    final user = account.session?.user;
    final unbound = user != null && user.email == null;
    void open() => context.go('/mine/account');
    final detail = user == null
        ? null
        : unbound
        ? '需要绑定邮箱'
        : sync?.busy == true
        ? '正在同步收藏…'
        : sync?.error ?? user.email;
    final login = user == null && !account.loading;
    final button = AppButton(
      primary: true,
      onPressed: open,
      child: const Text('登录 / 注册'),
    );
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppPressable(
        radius: AppTokens.cardRadius,
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // The button keeps to the name's line while both fit; large
              // text on a narrow card puts it underneath, so 未登录 is never
              // squeezed out.
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final stacked = login && constraints.maxWidth < 92 + 146 * scale;
              final row = Row(
                children: [
                  AccountAvatar(name: user?.username, size: 48),
                  const SizedBox(width: AppTokens.rowLeadingGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.loading ? '' : user?.username ?? '未登录',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: unbound || sync?.error != null
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              fontWeight: unbound ? FontWeight.w600 : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (login && !stacked)
                    button
                  else if (!login)
                    Icon(
                      AppIcons.disclosure,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              );
              if (!stacked) return row;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [row, const SizedBox(height: 12), button],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A round mark for the account: the name's first character on the
/// support colour, or a person outline while signed out.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, this.name, this.size = 48});
  final String? name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = MemberTone.of('嘉然', theme.brightness);
    final initial = name?.characters.firstOrNull?.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: initial == null
              ? theme.colorScheme.surfaceContainerHigh
              : tone.wash,
        ),
        child: initial == null
            ? Icon(
                AppIcons.user,
                size: size * .5,
                color: theme.colorScheme.onSurfaceVariant,
              )
            : Text(
                initial,
                // Initial glyph scales proportionally to the circular avatar size.
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: size * .42,
                  fontWeight: FontWeight.w700,
                  color: tone.text,
                  height: 1,
                ),
              ),
      ),
    );
  }
}
