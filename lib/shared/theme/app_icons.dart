import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Semantic UI icons. Pages reference icons strictly by purpose through
/// [AppIcons], never by glyph shape or `Icons.*` directly, so switching icon
/// families or weights happens in this single file.
abstract final class AppIcons {
  // --- Core navigation & chrome ---
  static const IconData today = Symbols.home_rounded;
  static const IconData content = Symbols.grid_view_rounded;
  static const IconData tools = Symbols.widgets_rounded;
  static const IconData music = Symbols.music_note_rounded;
  static const IconData calendar = Symbols.calendar_month_rounded;
  static const IconData mine = Symbols.person_rounded;
  static const IconData saved = Symbols.folder_rounded;
  static const IconData bookmark = Symbols.bookmark_rounded;
  static const IconData appearance = Symbols.brightness_6_rounded;
  static const IconData material = Symbols.layers_rounded;
  static const IconData search = Symbols.search_rounded;
  static const IconData close = Symbols.close_rounded;
  static const IconData collapseSidebar = Symbols.left_panel_close_rounded;
  static const IconData expandSidebar = Symbols.left_panel_open_rounded;

  // --- Platform-adaptive navigation & chrome ---
  /// [backOf] defaults to platform-adaptive icons: [backApple] chevron on iOS
  /// and macOS, and [back] arrow on Android and Windows.
  static const IconData back = Symbols.arrow_back_rounded;
  static const IconData backApple = Symbols.arrow_back_ios_new_rounded;

  static IconData backOf(TargetPlatform platform, {bool adaptive = true}) =>
      adaptive &&
          (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS)
      ? backApple
      : back;

  static IconData backFor(BuildContext context, {bool adaptive = true}) =>
      backOf(Theme.of(context).platform, adaptive: adaptive);

  static const IconData proceed = Symbols.arrow_forward_rounded;
  static const IconData previous = Symbols.chevron_left_rounded;
  static const IconData next = Symbols.chevron_right_rounded;
  static const IconData disclosure = Symbols.chevron_right_rounded;
  static const IconData expand = Symbols.keyboard_arrow_down_rounded;
  static const IconData collapse = Symbols.keyboard_arrow_up_rounded;
  static const IconData dismissPlayer = Symbols.keyboard_arrow_down_rounded;
  static const IconData more = Symbols.more_horiz_rounded;
  static const IconData externalLink = Symbols.open_in_new_rounded;
  static const IconData openOriginal = Symbols.open_in_browser_rounded;
  static const IconData returnOverlay = Symbols.u_turn_left_rounded;

  // --- Common actions, ordering & feedback states ---
  static const IconData add = Symbols.add_rounded;
  static const IconData edit = Symbols.edit_rounded;
  static const IconData delete = Symbols.delete_rounded;
  static const IconData clearAll = Symbols.delete_sweep_rounded;
  static const IconData check = Symbols.check_rounded;
  static const IconData confirmed = Icons.check_circle_rounded;
  static const IconData refresh = Symbols.refresh_rounded;
  static const IconData filter = Symbols.tune_rounded;
  static const IconData sort = Symbols.sort_rounded;
  static const IconData sortOrder = Symbols.swap_vert_rounded;
  static const IconData reorder = Symbols.swap_vert_rounded;
  static const IconData dragHandle = Symbols.drag_handle_rounded;
  static const IconData copy = Symbols.content_copy_rounded;
  static const IconData copyList = Symbols.content_copy_rounded;
  static const IconData link = Symbols.link_rounded;
  static const IconData info = Symbols.info_rounded;
  static const IconData help = Symbols.help_rounded;
  static const IconData warning = Symbols.warning_rounded;
  static const IconData error = Icons.error_rounded;
  static const IconData offline = Symbols.cloud_off_rounded;
  static const IconData empty = Symbols.inbox_rounded;
  static const IconData noResults = Symbols.search_off_rounded;

