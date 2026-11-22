import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../shared/widgets/member_tone.dart';
import '../../../core/network/api_failure.dart';
import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_page_bar.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_panel.dart';
import '../../../shared/widgets/app_routes.dart';
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../content/presentation/content_images.dart';
import '../../preferences/application/preferences_controller.dart';
import '../../preferences/domain/app_preferences.dart';
import '../../../shared/widgets/feed_scroll_view.dart';
import '../application/novel_providers.dart';
import '../domain/novel_repository.dart';

void openNovel(BuildContext context, NovelSummary item) =>
    pushRootPage<void>(context, NovelReaderPage(item: item));

String formatNovelCharCount(int count) {
  if (count < 10000) return '$count 字';
  final wan = count / 10000;
  final value = wan >= 10
      ? wan.toStringAsFixed(0)
      : wan.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  return '$value 万字';
}

/// Archive times are Shanghai wall-clock values; show the calendar date.
String formatNovelDate(DateTime value, {bool includeTime = false}) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}'
    '${includeTime ? ' ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}' : ''}';

Future<void> openNovelSource(
  BuildContext context,
  WidgetRef ref,
  Uri url,
) async {
  final opened = await ref.read(externalLinkServiceProvider).open(url);
  if (!opened && context.mounted) {
    showAppToast(context, '无法打开这个链接');
  }
}

/// Reading page for one work. R18 works show only their metadata, warnings
/// and the links where they can be read.
class NovelReaderPage extends ConsumerWidget {
  const NovelReaderPage({required this.item, super.key});
  final NovelSummary item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(novelDetailProvider(item.sourceTid));
    final source = item.sourceUrl;
    final settings = ref.watch(
      preferencesControllerProvider.select(
        (s) => (
          s.values.novelTextSize,
          s.values.novelLineHeight,
          s.values.novelPaper,
        ),
      ),
    );
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // A warm page and a brown-black ink, or their evening counterparts.
    final paper = settings.$3;
    final ink = dark ? const Color(0xFFDCD2BF) : const Color(0xFF3A2F25);
    final page = Scaffold(
      backgroundColor: paper
          ? (dark ? const Color(0xFF1C1915) : const Color(0xFFF4ECDB))
          : null,
      extendBodyBehindAppBar: true,
      appBar: AppPageBar(
        title: Text(item.title.isEmpty ? '小说' : item.title),
        actions: [
          AppButton.icon(
            tooltip: '阅读设置',
            icon: const Icon(AppIcons.readingStyle),
            onPressed: () => showAppPanel<void>(
              context: context,
              maxWidth: 480,
              heightFactor: .55,
              builder: (_) => const _ReadingSettings(),
            ),
          ),
          if (source != null)
            AppButton.icon(
              tooltip: '打开豆瓣原帖',
              icon: const Icon(AppIcons.externalLink),
              onPressed: () => openNovelSource(context, ref, source),
            ),
        ],
      ),
      // The bar's inset is only visible from inside the body.
      body: Builder(
        builder: (context) => detail.when(
          skipLoadingOnRefresh: false,
          data: (value) => _NovelReader(
            detail: value,
            textSize: settings.$1,
            lineHeight: settings.$2,
          ),
          loading: () => const AppLoading(),
          error: (error, _) {
            final failure = error is ApiFailure ? error : null;
            return FeedMessage(
              icon: AppIcons.offline,
              text: failure?.message ?? '内容加载失败',
              failure: failure,
              onRetry: () =>
                  ref.invalidate(novelDetailProvider(item.sourceTid)),
            );
          },
        ),
      ),
    );
    if (!paper) return page;
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          onSurface: ink,
          onSurfaceVariant: ink.withValues(alpha: .72),
        ),
        textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
      ),
      child: page,
    );
  }
}

