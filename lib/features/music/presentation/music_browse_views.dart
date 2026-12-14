import 'package:flutter/widgets.dart';

import '../data/asfm_api.dart';

/// Pages a song, session, work or curated playlist opens; ids are encoded
/// as one path segment.
String musicWorkPath(String id) => '/music/works/${Uri.encodeComponent(id)}';
String musicSessionPath(String id) =>
    '/music/sessions/${Uri.encodeComponent(id)}';
String musicMemberPath(String name) =>
    '/music/members/${Uri.encodeComponent(name)}';
String musicCatalogPath(String id) =>
    '/music/catalog/${Uri.encodeComponent(id)}';

/// The music page's 场次 view as a sliver: sessions matching [query], read a
/// page at a time as the list nears its end, each opening its session page.
class MusicSessionsSliver extends StatelessWidget {
  const MusicSessionsSliver({super.key, required this.query});
  final MusicSessionQuery query;

  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter();
}

/// The music page's 作品 view as a sliver: works matching [query], each
/// opening its work page.
class MusicWorksSliver extends StatelessWidget {
  const MusicWorksSliver({super.key, required this.query});
  final MusicWorkQuery query;

  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter();
}

/// The music page's 精选 view as a sliver: the radio's curated playlists by
/// category, each opening its playlist page.
class MusicCatalogSliver extends StatelessWidget {
  const MusicCatalogSliver({super.key});

  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter();
}
