import 'package:flutter/material.dart';

/// Semantic UI icons. Pages reference icons strictly by purpose through
/// [AppIcons], never by glyph shape or `Icons.*` directly, so switching icon
/// families or weights happens in this single file.
abstract final class AppIcons {
  // --- Existing 12 semantic icons (names preserved verbatim) ---
  static const IconData today = Icons.home_rounded;
  static const IconData content = Icons.grid_view_rounded;
  static const IconData tools = Icons.handyman_rounded;
  static const IconData music = Icons.music_note_rounded;
  static const IconData calendar = Icons.calendar_month_rounded;
  static const IconData mine = Icons.person_rounded;
  static const IconData saved = Icons.folder_rounded;
  static const IconData bookmark = Icons.bookmark_rounded;
  static const IconData appearance = Icons.brightness_6_rounded;
  static const IconData material = Icons.layers_rounded;
  static const IconData search = Icons.search_rounded;
  static const IconData close = Icons.close_rounded;

  // --- Platform-adaptive navigation & chrome ---
  /// [backOf] defaults to platform-adaptive icons: [backApple] chevron on iOS
  /// and macOS, and [back] arrow on Android and Windows.
  static const IconData back = Icons.arrow_back_rounded;
  static const IconData backApple = Icons.arrow_back_ios_new_rounded;

  static IconData backOf(TargetPlatform platform, {bool adaptive = true}) =>
      adaptive &&
          (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS)
      ? backApple
      : back;

  static IconData backFor(BuildContext context, {bool adaptive = true}) =>
      backOf(Theme.of(context).platform, adaptive: adaptive);

  static const IconData proceed = Icons.arrow_forward_rounded;
  static const IconData previous = Icons.chevron_left_rounded;
  static const IconData next = Icons.chevron_right_rounded;
  static const IconData disclosure = Icons.chevron_right_rounded;
  static const IconData expand = Icons.expand_more_rounded;
  static const IconData collapse = Icons.expand_less_rounded;
  static const IconData dismissPlayer = Icons.keyboard_arrow_down_rounded;
  static const IconData more = Icons.more_horiz_rounded;
  static const IconData externalLink = Icons.open_in_new_rounded;
  static const IconData openOriginal = Icons.open_in_browser_rounded;
  static const IconData returnOverlay = Icons.u_turn_left_rounded;

  // --- Common actions, ordering & feedback states ---
  static const IconData add = Icons.add_rounded;
  static const IconData edit = Icons.edit_rounded;
  static const IconData delete = Icons.delete_rounded;
  static const IconData clearAll = Icons.delete_sweep_rounded;
  static const IconData check = Icons.check_rounded;
  static const IconData confirmed = Icons.check_circle_rounded;
  static const IconData refresh = Icons.refresh_rounded;
  static const IconData filter = Icons.tune_rounded;
  static const IconData sort = Icons.sort_rounded;
  static const IconData sortOrder = Icons.swap_vert_rounded;
  static const IconData reorder = Icons.swap_vert_rounded;
  static const IconData dragHandle = Icons.drag_handle_rounded;
  static const IconData copy = Icons.copy_rounded;
  static const IconData copyList = Icons.content_copy_rounded;
  static const IconData link = Icons.link_rounded;
  static const IconData info = Icons.info_rounded;
  static const IconData help = Icons.help_rounded;
  static const IconData warning = Icons.warning_amber_rounded;
  static const IconData error = Icons.error_rounded;
  static const IconData offline = Icons.cloud_off_rounded;
  static const IconData empty = Icons.inbox_rounded;
  static const IconData noResults = Icons.search_off_rounded;