/// Text size, line spacing and page tone for reading, saved with the
/// preferences.
class _ReadingSettings extends ConsumerWidget {
  const _ReadingSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);
    final theme = Theme.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppPanelHeader(title: '阅读设置'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              label('字号'),
              AppSegments<double>(
                values: AppPreferences.novelTextSizes,
                labelOf: (size) => switch (size) {
                  15 => '小',
                  17 => '标准',
                  19 => '大',
                  _ => '特大',
                },
                selected: state.values.novelTextSize,
                onChanged: state.canEdit ? controller.setNovelTextSize : null,
              ),
              label('行距'),
              AppSegments<double>(
                values: AppPreferences.novelLineHeights,
                labelOf: (height) => switch (height) {
                  1.6 => '紧凑',
                  1.85 => '标准',
                  _ => '宽松',
                },
                selected: state.values.novelLineHeight,
                onChanged: state.canEdit ? controller.setNovelLineHeight : null,
              ),
              label('背景'),
              AppSegments<bool>(
                values: const [false, true],
                labelOf: (paper) => paper ? '纸张' : '默认',
                selected: state.values.novelPaper,
                onChanged: state.canEdit ? controller.setNovelPaper : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NovelReader extends StatefulWidget {
  const _NovelReader({
    required this.detail,
    required this.textSize,
    required this.lineHeight,
  });
  final NovelDetail detail;
  final double textSize;
  final double lineHeight;

  @override
  State<_NovelReader> createState() => _NovelReaderState();
}

class _NovelReaderState extends State<_NovelReader> {
  static const _measure = AppTokens.readingWidth;

  /// How far down the work the reader is, 0 to 1; shown, never kept.
  final _progress = ValueNotifier(0.0);

  NovelDetail get detail => widget.detail;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  bool _track(Notification notification) {
    final metrics = switch (notification) {
      ScrollNotification(depth: 0, :final metrics) => metrics,
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.vertical) {
      final extent = metrics.maxScrollExtent - metrics.minScrollExtent;
      _progress.value = extent <= 0
          ? 0
          : ((metrics.pixels - metrics.minScrollExtent) / extent).clamp(0, 1);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // The list spans the window so it scrolls from anywhere; the text
      // column keeps a readable measure on wide screens.
      final side = math.max(20.0, (constraints.maxWidth - _measure) / 2);
      final header = _header(context);
      final tail = _tail(context);
      final blocks = detail.blocks;
      final textSize = widget.textSize;
      final lineHeight = widget.lineHeight;
      final list = SelectionArea(
        child: ListView.builder(
          key: PageStorageKey('novel-reader-${detail.summary.sourceTid}'),
          padding: pageInsets(context, horizontal: side, bottom: 48),
          itemCount: header.length + blocks.length + tail.length,
          itemBuilder: (context, index) {
            if (index < header.length) return header[index];
            index -= header.length;
            if (index < blocks.length) {
              return _BlockView(
                block: blocks[index],
                textSize: textSize,
                lineHeight: lineHeight,
              );
            }
            return tail[index - blocks.length];
          },
        ),
      );
      // A hairline under the status bar, filled as far as has been read;
      // the page bar slides away while reading, so it is not tied to it.
      return Stack(
        children: [
          NotificationListener<Notification>(
            onNotification: _track,
            child: list,
          ),
          Positioned(
            top: MediaQuery.viewPaddingOf(context).top,
            left: 0,
            right: 0,
            height: 2,
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _progress,
                builder: (context, value, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: value,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  List<Widget> _header(BuildContext context) {
    final theme = Theme.of(context);
    final work = detail.summary;
    final meta = [
      work.authorName.isEmpty ? '匿名作者' : work.authorName,
      if (work.createdAt != null) formatNovelDate(work.createdAt!),
      if (work.charCount > 0) formatNovelCharCount(work.charCount),
      if (detail.externalCharCount > 0)
        '含附加文档 ${formatNovelCharCount(detail.externalCharCount)}',
    ].join(' · ');
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              work.title.isEmpty ? '无题' : work.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        meta,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      if (work.characters.isNotEmpty) ...[
        const SizedBox(height: 10),
        NovelCharacterTags(characters: work.characters),
      ],
      if (detail.warnings.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Notice(
          icon: AppIcons.warning,
          text: '内容提示：${detail.warnings.join('、')}',
        ),
      ],
      const SizedBox(height: 24),
    ];
  }

  List<Widget> _tail(BuildContext context) {
    final theme = Theme.of(context);
    final links = [
      for (final link in detail.externalLinks) _LinkTile(link: link),
    ];
    if (!detail.contentVisible) {
      return [
        _Notice(
          icon: AppIcons.restricted,
          text:
              '这是 R18 作品，应用内不显示正文。'
              '${detail.primaryKind == NovelPrimaryKind.main ? '正文发布在豆瓣原帖，也可以查看作者附带的外部链接。' : '可以前往作者留下的外部文档或豆瓣原帖阅读。'}',
        ),
        const SizedBox(height: 16),
        if (links.isEmpty)
          Text('暂无可打开的链接', style: theme.textTheme.bodySmall)
        else
          ...links,
      ];
    }
    return [
      if (detail.blocks.isEmpty)
        const _Notice(icon: AppIcons.emptyBody, text: '这篇作品没有可显示的正文，可以前往原帖查看。'),
      if (links.isNotEmpty) ...[
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 12),
        Text('原帖与附加文档', style: theme.textTheme.titleSmall),
        if (detail.externalLinks.any((l) => l.kind == NovelLinkKind.external))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '总字数包含已收录的附加文档，可打开以下链接继续阅读。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 4),
        ...links,
      ],
    ];
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({
    required this.block,
    required this.textSize,
    required this.lineHeight,
  });
  final NovelBlock block;
  final double textSize;
  final double lineHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge?.copyWith(
      fontSize: textSize,
      height: lineHeight,
      letterSpacing: .2,
    );
    return switch (block) {
      NovelTextBlock(
        style: NovelTextStyle.heading,
        :final text,
        :final level,
      ) =>
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: Text(
            text,
            style:
                (level == 1
                        ? theme.textTheme.titleLarge
                        : level == 2
                        ? theme.textTheme.titleMedium
                        : theme.textTheme.titleSmall)
                    ?.copyWith(fontWeight: FontWeight.w600, height: 1.5),
          ),
        ),
      NovelTextBlock(style: NovelTextStyle.quote, :final text) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: theme.colorScheme.outlineVariant, width: 3),
          ),
        ),
        child: Text(
          text,
          style: body?.copyWith(
            fontSize: textSize - 1,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      NovelTextBlock(style: NovelTextStyle.preformatted, :final text) =>
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppTokens.inputRadius),
          ),
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              height: 1.5,
              letterSpacing: .2,
            ),
          ),
        ),
      // Chinese prose opens each paragraph with a two-character indent.
      NovelTextBlock(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text('　　$text', style: body),
      ),
      NovelImageBlock(:final url, :final alt) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Semantics(
          label: alt.isEmpty ? null : alt,
          child: ContentImageGallery(images: [url]),
        ),
      ),
      NovelDividerBlock() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Divider(),
      ),
    };
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppTokens.inputRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _LinkTile extends ConsumerWidget {
  const _LinkTile({required this.link});
  final NovelExternalLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: AppButton(
      onPressed: () => openNovelSource(context, ref, link.url),
      child: Row(
        children: [
          Icon(
            link.kind == NovelLinkKind.source
                ? AppIcons.topicSource
                : AppIcons.link,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(link.label),
                Text(
                  '${link.url.host}${link.url.path}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(AppIcons.externalLink, size: 18),
        ],
      ),
    ),
  );
}

class NovelCharacterTags extends StatelessWidget {
  const NovelCharacterTags({required this.characters, super.key});
  final List<NovelCharacter> characters;

  /// Each character in her own colour; a name that is not a member keeps
  /// the neutral violet.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final character in characters)
          if (AppTheme.membersIn(character.wire).firstOrNull case final member?)
            MemberTag(member: member, label: character.wire)
          else
            DecoratedBox(
              decoration: ShapeDecoration(
                color: theme.colorScheme.tertiaryContainer,
                shape: const StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  character.wire,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
