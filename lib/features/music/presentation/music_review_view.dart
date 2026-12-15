import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/app_states.dart';
import '../application/music_browse.dart';
import 'music_browse_views.dart';

/// 回顾: the catalogue's numbers, by year.
class MusicReviewView extends ConsumerWidget {
  const MusicReviewView({super.key, required this.header});
  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MusicSectionScroll(
    section: MusicSection.review,
    header: header,
    slivers: (context, gutter) => const [
      SliverToBoxAdapter(child: AppLoading.section()),
    ],
  );
}