  // --- Music & audio playback ---
  static const IconData play = Icons.play_arrow_rounded;
  static const IconData pause = Icons.pause_rounded;
  static const IconData skipPrevious = Icons.skip_previous_rounded;
  static const IconData skipNext = Icons.skip_next_rounded;
  static const IconData shuffle = Symbols.shuffle_rounded;
  static const IconData repeat = Symbols.repeat_rounded;
  static const IconData repeatOne = Symbols.repeat_one_rounded;
  static const IconData queue = Symbols.queue_music_rounded;
  static const IconData clearQueue = Symbols.clear_all_rounded;
  static const IconData playNext = Symbols.playlist_play_rounded;
  static const IconData enqueue = Symbols.playlist_add_rounded;
  static const IconData addToPlaylist = Symbols.library_add_rounded;
  static const IconData playlists = Symbols.library_music_rounded;
  static const IconData favorite = Symbols.favorite_rounded;
  static const IconData favoriteOn = Icons.favorite_rounded;
  static const IconData download = Symbols.download_rounded;
  static const IconData downloaded = Symbols.download_done_rounded;
  static const IconData sleepTimer = Symbols.bedtime_rounded;
  static const IconData volume = Symbols.volume_up_rounded;
  static const IconData muted = Symbols.volume_off_rounded;
  static const IconData loudness = Symbols.graphic_eq_rounded;
  static const IconData nowPlaying = Symbols.graphic_eq_rounded;
  static const IconData playDay = Symbols.today_rounded;
  static const IconData daySchedule = Symbols.event_note_rounded;
  static const IconData recordings = Symbols.video_library_rounded;
  static const IconData ranking = Symbols.leaderboard_rounded;
  static const IconData year = Symbols.calendar_today_rounded;

  // --- Content, media, image viewer & novels ---
  static const IconData image = Symbols.image_rounded;
  static const IconData imageError = Symbols.broken_image_rounded;
  static const IconData gallery = Symbols.photo_library_rounded;
  static const IconData enlargeImage = Symbols.zoom_in_rounded;
  static const IconData expandImage = Symbols.unfold_more_rounded;
  static const IconData zoomIn = Symbols.add_rounded;
  static const IconData zoomOut = Symbols.remove_rounded;
  static const IconData resetZoom = Symbols.fit_screen_rounded;
  static const IconData longStrip = Symbols.swap_vert_rounded;
  static const IconData fitPage = Symbols.aspect_ratio_rounded;
  static const IconData video = Icons.play_circle_rounded;
  static const IconData watchExternal = Symbols.smart_display_rounded;
  static const IconData article = Symbols.article_rounded;
  static const IconData like = Symbols.favorite_rounded;
  static const IconData comment = Symbols.chat_bubble_rounded;
  static const IconData repost = Symbols.repeat_rounded;
  static const IconData collectCount = Icons.star_rounded;
  static const IconData readingStyle = Symbols.format_size_rounded;
  static const IconData topicSource = Symbols.forum_rounded;
  static const IconData restricted = Symbols.lock_rounded;
  static const IconData emptyBody = Symbols.notes_rounded;

  // --- Calendar & schedule ---
  static const IconData jumpToday = Symbols.today_rounded;
  static const IconData monthView = Symbols.calendar_view_month_rounded;
  static const IconData dateRange = Symbols.date_range_rounded;
  static const IconData scheduleTime = Symbols.schedule_rounded;
  static const IconData location = Symbols.location_on_rounded;
  static const IconData category = Symbols.label_rounded;
  static const IconData reminder = Symbols.notifications_rounded;
  static const IconData calendarFollows = Symbols.event_available_rounded;
  static const IconData follow = Symbols.star_rounded;
  static const IconData followOn = Icons.star_rounded;
  static const IconData scheduleCancelled = Symbols.event_busy_rounded;
  static const IconData scheduleRescheduled = Symbols.edit_calendar_rounded;