  // --- Music & audio playback ---
  static const IconData play = Icons.play_arrow_rounded;
  static const IconData pause = Icons.pause_rounded;
  static const IconData skipPrevious = Icons.skip_previous_rounded;
  static const IconData skipNext = Icons.skip_next_rounded;
  static const IconData shuffle = Icons.shuffle_rounded;
  static const IconData repeat = Icons.repeat_rounded;
  static const IconData repeatOne = Icons.repeat_one_rounded;
  static const IconData queue = Icons.queue_music_rounded;
  static const IconData clearQueue = Icons.clear_all_rounded;
  static const IconData playNext = Icons.playlist_play_rounded;
  static const IconData enqueue = Icons.playlist_add_rounded;
  static const IconData addToPlaylist = Icons.library_add_rounded;
  static const IconData playlists = Icons.library_music_rounded;
  static const IconData favorite = Icons.favorite_border_rounded;
  static const IconData favoriteOn = Icons.favorite_rounded;
  static const IconData download = Icons.download_rounded;
  static const IconData downloaded = Icons.download_done_rounded;
  static const IconData sleepTimer = Icons.bedtime_rounded;
  static const IconData volume = Icons.volume_up_rounded;
  static const IconData muted = Icons.volume_off_rounded;
  static const IconData loudness = Icons.graphic_eq_rounded;
  static const IconData nowPlaying = Icons.graphic_eq_rounded;
  static const IconData playDay = Icons.today_rounded;
  static const IconData daySchedule = Icons.event_note_rounded;
  static const IconData recordings = Icons.video_library_rounded;
  static const IconData ranking = Icons.leaderboard_rounded;
  static const IconData year = Icons.calendar_today_rounded;

  // --- Content, media, image viewer & novels ---
  static const IconData image = Icons.image_rounded;
  static const IconData imageError = Icons.broken_image_rounded;
  static const IconData gallery = Icons.photo_library_rounded;
  static const IconData enlargeImage = Icons.zoom_in_rounded;
  static const IconData expandImage = Icons.unfold_more_rounded;
  static const IconData zoomIn = Icons.add_rounded;
  static const IconData zoomOut = Icons.remove_rounded;
  static const IconData resetZoom = Icons.fit_screen_rounded;
  static const IconData longStrip = Icons.swap_vert_rounded;
  static const IconData fitPage = Icons.photo_size_select_large_rounded;
  static const IconData video = Icons.play_circle_rounded;
  static const IconData watchExternal = Icons.smart_display_rounded;
  static const IconData article = Icons.article_rounded;
  static const IconData like = Icons.favorite_border_rounded;
  static const IconData comment = Icons.chat_bubble_outline_rounded;
  static const IconData repost = Icons.repeat_rounded;
  static const IconData collectCount = Icons.star_rounded;
  static const IconData readingStyle = Icons.format_size_rounded;
  static const IconData topicSource = Icons.forum_rounded;
  static const IconData restricted = Icons.lock_rounded;
  static const IconData emptyBody = Icons.notes_rounded;

  // --- Calendar & schedule ---
  static const IconData jumpToday = Icons.today_rounded;
  static const IconData monthView = Icons.calendar_view_month_rounded;
  static const IconData dateRange = Icons.date_range_rounded;
  static const IconData scheduleTime = Icons.schedule_rounded;
  static const IconData location = Icons.place_rounded;
  static const IconData category = Icons.label_rounded;
  static const IconData reminder = Icons.notifications_rounded;
  static const IconData calendarFollows = Icons.event_available_rounded;
  static const IconData follow = Icons.star_outline_rounded;
  static const IconData followOn = Icons.star_rounded;
  static const IconData scheduleCancelled = Icons.event_busy_rounded;
  static const IconData scheduleRescheduled = Icons.edit_calendar_rounded;

