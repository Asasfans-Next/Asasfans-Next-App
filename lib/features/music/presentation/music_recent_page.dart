import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_states.dart';

class MusicRecentPage extends StatelessWidget {
  const MusicRecentPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: const AppPageBar(title: Text('最近播放')),
    body: AppEmpty(
      icon: AppIcons.history,
      title: '登录后查看最近播放',
      detail: '每首听满 10 秒就会记到账号里，换设备也能看到。',
      actionLabel: '登录',
      onAction: () => context.push('/mine/account'),
    ),
  );
}