  // --- Library, updates, rules & backup ---
  static const IconData saveItem = Symbols.bookmark_add_rounded;
  static const IconData newFolder = Symbols.create_new_folder_rounded;
  static const IconData savedChannels = Symbols.bookmarks_rounded;
  static const IconData watchLater = Symbols.schedule_rounded;
  static const IconData clearHandled = Symbols.playlist_remove_rounded;
  static const IconData history = Symbols.history_rounded;
  static const IconData continueWatching = Icons.play_circle_rounded;
  static const IconData subscribe = Symbols.person_add_rounded;
  static const IconData unsubscribe = Symbols.person_remove_rounded;
  static const IconData updates = Symbols.notifications_rounded;
  static const IconData subscriptionVideo = Symbols.subscriptions_rounded;
  static const IconData markRead = Symbols.mark_email_read_rounded;
  static const IconData markUnread = Symbols.mark_email_unread_rounded;
  static const IconData markAllRead = Symbols.done_all_rounded;
  static const IconData archive = Symbols.archive_rounded;
  static const IconData unarchive = Symbols.unarchive_rounded;
  static const IconData rules = Symbols.filter_alt_rounded;
  static const IconData rulesFiltered = Symbols.filter_alt_off_rounded;
  static const IconData prioritizeSubscribed = Symbols.person_pin_rounded;
  static const IconData block = Symbols.block_rounded;
  static const IconData blockContent = Symbols.hide_source_rounded;
  static const IconData blockCreator = Symbols.person_off_rounded;
  static const IconData muteCreator = Symbols.snooze_rounded;
  static const IconData keywordRule = Symbols.text_fields_rounded;
  static const IconData tag = Symbols.tag_rounded;
  static const IconData backup = Symbols.backup_rounded;
  static const IconData exportData = Symbols.upload_rounded;
  static const IconData importData = Symbols.download_rounded;

  // --- Account, preferences, operations, tools & about ---
  static const IconData user = Symbols.person_rounded;
  static const IconData email = Symbols.mail_rounded;
  static const IconData password = Symbols.lock_rounded;
  static const IconData showPassword = Symbols.visibility_rounded;
  static const IconData hidePassword = Symbols.visibility_off_rounded;
  static const IconData verificationCode = Symbols.pin_rounded;
  static const IconData sync = Symbols.sync_rounded;
  static const IconData syncPending = Symbols.cloud_rounded;
  static const IconData synced = Symbols.cloud_done_rounded;
  static const IconData clearSession = Symbols.no_accounts_rounded;
  static const IconData companion = Symbols.pets_rounded;
  static const IconData settings = Symbols.settings_rounded;
  static const IconData preferences = Symbols.tune_rounded;
  static const IconData lightMode = Symbols.light_mode_rounded;
  static const IconData darkMode = Symbols.dark_mode_rounded;
  static const IconData announcement = Symbols.campaign_rounded;
  static const IconData activity = Symbols.stars_rounded;
  static const IconData collectionCover = Symbols.newspaper_rounded;
  static const IconData appUpdate = Symbols.update_rounded;
  static const IconData feedback = Symbols.feedback_rounded;
  static const IconData contact = Symbols.alternate_email_rounded;
  static const IconData developer = Symbols.code_rounded;
  static const IconData bilibiliChannel = Symbols.live_tv_rounded;
  static const IconData repository = Symbols.topic_rounded;
  static const IconData legacyProject = Symbols.history_edu_rounded;
  static const IconData forkRepo = Symbols.fork_right_rounded;
  static const IconData vocalStudio = Symbols.mic_rounded;
  static const IconData licenses = Symbols.gavel_rounded;
  static const IconData studio = Symbols.headphones_rounded;
  static const IconData dynamics = Symbols.dynamic_feed_rounded;
  static const IconData fanart = Symbols.palette_rounded;
  static const IconData directory = Symbols.explore_rounded;
  static const IconData duplicateCheck = Symbols.fingerprint_rounded;
  static const IconData anthology = Symbols.edit_note_rounded;
  static const IconData wiki = Symbols.menu_book_rounded;
  static const IconData creatorTools = Symbols.build_rounded;
  static const IconData subtitles = Symbols.subtitles_rounded;
  static const IconData commentSearch = Symbols.manage_search_rounded;
  static const IconData communityData = Symbols.groups_rounded;
  static const IconData imageCache = Symbols.photo_library_rounded;
  static const IconData unchecked = Symbols.radio_button_unchecked_rounded;
}