  // --- Library, updates, rules & backup ---
  static const IconData saveItem = Icons.bookmark_add_rounded;
  static const IconData newFolder = Icons.create_new_folder_rounded;
  static const IconData savedChannels = Icons.bookmarks_rounded;
  static const IconData watchLater = Icons.watch_later_rounded;
  static const IconData clearHandled = Icons.playlist_remove_rounded;
  static const IconData history = Icons.history_rounded;
  static const IconData continueWatching = Icons.play_circle_rounded;
  static const IconData subscribe = Icons.person_add_alt_rounded;
  static const IconData unsubscribe = Icons.person_remove_rounded;
  static const IconData updates = Icons.notifications_none_rounded;
  static const IconData subscriptionVideo = Icons.subscriptions_rounded;
  static const IconData markRead = Icons.mark_email_read_rounded;
  static const IconData markUnread = Icons.mark_email_unread_rounded;
  static const IconData markAllRead = Icons.done_all_rounded;
  static const IconData archive = Icons.archive_rounded;
  static const IconData unarchive = Icons.unarchive_rounded;
  static const IconData rules = Icons.filter_alt_rounded;
  static const IconData rulesFiltered = Icons.filter_alt_off_rounded;
  static const IconData prioritizeSubscribed = Icons.person_pin_rounded;
  static const IconData block = Icons.block_rounded;
  static const IconData blockContent = Icons.hide_source_rounded;
  static const IconData blockCreator = Icons.person_off_rounded;
  static const IconData muteCreator = Icons.snooze_rounded;
  static const IconData keywordRule = Icons.text_fields_rounded;
  static const IconData tag = Icons.tag_rounded;
  static const IconData backup = Icons.backup_rounded;
  static const IconData exportData = Icons.file_upload_rounded;
  static const IconData importData = Icons.file_download_rounded;

  // --- Account, preferences, operations, tools & about ---
  static const IconData user = Icons.person_rounded;
  static const IconData email = Icons.mail_rounded;
  static const IconData password = Icons.lock_rounded;
  static const IconData showPassword = Icons.visibility_rounded;
  static const IconData hidePassword = Icons.visibility_off_rounded;
  static const IconData verificationCode = Icons.pin_rounded;
  static const IconData sync = Icons.sync_rounded;
  static const IconData syncPending = Icons.cloud_queue_rounded;
  static const IconData synced = Icons.cloud_done_rounded;
  static const IconData clearSession = Icons.no_accounts_rounded;
  static const IconData companion = Icons.pets_rounded;
  static const IconData settings = Icons.settings_rounded;
  static const IconData preferences = Icons.tune_rounded;
  static const IconData lightMode = Icons.light_mode_rounded;
  static const IconData darkMode = Icons.dark_mode_rounded;
  static const IconData announcement = Icons.campaign_rounded;
  static const IconData activity = Icons.auto_awesome_rounded;
  static const IconData collectionCover = Icons.newspaper_rounded;
  static const IconData appUpdate = Icons.system_update_rounded;
  static const IconData feedback = Icons.feedback_rounded;
  static const IconData contact = Icons.alternate_email_rounded;
  static const IconData developer = Icons.code_rounded;
  static const IconData bilibiliChannel = Icons.live_tv_rounded;
  static const IconData repository = Icons.source_rounded;
  static const IconData legacyProject = Icons.history_edu_rounded;
  static const IconData forkRepo = Icons.fork_right_rounded;
  static const IconData vocalStudio = Icons.mic_none_rounded;
  static const IconData licenses = Icons.gavel_rounded;
  static const IconData studio = Icons.headphones_rounded;
  static const IconData dynamics = Icons.dynamic_feed_rounded;
  static const IconData fanart = Icons.palette_rounded;
  static const IconData directory = Icons.explore_rounded;
  static const IconData duplicateCheck = Icons.fingerprint_rounded;
  static const IconData anthology = Icons.edit_note_rounded;
  static const IconData wiki = Icons.menu_book_rounded;
  static const IconData creatorTools = Icons.build_rounded;
  static const IconData subtitles = Icons.subtitles_rounded;
  static const IconData commentSearch = Icons.manage_search_rounded;
  static const IconData communityData = Icons.groups_rounded;
  // X1
  static const IconData imageCache = Icons.photo_library_rounded;

  // <P8>
  static const IconData unchecked = Icons.radio_button_unchecked_rounded;
}
