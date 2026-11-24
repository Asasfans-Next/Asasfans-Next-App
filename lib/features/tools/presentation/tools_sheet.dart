import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_list.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/member_tone.dart';
import '../domain/community_tool.dart';

Future<void> showToolsSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const ToolsSheet());

class ToolsSheet extends ConsumerStatefulWidget {
  const ToolsSheet({super.key});
  @override
  ConsumerState<ToolsSheet> createState() => _ToolsSheetState();
}

class _ToolsSheetState extends ConsumerState<ToolsSheet> {
  /// Neighbouring rows take neighbouring support colours.
  static const _tones = ['嘉然', '乃琳', '贝拉', '心宜', '思诺', 'A-SOUL'];

  String _keyword = '';
  bool _opening = false;
  bool _openFailed = false;

  Future<void> _open(CommunityTool tool) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    final opened = await ref
        .read(externalLinkServiceProvider)
        .open(Uri.parse(tool.url));
    if (mounted) {
      setState(() {
        _opening = false;
        _openFailed = !opened;
      });
    }
  }

  void _search() {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    unawaited(router.push('/search'));
  }

  Widget _category(ToolCategory category, List<CommunityTool> tools) {
    final theme = Theme.of(context);
    return AppSection(
      margin: const EdgeInsets.only(top: 20),
      // The kind, and how many of it are shown.
      header: Row(
        spacing: 8,
        children: [
          Text(switch (category) {
            ToolCategory.content => '内容',
            ToolCategory.community => '社区',
            ToolCategory.utility => '实用工具',
          }, style: theme.textTheme.titleSmall),
          Text(
            '${tools.length}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: AppTheme.tabular,
            ),
          ),
        ],
      ),
      children: [
        for (final tool in tools)
          AppRow(
            leading: ToneBadge(
              icon: _toolIcon(tool.id),
              member: _tones[communityTools.indexOf(tool) % _tones.length],
            ),
            title: Text(
              tool.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              _address(tool),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: _opening ? null : () => _open(tool),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _keyword.trim().toLowerCase();
    final visible = communityTools
        .where(
          (tool) => '${tool.name} ${tool.id} ${_address(tool)}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppPanelHeader(title: '工具'),
        if (_openFailed)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '无法打开链接',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
        Expanded(
          child: ColoredBox(
            // The dialog is the cards' own white; the page colour sets them
            // apart. A phone's sheet stays glass behind them.
            color: MediaQuery.sizeOf(context).width >= AppTokens.expanded
                ? theme.scaffoldBackgroundColor
                : Colors.transparent,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                AppSection(
                  children: [
                    AppRow(
                      leading: const ToneBadge(
                        icon: AppIcons.search,
                        member: '嘉然',
                      ),
                      title: const Text('全局搜索'),
                      showChevron: true,
                      onTap: _search,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppSearchField(
                  // Scrolled away and back, the field still shows the filter.
                  value: _keyword,
                  hintText: '搜索工具',
                  maxLength: 100,
                  onChanged: (value) => setState(() {
                    _keyword = value;
                    _openFailed = false;
                  }),
                ),
                if (visible.isEmpty)
                  const AppEmpty(icon: AppIcons.noResults, title: '没有匹配的工具'),
                for (final category in ToolCategory.values)
                  if (visible.where((tool) => tool.category == category)
                      case final tools when tools.isNotEmpty)
                    _category(category, tools.toList()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Where a tool goes, as its address reads: the host without www, and the
/// path when there is one (two tools share len5010.top).
String _address(CommunityTool tool) {
  final uri = Uri.parse(tool.url);
  final path = uri.path.replaceFirst(RegExp(r'/$'), '');
  return '${uri.host.replaceFirst(RegExp(r'^www\.'), '')}$path';
}

IconData _toolIcon(String id) => switch (id) {
  'studio' => AppIcons.studio,
  'calendar' => AppIcons.calendar,
  'dynamics' => AppIcons.dynamics,
  'fanart' => AppIcons.fanart,
  'navigation' => AppIcons.directory,
  'cnki' => AppIcons.duplicateCheck,
  'book' => AppIcons.anthology,
  'rank' => AppIcons.ranking,
  'wiki' => AppIcons.wiki,
  'recordings' => AppIcons.recordings,
  'bili-tools' => AppIcons.creatorTools,
  'subtitles' => AppIcons.subtitles,
  'aicu' => AppIcons.commentSearch,
  'vtbs' => AppIcons.communityData,
  _ => AppIcons.externalLink,
};
