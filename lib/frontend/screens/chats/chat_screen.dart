import 'dart:async';
import 'dart:convert' show base64Encode;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:komet/backend/modules/chat_preview.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/comments.dart';
import 'package:komet/backend/modules/upload_service.dart';
import 'package:komet/backend/modules/webapp.dart';
import 'package:komet/frontend/screens/webapp/open_mini_app.dart';
import 'package:komet/frontend/widgets/sending_clock_icon.dart';
import 'package:komet/core/media/desktop_video_probe.dart';
import 'package:komet/core/media/video_transcoder.dart';
import 'package:komet/core/media/gallery_source.dart';
import 'package:komet/core/utils/format.dart';
import 'package:komet/frontend/screens/chats/chat_info_screen.dart';
import 'package:komet/frontend/screens/contacts/open_contact_profile.dart';
import 'package:komet/frontend/screens/chats/chat_list_screen.dart';
import 'package:komet/frontend/screens/chats/poll_create_screen.dart';
import 'package:komet/frontend/widgets/animated_text_swap.dart';
import 'package:komet/frontend/widgets/custom_notification.dart';
import 'package:komet/frontend/widgets/chat_menu_overlay.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../main.dart';
import '../../../core/cache/desktop_memory.dart';
import '../../widgets/adaptive_shell.dart';
import 'chat_navigation.dart';
import '../../../l10n/app_localizations.dart';
import '../../../backend/api.dart';
import '../../../backend/modules/messages.dart';
import '../../../backend/modules/outbox.dart';
import '../../../backend/modules/contacts.dart';
import '../../../backend/modules/animoji.dart';
import '../../../models/animoji.dart';
import '../../../models/chat_reaction_settings.dart';
import '../../../backend/modules/complaints.dart';
import '../../../core/calls/call_controller.dart';
import '../../../core/media/rlottie/rlottie.dart';
import '../calls/call_screen.dart';
import '../../../core/protocol/opcode_map.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/protocol/packet.dart';
import '../../../core/push/notification_bridge.dart';
import '../../../core/push/push_service.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/chat_activity_store.dart';
import '../../../core/storage/chat_members_store.dart';
import '../../../core/crypto/chat_crypto_service.dart';
import '../../../core/crypto/encrypted_photo.dart';
import '../../../core/crypto/message_decryption_cache.dart';
import '../../../core/storage/chat_encryption_store.dart';
import '../../../core/storage/chat_wallpaper_store.dart';
import '../../../core/storage/draft_store.dart';
import '../../../core/storage/archived_chats_store.dart';
import '../../../core/cache/info_cache.dart';
import '../../../core/cache/message_session_cache.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/emoji_keyword_index.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/route_settle.dart';
import '../../../core/config/app_cache_extent.dart';
import '../../../core/config/app_colors.dart';
import '../../../core/config/app_message_actions_style.dart';
import '../../../core/config/app_swipe_back_desktop.dart';
import 'chat/chat_prank_controller.dart';
import 'chat/chat_controller.dart';
import 'chat/desktop_attachments.dart';
import 'chat/voice_record_controller.dart';
import 'chat/video_note_controller.dart';
import 'chat/command_panel_controller.dart';
import 'chat/sticker_panel_controller.dart';
import 'chat/chat_search_controller.dart';
import 'chat/message_search_result.dart';
import 'chat/typing_label.dart';
import 'chat/upload_status.dart';
import 'chat/view/search_view.dart';
import 'chat/view/composer_input.dart';
import 'chat/view/desktop_attachment_preview.dart';
import 'chat/view/chat_transitions.dart';
import 'chat/view/desktop_file_drop.dart';
import 'chat/view/sticker_panel_view.dart';
import 'chat/view/command_panel_view.dart';
import 'chat/view/mention_panel_view.dart';
import 'chat/mention_panel_controller.dart';
import 'chat/message_edit_controller.dart';
import 'chat/view/selection_bar.dart';
import 'chat/view/chat_header.dart';
import 'chat/view/shimmer_loading.dart';
import '../../../core/config/app_commands.dart';
import '../../../core/config/app_appearance.dart';
import '../../../core/config/app_visual_style.dart';
import '../../../core/config/app_chat_chrome.dart';
import 'package:komet/core/config/app_composer_background.dart';
import 'package:komet/core/config/app_frost.dart';
import 'package:komet/core/config/app_composer_style.dart';
import '../../../core/config/komet_settings.dart';
import '../../../models/attachment.dart';
import '../../../models/contact_info.dart';
import '../../../models/sticker.dart';
import '../../commands/command_registry.dart';
import '../../commands/slash_command.dart';
import '../../widgets/rich_message_controller.dart';
import '../../widgets/desktop_shortcuts.dart';
import '../../widgets/desktop_chat_details.dart';
import '../../widgets/desktop_detail_pane.dart';
import '../../widgets/desktop_insert_panel.dart';
import '../../../core/utils/text_format.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/connection_status.dart';
import '../../widgets/desktop_message_text_gesture.dart';
import '../../widgets/message_bubble.dart';
import '../../widgets/selectable_message_text.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/message_actions_overlay.dart';
import '../../widgets/lottie_image.dart';
import '../../widgets/attachment_panel.dart';
import '../../widgets/attachment/file_actions.dart';
import '../../widgets/attachment/attachment_sheet.dart';
import '../../widgets/sticker_pack_sheet.dart';
import '../../widgets/small_spinner.dart';
import '../../widgets/swipe_to_pop.dart';
import '../../widgets/swipe_route.dart';
import '../../widgets/directional_drag_recognizer.dart';
import '../../widgets/reload_on_reconnect.dart';
import '../../widgets/schedule_time_picker.dart';
import '../../widgets/chat_wallpaper_sheet.dart';
import '../../widgets/chat_wallpaper_view.dart';
import '../../widgets/glossy_pill.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/overlay_coordinates.dart';
import 'scheduled_messages_screen.dart';
import 'chat_encryption_screen.dart';
import 'chat_wallpaper_preview_screen.dart';
import 'chat/retain_offset_physics.dart';
import 'profile_action_sheets.dart';
import '../../../core/media/media_playback.dart';
import '../../widgets/media_playback_pill.dart';
import '../../widgets/message_hover_actions.dart';
import '../../../core/config/app_shape.dart';

class _DateSeparatorItem {
  final DateTime date;
  const _DateSeparatorItem(this.date);
}

class _MessageItem {
  final CachedMessage message;
  final int index;
  final DateTime date;
  const _MessageItem(this.message, this.index, this.date);
}

class _UnreadSeparatorItem {
  const _UnreadSeparatorItem();
}

class _FrostedPanel extends StatelessWidget {
  final Color tint;
  final Border? border;
  final double sigma;
  final BackdropKey? backdropKey;
  final Widget child;

  const _FrostedPanel({
    required this.tint,
    this.border,
    this.sigma = AppFrost.panelSigma,
    this.backdropKey,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GlassSurface(
            frostTint: tint,
            frostSigma: sigma,
            border: border,
            backdropKey: backdropKey,
            child: const SizedBox.expand(),
          ),
        ),
        child,
      ],
    );
  }
}

class _MeasureSize extends StatefulWidget {
  final Widget child;
  final ValueChanged<double> onHeight;

  const _MeasureSize({required this.onHeight, required this.child});

  @override
  State<_MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<_MeasureSize> {
  final GlobalKey _key = GlobalKey();
  double _last = -1;

  void _report() {
    if (!mounted) return;
    final height = _key.currentContext?.size?.height;
    if (height == null) return;
    if ((height - _last).abs() > 0.5) {
      _last = height;
      widget.onHeight(height);
    }
  }

  void _scheduleReport() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  @override
  Widget build(BuildContext context) {
    _scheduleReport();
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleReport();
        return true;
      },
      child: SizeChangedLayoutNotifier(
        child: SizedBox(key: _key, child: widget.child),
      ),
    );
  }
}

class ForwardRequest {
  final int sourceChatId;
  final String sourceChatName;
  final String sourceChatIconUrl;
  final String sourceChatType;
  final List<CachedMessage> messages;

  ForwardRequest({
    required this.sourceChatId,
    required this.sourceChatName,
    required this.sourceChatIconUrl,
    required this.sourceChatType,
    required List<CachedMessage> messages,
  }) : messages = List.unmodifiable(messages);

  ForwardRequest withMessages(List<CachedMessage> value) => ForwardRequest(
    sourceChatId: sourceChatId,
    sourceChatName: sourceChatName,
    sourceChatIconUrl: sourceChatIconUrl,
    sourceChatType: sourceChatType,
    messages: value,
  );
}

typedef _ChatReturnAnchor = ({String id, int time, double alignment});

class ReplyRequest {
  final int sourceChatId;
  final CachedMessage message;

  const ReplyRequest({required this.sourceChatId, required this.message});
}

class ChatScreen extends StatefulWidget {
  final int? accountId;
  final int chatId;
  final String name;
  final String imageUrl;
  final String chatType;
  final bool? channelSubscribed;
  final bool embedded;
  final VoidCallback? onClose;
  final ForwardRequest? forwardRequest;
  final ReplyRequest? replyRequest;
  final String? initialMessageId;
  final int? initialMessageTime;
  final String? commentPostId;
  final CachedMessage? postMessage;
  final String? botStartPayload;
  final String? initialText;

  const ChatScreen({
    super.key,
    this.accountId,
    required this.chatId,
    required this.name,
    required this.imageUrl,
    required this.chatType,
    this.channelSubscribed,
    this.embedded = false,
    this.onClose,
    this.forwardRequest,
    this.replyRequest,
    this.initialMessageId,
    this.initialMessageTime,
    this.commentPostId,
    this.postMessage,
    this.botStartPayload,
    this.initialText,
  });

  static final List<_ChatScreenState> _open = [];

  static _ChatScreenState? get _visibleDesktopChat {
    for (final screen in _open.reversed) {
      if (screen._isRouteCurrent && TickerMode.valuesOf(screen.context).enabled) {
        return screen;
      }
    }
    return null;
  }

  static int? get visibleDesktopChatId {
    final screen = _visibleDesktopChat;
    return screen == null || screen._commentsMode ? null : screen.widget.chatId;
  }

  static bool openDesktopSearch() {
    final screen = _visibleDesktopChat;
    if (screen == null || screen._selectionMode) return false;
    if (screen._search.searchMode.value) {
      screen._searchFocusNode.requestFocus();
    } else {
      screen._openSearch();
    }
    return true;
  }

  static bool dismissDesktopChat() =>
      _visibleDesktopChat?._dismissDesktopLayer() ?? false;

  static bool copyDesktopSelection() {
    final screen = _visibleDesktopChat;
    if (screen == null ||
        screen._messageFocusNode.hasFocus ||
        screen._searchFocusNode.hasFocus) {
      return false;
    }
    return screen._copySelectedMessageText();
  }

  static bool startBotInVisibleChat(int chatId, String startPayload) {
    for (final screen in _open.reversed) {
      if (screen._commentsMode || screen.widget.chatId != chatId) continue;
      if (!screen.mounted || !screen._isRouteCurrent) continue;
      unawaited(screen._sendBotStart(startPayload));
      return true;
    }
    return false;
  }

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver, ReloadOnReconnect {
  final _draftSave = Debouncer(const Duration(milliseconds: 300));
  final RichMessageController _draftController = RichMessageController();
  late final MessageEditController _messageEdit = MessageEditController(
    _draftController,
  );
  RichMessageController get _messageController => _messageEdit.composer;
  Object? _editLookup;
  final FocusNode _messageFocusNode = FocusNode();
  double _keyboardReserve = 0;
  bool _keyboardWasOpen = false;
  bool _keyboardBeforeStickers = false;
  final ScrollController _scrollController = ScrollController();
  bool _userDidScroll = false;
  int _userGestureEpoch = 0;
  String? _pinnedMessageId;
  double _pinnedAlignment = 0;
  int? _unreadAnchorTime;
  bool _awaitingPosition = false;
  bool _navigatingToTarget = false;
  bool _scrollingToTarget = false;
  bool _initialPositionDone = false;
  bool _positioningInFlight = false;
  bool _initialTargetHandled = false;
  int _historyAutoloadSuppressCount = 0;
  bool get _historyAutoloadSuppressed =>
      _historyAutoloadSuppressCount > 0 || _navigatingToTarget;
  int _readMarkTime = 0;
  Timer? _readMarkTimer;
  bool _desktopReadViewportVisible = false;
  final GlobalKey _listKey = GlobalKey();
  final GlobalKey _unreadSeparatorKey = GlobalKey();
  final Object _profileHeroTag = UniqueKey();
  final ValueNotifier<bool> _hasText = ValueNotifier(false);
  bool _isLoading = true;
  bool _encryptionEnabled = false;
  final ValueNotifier<bool> _showAttachmentPanel = ValueNotifier(false);
  final List<DesktopAttachment> _desktopAttachments = [];
  bool _preparingDesktopAttachments = false;
  late final StickerPanelController _stickers;
  final ValueNotifier<UploadStatus> _uploadStatus = ValueNotifier(
    const UploadStatus(),
  );
  String? _uploadStatusJobId;
  ValueListenable<UploadBytes>? _uploadStatusBytes;
  StreamSubscription<Packet>? _pushSub;
  StreamSubscription<MessageEvent>? _messageEventSub;
  StreamSubscription<Map<String, CommentsInfo>>? _commentsInfoSub;
  StreamSubscription<CommentAddedEvent>? _commentSub;
  final Map<String, int> _commentCounts = {};
  final Set<String> _commentCountsRequested = {};
  bool get _commentsMode => widget.commentPostId != null;
  bool _commentsLoadingMore = false;
  bool _commentsHasMore = true;
  StreamSubscription<SessionState>? _connSub;
  final Map<String, ValueNotifier<Map<String, dynamic>?>> _reactionNotifiers =
      {};
  final ValueNotifier<ReactionAnimationEvent?> _reactionAnimation =
      ValueNotifier(null);
  int _reactionAnimationToken = 0;
  ChatReactionSettings _chatReactionSettings =
      ChatReactionSettings.unrestricted;
  int _chatDetailsRequest = 0;
  final ValueNotifier<int> _scheduledCount = ValueNotifier(0);

  bool get _usesChatReactionSettings => const {
    'CHAT',
    'GROUP',
    'CHANNEL',
  }.contains(chat?.type ?? widget.chatType);

  ChatReactionSettings _reactionSettingsFor(CachedMessage message) {
    if (message.isControl || message.id.startsWith('temp_')) {
      return ChatReactionSettings.disabled;
    }
    if (_commentsMode && message.id != widget.commentPostId) {
      return ChatReactionSettings.unrestricted;
    }
    return _usesChatReactionSettings
        ? _chatReactionSettings
        : ChatReactionSettings.unrestricted;
  }

  late final VoiceRecordController _voiceRec = VoiceRecordController(
    contextOf: () => context,
    isMounted: () => mounted,
    myId: () => _myId,
    onRecorded: _sendVoice,
  );

  late final VideoNoteController _note = VideoNoteController(
    contextOf: () => context,
    isMounted: () => mounted,
    onRecorded: _sendVideoNote,
    formatElapsed: formatVoiceElapsed,
    bottomInset: () => _composerHeight.value,
  );

  StreamSubscription<UploadJobEvent>? _uploadEventSub;

  ValueListenable<List<double>>? _photoProgressFor(CachedMessage m) =>
      UploadService.instance.progressFor(m.id);

  ValueNotifier<Map<String, dynamic>?> _reactionNotifierFor(CachedMessage m) {
    final existing = _reactionNotifiers[m.id];
    if (existing != null) return existing;
    final info = m.payload?['reactionInfo'];
    final notifier = ValueNotifier<Map<String, dynamic>?>(
      info is Map ? Map<String, dynamic>.from(info) : null,
    );
    _reactionNotifiers[m.id] = notifier;
    return notifier;
  }

  void _reactToMessage(CachedMessage message, String emoji) {
    if (!mounted || !_reactionSettingsFor(message).allows(emoji)) {
      return;
    }
    final notifier = _reactionNotifierFor(message);
    final previous = notifier.value;
    final applied = _applyLocalReaction(previous, emoji);
    notifier.value = applied;
    final isToggleOff = applied == null || applied['yourReaction'] == null;
    unawaited(_sendReaction(message, emoji, isToggleOff, previous));
  }

  Future<void> _sendReaction(
    CachedMessage message,
    String emoji,
    bool isToggleOff,
    Map<String, dynamic>? previous,
  ) async {
    ({bool ok, Map<String, dynamic>? info}) result;
    try {
      result = isToggleOff
          ? await messagesModule.cancelReaction(widget.chatId, message.id)
          : await messagesModule.setReaction(widget.chatId, message.id, emoji);
    } catch (_) {
      result = (ok: false, info: null);
    }
    if (!mounted) return;
    final notifier = _reactionNotifiers[message.id];
    if (notifier == null) return;
    if (!result.ok) {
      notifier.value = previous;
      Haptics.error();
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.msgActionsReactionUpdateFailed,
      );
      return;
    }
    notifier.value = result.info;
    _applyReactionInfoToMessage(message.id, result.info);
    final appliedReaction = result.info?['yourReaction']?.toString();
    if (!isToggleOff &&
        appliedReaction != null &&
        EmojiKeywordIndex.normalize(appliedReaction) ==
            EmojiKeywordIndex.normalize(emoji)) {
      final event = ReactionAnimationEvent(
        messageId: message.id,
        emoji: appliedReaction,
        token: ++_reactionAnimationToken,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reactionAnimation.value = event;
      });
    }
  }

  void _applyReactionInfoToMessage(
    String messageId,
    Map<String, dynamic>? info,
  ) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final payload = <String, dynamic>{...?_messages[idx].payload};
    if (info == null) {
      payload.remove('reactionInfo');
    } else {
      payload['reactionInfo'] = info;
    }
    _messages[idx] = _messages[idx].copyWith(payload: payload);
  }

  Map<String, dynamic>? _applyLocalReaction(
    Map<String, dynamic>? current,
    String emoji,
  ) {
    final counters = <String, int>{};
    final order = <String>[];
    final rawCounters = current?['counters'];
    if (rawCounters is List) {
      for (final c in rawCounters) {
        if (c is! Map) continue;
        final r = c['reaction']?.toString();
        if (r == null || r.isEmpty) continue;
        final n = c['count'];
        counters[r] = n is int ? n : 0;
        order.add(r);
      }
    }

    void decrement(String key) {
      final next = (counters[key] ?? 1) - 1;
      if (next <= 0) {
        counters.remove(key);
        order.remove(key);
      } else {
        counters[key] = next;
      }
    }

    final prev = current?['yourReaction']?.toString();
    String? your;
    if (prev != null &&
        EmojiKeywordIndex.normalize(prev) ==
            EmojiKeywordIndex.normalize(emoji)) {
      decrement(prev);
      your = null;
    } else {
      if (prev != null && prev.isNotEmpty) decrement(prev);
      if (!counters.containsKey(emoji)) order.add(emoji);
      counters[emoji] = (counters[emoji] ?? 0) + 1;
      your = emoji;
    }

    if (counters.isEmpty) return null;
    final total = counters.values.fold<int>(0, (a, b) => a + b);
    return {
      'counters': [
        for (final key in order) {'reaction': key, 'count': counters[key]},
      ],
      'yourReaction': ?your,
      'totalCount': total,
    };
  }

  void _pruneReactionNotifiers() {
    final liveIds = _messages.map((m) => m.id).toSet();
    final dead = _reactionNotifiers.keys
        .where((id) => !liveIds.contains(id))
        .toList();
    for (final id in dead) {
      _reactionNotifiers.remove(id)?.dispose();
    }
    _messageKeys.removeWhere((id, _) => !liveIds.contains(id));
  }

  int _otherStatus = 0;
  int? _otherSeenTime;

  final ValueNotifier<CachedMessage?> _replyTo = ValueNotifier(null);
  final ValueNotifier<List<CachedMessage>> _pendingForwards = ValueNotifier(
    const [],
  );
  static const bool _crossChatReplySupported = false;
  int? _replySourceChatId;
  ForwardRequest? _forwardRequest;
  bool _forwardSending = false;
  final ValueNotifier<String?> _highlightMessageId = ValueNotifier(null);
  Timer? _highlightTimer;
  final ValueNotifier<double?> _jumpCacheExtent = ValueNotifier<double?>(null);
  Timer? _goToMessageSettleTimer;
  static const double _jumpCacheExtentPx = 800.0;

  late final RouteSettle _routeSettle = RouteSettle(isMounted: () => mounted);

  late final ChatSearchController _search;
  late final AnimationController _searchAnim;
  final FocusNode _searchFocusNode = FocusNode();

  late final ChatPrankController _prank = ChatPrankController(
    vsync: this,
    contextOf: () => context,
    isMounted: () => mounted,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  final ValueNotifier<String> _headerStatusNotifier = ValueNotifier('');
  final ValueNotifier<int> _otherReadTime = ValueNotifier(0);
  late final AnimationController _attachAnim;
  late final CommandPanelController _commandPanel;
  late final MentionPanelController _mentionPanel;

  String _nextTempId() => OutgoingId.temporary();
  late AnimationController _shimmerController;
  Timer? _shimmerStartTimer;
  bool _previewChat = false;
  bool _subscribing = false;
  String? _channelLink;
  final ChatController _chatController = ChatController();

  List<CachedMessage> get _messages => _chatController.messages;
  set _messages(List<CachedMessage> v) => _chatController.messages = v;
  ValueNotifier<int> get _messagesRev => _chatController.messagesRev;
  bool get _historyKickedOff => _chatController.historyKickedOff;
  set _historyKickedOff(bool v) => _chatController.historyKickedOff = v;

  final GlobalKey _messageListKey = GlobalKey();
  _ChatMessageList? _messageListWidget;
  final Set<String> _deletingIds = {};

  static const double _avgMessageHeight = 72.0;
  static const double _historyPrefetchExtent = _avgMessageHeight * 8;
  static const double _scrollDownRevealExtent = _avgMessageHeight * 30;
  static const double _scrollDownRevealFactor = 0.6;
  static const double _scrollDownTeleportFactor = 2.0;
  static const double _glossyHeaderHeight = 76.0;
  static const double _glossySearchHeight = 58.0;
  static const double _pinnedBannerLift = 6.0;
  static const double _edgeFadeHeight = 24.0;
  static const double _scrollDownSize = 46.0;
  static const double _materialIconSlot = 48.0;
  static const double _unreadSeparatorHeight = 30.0;
  static const double _unreadSeparatorInset = 72.0;
  static const double _unreadAnchorFallbackAlignment = 0.3;
  static const int _jumpStallLimit = 8;
  static const int _jumpFrameLimit = 240;
  static const double _jumpStepMaxScreens = 4.0;

  final BackdropKey _barBackdrop = BackdropKey();
  final BackdropKey _pillBackdrop = BackdropKey();
  bool get _isLoadingMore => _chatController.isLoadingMore;
  bool get _hasMoreHistory => _chatController.hasMoreHistory;
  set _hasMoreHistory(bool v) => _chatController.hasMoreHistory = v;
  List<Object>? _combinedItemsCache;
  int? _combinedItemsKey;
  bool _floatingDateScheduled = false;
  int get _myId => _chatController.myId;
  set _myId(int v) => _chatController.myId = v;
  CachedChat? chat;
  bool _peerIsBot = false;
  bool _botStartRequested = false;
  ChatWallpaper? _wallpaper;

  bool get _composerFrosted =>
      AppAppearance.composerBackground != ComposerBackground.standard;

  bool get _composerUnderlap =>
      AppAppearance.chatChrome != ChatChromeStyle.color || _composerFrosted;

  bool get _materialComposer =>
      !ComposerChrome.isGlossy(AppAppearance.composerStyle);

  bool get _composerPaintsSurface {
    if (!_commentsMode &&
        widget.chatType == 'CHANNEL' &&
        _pendingForwards.value.isEmpty) {
      return false;
    }
    return _materialComposer && !_composerFrosted;
  }

  bool get _liquidChrome =>
      AppVisualStyle.current.value.glossyChrome &&
      ChatChromeMaterial.isLiquid(AppAppearance.chatChrome);

  ChatChromeStyle get _effectiveChrome {
    final chrome = AppAppearance.chatChrome;
    if (chrome == ChatChromeStyle.liquidGlass) {
      return ChatChromeStyle.transparent;
    }
    return chrome;
  }

  bool get _chromeVignette =>
      _effectiveChrome == ChatChromeStyle.none && _wallpaper == null;

  final ValueNotifier<double> _composerHeight = ValueNotifier(96);
  final ValueNotifier<double> _pinnedBannerHeight = ValueNotifier(0);

  final ValueNotifier<DateTime?> _floatingDate = ValueNotifier(null);
  Timer? _floatingDateTimer;
  late final AnimationController _floatingDateAnimController;
  late final CurvedAnimation _floatingDateCurved;
  late final AnimationController _scrollDownAnimController;
  late final CurvedAnimation _scrollDownCurved;
  bool _scrollDownVisible = false;
  final ValueNotifier<int> _newMessageCount = ValueNotifier(0);
  bool _clearCountScheduled = false;
  bool _retainOffsetOnce = false;
  late final ScrollPhysics _listPhysics = RetainOffsetScrollPhysics(
    retain: _consumeRetainOffset,
  );
  GlobalKey _messageSliverKey = GlobalKey();
  final List<_ChatReturnAnchor> _returnStack = [];
  bool _returningToAnchor = false;
  final Set<String> _arrivals = {};
  final ValueNotifier<int> _otherUnread = ValueNotifier(0);
  final ValueNotifier<bool> _animojiHold = ValueNotifier(true);

  final ValueNotifier<Set<String>> _selectedIds = ValueNotifier(const {});
  final ValueNotifier<MessageTextSelectionDrag> _textSelectionDrag =
      ValueNotifier((position: null, active: false));
  final ValueNotifier<MessageTextSelectionRequest?> _textSelection =
      ValueNotifier(null);
  final MessageTextSelectionController _textSelectionController =
      MessageTextSelectionController();
  late final AnimationController _selectionAnim;

  bool get _selectionMode => _selectedIds.value.isNotEmpty;

  void _prewarmQuickReactions() {
    if (!mounted || !RlottieEngine.instance.available) return;
    final dpr = (MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2.0).clamp(
      1.0,
      2.0,
    );
    final px = ((44.0 * dpr).clamp(96.0, 512.0) / 32).ceil() * 32;
    for (final a in animojiModule.quickAnimojis) {
      for (final url in [a.lottieUrl, a.lottiePlayUrl]) {
        if (url != null && url.isNotEmpty) {
          unawaited(RlottieEngine.instance.prewarm(url, px));
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _previewChat = widget.channelSubscribed == false;
    if (!_commentsMode) _wallpaper = _effectiveWallpaper(widget.accountId ?? 0);
    _chatController.chatId = widget.chatId;
    _chatController.isMounted = () => mounted;
    final post = widget.postMessage;
    if (_commentsMode && post != null) _messages = [post];
    ChatScreen._open.add(this);
    unawaited(PushService.clearChatNotification(widget.chatId));
    if (!_commentsMode) {
      unawaited(NotificationBridge.instance.setActiveChat(widget.chatId));
    }
    unawaited(
      animojiModule
          .ensureLoaded()
          .then((_) {
            _prewarmQuickReactions();
            if (mounted) _bumpMessages();
          })
          .catchError((_) {}),
    );
    WidgetsBinding.instance.addObserver(this);
    _uploadEventSub = UploadService.instance.events.listen(_onUploadEvent);
    _syncUploadStatus();
    chats.chatsChanged.addListener(_onChatsBump);
    chats.historyResyncRevision.addListener(_onPushHistoryResync);
    _messageEdit.composerChanges.addListener(_onTextChanged);
    _scrollController.addListener(_onScrollForDate);
    _scrollController.addListener(_maybeLoadMoreHistory);
    _scrollController.addListener(_recordScrollPixels);
    _scrollController.addListener(_scheduleReadMarker);
    _scrollController.addListener(_updateScrollDownVisible);
    MediaPlayback.instance.enterChat(widget.chatId);
    AppVisualStyle.current.addListener(_onVisualStyleChanged);
    AppChatChrome.current.addListener(_onVisualStyleChanged);
    AppComposerStyle.current.addListener(_onVisualStyleChanged);
    AppComposerBackground.current.addListener(_onVisualStyleChanged);
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _attachAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _stickers = StickerPanelController(
      vsync: this,
      onSendTyping: () => messagesModule.sendTyping(widget.chatId, 'STICKER'),
    );
    _showAttachmentPanel.addListener(_onAttachPanelToggle);
    _commandPanel = CommandPanelController(
      vsync: this,
      textOf: () => _messageEdit.isEditing ? '' : _messageController.text,
      onSelected: _onCommandSelected,
    );
    _mentionPanel = MentionPanelController(
      vsync: this,
      loadMembers: (marker, count) => chats.getChatMembers(
        api,
        widget.chatId,
        marker: marker,
        count: count,
        staleWhileRevalidate: true,
      ),
      enabled: _mentionsAvailable,
      selfId: () => _myId,
      valueOf: () => _messageController.value,
      onSelected: _onMentionSelected,
    );
    _selectionAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _searchAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _search = ChatSearchController(
      chatId: widget.chatId,
      isMounted: () => mounted,
    );
    final incomingReply = widget.replyRequest;
    if (incomingReply != null) {
      _replyTo.value = incomingReply.message;
      _replySourceChatId = incomingReply.sourceChatId == widget.chatId
          ? null
          : incomingReply.sourceChatId;
    }
    final incomingForward = widget.forwardRequest;
    if (incomingForward != null) {
      _forwardRequest = incomingForward;
      _pendingForwards.value = incomingForward.messages;
    }
    _pushSub = api.pushStream
        .where(
          (p) =>
              p.opcode == Opcode.notifTyping ||
              p.opcode == Opcode.notifMsgDelayed,
        )
        .listen(_onIncomingPush);
    _messageEventSub = chats.messageEvents
        .where((e) => e.chatId == widget.chatId)
        .listen(_onMessageEvent);
    if (_commentsMode) {
      _commentSub = commentsModule.commentStream
          .where(
            (e) =>
                e.chatId == widget.chatId && e.postId == widget.commentPostId,
          )
          .listen(_onLiveComment);
    } else if (widget.chatType == 'CHANNEL') {
      _commentsInfoSub = commentsModule.infoStream.listen(_onCommentsInfo);
    }
    ChatActivityStore.instance
        .listenable(widget.chatId)
        .addListener(_recomputeHeaderStatus);
    ChatMembersStore.instance
        .listenable(widget.chatId)
        .addListener(_recomputeHeaderStatus);
    _connSub = api.stateStream.listen((_) {
      if (mounted) _recomputeHeaderStatus();
    });
    debugForceOffline.addListener(_recomputeHeaderStatus);
    PresenceFetch.revision.addListener(_onPresenceChanged);
    ContactsModule.revision.addListener(_onContactsChanged);
    _floatingDateAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _floatingDateAnimController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) _floatingDate.value = null;
    });
    _floatingDateCurved = CurvedAnimation(
      parent: _floatingDateAnimController,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _scrollDownAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _scrollDownCurved = CurvedAnimation(
      parent: _scrollDownAnimController,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _localPreload = _fastPreloadCache().catchError((Object error) {
      logger.w('Local history unavailable: $error');
    });
    unawaited(_loadChatDetails());
    WidgetsBinding.instance.addPostFrameCallback(_onFirstFrameRendered);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_usesDesktopReadVisibility || _commentsMode) return;
    final tickersEnabled = TickerMode.valuesOf(context).enabled;
    final visible = _isRouteCurrent && tickersEnabled;
    if (visible && !_desktopReadViewportVisible) _scheduleReadMarker();
    _desktopReadViewportVisible = visible;
  }

  bool get _usesDesktopReadVisibility =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void reloadAfterReconnect() {
    if (!_historyKickedOff) return;
    unawaited(_loadHistory());
    unawaited(_loadChatDetails(forceRefresh: true));
    unawaited(_mentionPanel.preload());
  }

  Future<void> _loadChatDetails({bool forceRefresh = false}) async {
    if (!_usesChatReactionSettings) return;
    final session = api.sessionEpoch;
    final request = ++_chatDetailsRequest;
    bool isCurrent() =>
        mounted &&
        api.sessionEpoch == session &&
        _chatDetailsRequest == request;

    var settings = ChatReactionSettings.unrestricted;
    try {
      final info = (await ChatInfoFetch.get(
        widget.chatId,
        forceRefresh: forceRefresh,
      ))?.raw;
      if (!isCurrent()) return;
      final link = info?['link'];
      if ((chat?.type ?? widget.chatType) == 'CHANNEL' &&
          link is String &&
          link.isNotEmpty) {
        _channelLink = link;
      }
      settings = await messagesModule.resolveChatReactionSettings(
        widget.chatId,
        info?['reactions'],
      );
      if (settings.isActive &&
          settings.includedReactionIds == null &&
          !AnimojiModule.fallbackReactions.any(settings.allows)) {
        await EmojiKeywordIndex.instance.ensureLoaded();
      }
    } catch (_) {}
    if (isCurrent() && settings != _chatReactionSettings) {
      _chatReactionSettings = settings;
      _messagesRev.value++;
    }
  }

  Future<void> _loadPeerKind() async {
    if (widget.chatType != 'DIALOG' || _myId == 0) return;
    final peerId = widget.chatId ^ _myId;
    if (peerId <= 0) return;
    final cached = ContactInfoFetch.peek(peerId, allowStale: true);
    if (cached != null) _applyPeerInfo(peerId, cached);
    final info = await ContactInfoFetch.get(peerId);
    if (info != null) _applyPeerInfo(peerId, info);
    if ((info ?? cached)?.isBot ?? false) {
      unawaited(BotInfoFetch.get(peerId));
    }
  }

  void _applyPeerInfo(int peerId, ContactInfo info) {
    if (!mounted) return;
    final avatar = info.avatarUrl;
    final avatarIsNew =
        avatar != null &&
        avatar.isNotEmpty &&
        ContactCache.getAvatar(peerId) != avatar;
    if (avatarIsNew) ContactCache.putAvatar(peerId, avatar);
    if (_peerIsBot == info.isBot && !avatarIsNew) return;
    setState(() => _peerIsBot = info.isBot);
  }

  late final Future<void> _localPreload;

  Future<void> _fastPreloadCache() async {
    final p = await AppDatabase.loadActiveProfile();
    if (!mounted) return;
    _myId = p?.id ?? 0;
    if (!_commentsMode) unawaited(_loadWallpaper());
    _restoreDesktopPanel();
    _mentionPanel.update();
    unawaited(_chatController.loadEditTimeout());
    if (p != null && p.id != 0) {
      final myName = [
        p.firstName,
        p.lastName,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
      if (myName.isNotEmpty) ContactCache.put(p.id, myName);
      ContactCache.putAvatar(p.id, p.baseUrl);
    }
    if (_commentsMode) return;
    _restoreDraft();
    _draftController.addListener(_scheduleDraftSave);
    unawaited(_loadPeerKind());
    unawaited(_loadEncryption());
    unawaited(_refreshBadge());

    try {
      final chatRows = await chats.getChat(_myId, widget.chatId);
      if (!mounted) return;
      if (chatRows.isNotEmpty) {
        final channelSubscribed =
            widget.chatType != 'CHANNEL' ||
            await AppDatabase.isChatInList(_myId, widget.chatId);
        if (!mounted) return;
        setState(() {
          chat = chatRows.first;
          if (widget.chatType == 'CHANNEL') {
            _previewChat = !channelSubscribed;
          }
        });
        _bumpMessages();
        _seedPresenceFromChat();
        _recomputeHeaderStatus();
        _syncOtherReadTime();
      }
    } catch (_) {}

    _resolveUnreadAnchor();

    final cached = MessageSessionCache.get(_myId, widget.chatId);
    if (cached != null && cached.messages.isNotEmpty) {
      setState(() {
        _chatController.mergeMessages(cached.messages);
        _hasMoreHistory = !cached.reachedStart;
      });
      _mergePendingMedia();
      _syncReactionNotifiersFromMessages();
      unawaited(_requestCommentCounts());
      _revealOrHoldInitial();
      return;
    }

    final firstRows = await AppDatabase.loadMessages(
      _myId,
      widget.chatId,
      limit: 20,
      onlyVisible: !KometSettings.viewDeleted.value,
    );
    if (!mounted) return;
    if (firstRows.isNotEmpty) {
      final first = firstRows.reversed
          .map((r) => CachedMessage.fromDbRow(r))
          .toList();
      setState(() {
        _chatController.mergeMessages(first);
      });
      _mergePendingMedia();
      unawaited(_requestCommentCounts());
      _revealOrHoldInitial();
    }
  }

  void _resolveUnreadAnchor() {
    final c = chat;
    _readMarkTime = c?.participants[_myId] ?? 0;
    if (c == null || c.unreadCount <= 0) {
      _unreadAnchorTime = null;
    } else {
      final myMark = c.participants[_myId] ?? 0;
      _unreadAnchorTime = myMark > 0 ? myMark : null;
    }
    _awaitingPosition = c != null && c.unreadCount > 0;
  }

  void _resolveCountBasedAnchor() {
    final c = chat;
    if (c == null || c.unreadCount <= 0 || _messages.isEmpty) return;
    final unread = c.unreadCount;
    final inWindow = unread - _chatController.newerEvictedCount;
    if (inWindow >= 0 && _messages.length > inWindow) {
      _unreadAnchorTime = _messages[_messages.length - inWindow - 1].time;
    } else if (!_hasMoreHistory) {
      _unreadAnchorTime = _messages.first.time - 1;
    }
  }

  void _revealOrHoldInitial() {
    if (_awaitingPosition && !_canPositionNow()) return;
    setState(() {
      _isLoading = false;
      _onLoadingFinished();
    });
  }

  bool _canPositionNow() {
    if (_unreadAnchorTime == null) _resolveCountBasedAnchor();
    final ua = _unreadAnchorTime;
    if (ua == null) return false;
    final firstUnread = _messages.indexWhere((m) => m.time > ua);
    if (firstUnread == -1) return _newestMessageLoaded();
    return firstUnread > 0 || !_hasMoreHistory;
  }

  bool _newestMessageLoaded() {
    if (_messages.isEmpty) return false;
    final serverLast = chat?.lastMsgTime ?? 0;
    return _messages.last.time >= serverLast;
  }

  void _onFirstFrameRendered(Duration _) {
    if (!mounted) return;
    if (isDesktopPlatform &&
        _isRouteCurrent &&
        TickerMode.valuesOf(context).enabled &&
        _messageFocusNode.context != null) {
      _messageFocusNode.requestFocus();
    }
    if (widget.embedded) {
      _routeSettle.settleNow();
    } else {
      _routeSettle.bind(context);
    }
    unawaited(_mentionPanel.preload());
    _routeSettle.run(_kickoffHistory);
  }

  void _kickoffHistory() {
    _animojiHold.value = false;
    if (_historyKickedOff) return;
    _historyKickedOff = true;
    _shimmerStartTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted || !_isLoading) return;
      _shimmerController.repeat();
    });
    unawaited(_loadHistory().then((_) => _sendPendingBotStart()));
  }

  bool get _isRouteCurrent {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  Future<void> _sendPendingBotStart() async {
    final payload = widget.botStartPayload;
    if (payload == null || _botStartRequested || !mounted) return;
    _botStartRequested = true;
    await _sendBotStart(payload);
  }

  Future<void> _sendBotStart(String startPayload) async {
    if (_myId == 0) {
      final profile = await AppDatabase.loadActiveProfile();
      if (!mounted) return;
      _myId = profile?.id ?? 0;
    }
    try {
      final sent = await messagesModule.sendBotStart(
        widget.chatId,
        startPayload,
      );
      if (!mounted) return;
      if (sent == null) {
        showCustomNotification(context, 'Не удалось запустить бота');
        return;
      }
      await _persistOutgoing(
        CachedMessage.fromPushPayload(_myId, widget.chatId, sent),
      );
    } catch (_) {
      if (mounted) showCustomNotification(context, 'Не удалось запустить бота');
    }
  }

  void _onLoadingFinished() {
    _shimmerStartTimer?.cancel();
    _shimmerStartTimer = null;
    _applyInitialPositioning();
  }

  void _recordScrollPixels() {
    if (!_scrollController.hasClients) return;
    if (_initialPositionDone &&
        _scrollController.position.userScrollDirection !=
            ScrollDirection.idle) {
      _userDidScroll = true;
      _pinnedMessageId = null;
    }
  }

  double _unreadAnchorAlignment() {
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox || listBox.size.height <= 0) {
      return _unreadAnchorFallbackAlignment;
    }
    final separator =
        _unreadSeparatorKey.currentContext?.size?.height ??
        _unreadSeparatorHeight;
    final glossy = AppVisualStyle.current.value.glossyChrome;
    final chromeBottom = _effectiveChrome == ChatChromeStyle.color
        ? 0.0
        : MediaQuery.paddingOf(context).top +
              (glossy ? _glossyHeaderHeight : kToolbarHeight) +
              _pinnedBannerHeight.value;
    final desiredTop = chromeBottom + separator + _unreadSeparatorInset;
    return (desiredTop / listBox.size.height).clamp(0.0, 0.5);
  }

  void _positionToMessage(String messageId) {
    _pinnedMessageId = messageId;
    _jumpCacheExtent.value = _jumpCacheExtentPx;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pinnedAlignment = _unreadAnchorAlignment();
      _scrollToLoadedMessage(
        messageId,
        alignment: _pinnedAlignment,
        highlight: false,
        notifyIfMissing: false,
        onSettled: () {
          if (!mounted) return;
          setState(_markPositioned);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _jumpCacheExtent.value = null;
          });
        },
      );
    });
  }

  void _reapplyPinIfNeeded() {
    final id = _pinnedMessageId;
    if (id == null || _userDidScroll || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pinnedMessageId != id || _userDidScroll) return;
      _alignLoadedMessage(id, _pinnedAlignment, 0);
    });
  }

  void _applyInitialPositioning() {
    if (_initialPositionDone) {
      if (_shimmerController.isAnimating) _shimmerController.stop();
      _scheduleReadMarker();
      return;
    }
    if (_positioningInFlight) return;
    if (_commentsMode) {
      _initialPositionDone = true;
      _markPositioned();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
      return;
    }
    if (_messages.isEmpty) {
      if (!_hasMoreHistory) _markPositioned();
      return;
    }

    final c = chat;
    if (c != null && c.unreadCount > 0) {
      if (_unreadAnchorTime == null) _resolveCountBasedAnchor();
      final ua = _unreadAnchorTime;
      if (ua == null) {
        if (_hasMoreHistory) {
          _positioningInFlight = true;
          unawaited(_loadUntilUnreadReady());
        } else {
          _markPositioned();
        }
        return;
      }
      final firstUnread = _messages.indexWhere((m) => m.time > ua);
      if (firstUnread == -1) {
        _markPositioned();
        return;
      }
      if (firstUnread > 0 || !_hasMoreHistory) {
        _initialPositionDone = true;
        _positionToMessage(_messages[firstUnread].id);
      } else {
        _positioningInFlight = true;
        unawaited(_loadUntilUnreadReady());
      }
      return;
    }

    _markPositioned();
  }

  void _markPositioned() {
    _positioningInFlight = false;
    _initialPositionDone = true;
    _awaitingPosition = false;
    _isLoading = false;
    if (_shimmerController.isAnimating) _shimmerController.stop();
    _scheduleReadMarker();
    _maybeRunInitialTarget();
  }

  void _maybeRunInitialTarget() {
    if (_initialTargetHandled || widget.initialMessageId == null) return;
    _initialTargetHandled = true;
    _beginTargetNavigation();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_navigateToInitialMessage());
    });
  }

  void _beginTargetNavigation() {
    _navigatingToTarget = true;
    _jumpCacheExtent.value = _jumpCacheExtentPx;
    _goToMessageSettleTimer?.cancel();
    if (!_shimmerController.isAnimating) _shimmerController.repeat();
  }

  void _finishTargetNavigation() {
    _goToMessageSettleTimer?.cancel();
    if (!mounted) {
      _navigatingToTarget = false;
      return;
    }
    if (_navigatingToTarget) {
      setState(() => _navigatingToTarget = false);
    }
    if (_shimmerController.isAnimating) _shimmerController.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpCacheExtent.value = null;
    });
  }

  void _restoreDesktopPanel() {
    final panel = DesktopChatPanel.of(context);
    if (panel == null || panel.current != null || _commentsMode) return;
    switch (panel.remembered(_myId)) {
      case ChatPanelKind.info:
        _openChatInfo();
      case ChatPanelKind.insert:
        if (widget.chatType != 'CHANNEL') _toggleStickerPanel();
      case null:
        break;
    }
  }

  void _openHeaderProfile() {
    if (!usesDesktopProfileDialog(context)) {
      _openChatInfo();
      return;
    }
    unawaited(
      openChatProfile(
        context,
        chatId: widget.chatId,
        name: _headerName(),
        imageUrl: _headerAvatarUrl(),
        chatType: widget.chatType,
        dialogPeerId: _resolveOtherId(),
      ),
    );
  }

  void _openChatInfo({ChatInfoTab? initialTab}) {
    final panel = DesktopChatPanel.of(context);
    final pane = DesktopDetailPane.maybeOf(context, DesktopDetailKind.chatInfo);
    if (panel == null && pane != null && pane.isOpen && initialTab == null) {
      pane.close();
      return;
    }
    if (panel != null) _stickers.hide();
    final navigator = Navigator.of(context);
    final chatRoute = ModalRoute.of(context);
    Widget buildInfo(BuildContext context) {
      return ChatInfoScreen(
        chatId: widget.chatId,
        name: _headerName(),
        imageUrl: _headerAvatarUrl(),
        chatType: widget.chatType,
        heroTag: pane == null ? _profileHeroTag : null,
        initialTab: initialTab,
        openedFromChat: true,
        inDesktopPane: pane != null,
        onSearch: panel == null
            ? null
            : () {
                panel.pane.close();
                _openSearch();
              },
        onChatRemoved: pane == null
            ? null
            : () {
                pane.close();
                widget.onClose?.call();
              },
        onJumpToMessage: chatRoute == null && pane == null
            ? null
            : (messageId, time) {
                if (pane != null) {
                  pane.close();
                } else {
                  navigator.popUntil((r) => r == chatRoute);
                }
                if (mounted) _requestGoToMessage(messageId, time);
              },
      );
    }

    if (panel != null) {
      panel.toggle(
        _myId,
        ChatPanelKind.info,
        buildInfo,
        replace: initialTab != null,
      );
      return;
    }
    final route = MaterialPageRoute<void>(builder: buildInfo);
    if (pane == null) {
      navigator.push(route);
    } else {
      unawaited(pane.open(route));
    }
  }

  late final PhotoViewerActions _photoActions = PhotoViewerActions(
    goToMessage: _requestGoToMessage,
    forward: _forwardMessageById,
    delete: (messageId, senderId) =>
        _confirmDeleteMessage(messageId, senderId == _myId),
    viewAllMedia: () => _openChatInfo(initialTab: ChatInfoTab.media),
  );

  void _forwardMessageById(String messageId) {
    final message = _messages.where((m) => m.id == messageId).firstOrNull;
    if (message == null) {
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.chatMessageNotLoaded,
      );
      return;
    }
    unawaited(_forwardMessages([message]));
  }

  void _requestGoToMessage(String id, int time) {
    if (!mounted) return;
    setState(_beginTargetNavigation);
    _goToMessageSettleTimer = Timer(const Duration(milliseconds: 340), () {
      if (mounted) unawaited(_runGoToMessage(id, time));
    });
  }

  Future<void> _loadUntilUnreadReady() async {
    await _walkHistoryBack(
      reached: () {
        if (!_awaitingPosition) return true;
        if (_unreadAnchorTime == null) _resolveCountBasedAnchor();
        final ua = _unreadAnchorTime;
        return ua != null && _messages.indexWhere((m) => m.time > ua) > 0;
      },
      maxPages: 15,
    );
    if (!mounted) return;
    if (_awaitingPosition && _unreadAnchorTime == null) {
      _resolveCountBasedAnchor();
    }
    final ua = _unreadAnchorTime;
    final idx = ua == null ? -1 : _messages.indexWhere((m) => m.time > ua);
    _positioningInFlight = false;
    _initialPositionDone = true;
    if (idx >= 0) {
      _positionToMessage(_messages[idx].id);
    } else {
      setState(_markPositioned);
    }
  }

  void _scheduleReadMarker() {
    _readMarkTimer?.cancel();
    _readMarkTimer = Timer(
      const Duration(milliseconds: 350),
      _updateReadMarker,
    );
  }

  void _updateReadMarker() {
    if (_commentsMode) return;
    if (!mounted || _myId == 0 || _messages.isEmpty) return;
    if (_usesDesktopReadVisibility &&
        (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
            !identical(ChatScreen._visibleDesktopChat, this))) {
      return;
    }
    if (_awaitingPosition || _navigatingToTarget || !_initialPositionDone) {
      return;
    }
    if (!_scrollController.hasClients) return;
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox) return;
    final viewportBottom = listBox.size.height;
    if (viewportBottom <= 0) return;

    CachedMessage? candidate;
    int topIndex = -1;
    for (int i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      final ctx = _messageKeys[m.id]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
      final bottom = top + box.size.height;
      if (bottom <= 0 || top >= viewportBottom) continue;
      if (!m.id.startsWith('temp_')) candidate ??= m;
      topIndex = i;
    }
    if (candidate == null) return;

    final atBottom = !_chatController.hasNewerHistory &&
        candidate.id == _chatController.newestPersisted?.id;

    if (_unreadAnchorTime != null &&
        _userDidScroll &&
        _unreadSeparatorScrolledPast(
          atBottom,
          topIndex,
          listBox,
          viewportBottom,
        )) {
      _unreadAnchorTime = null;
      _bumpMessages();
    }

    if (candidate.time <= _readMarkTime) return;
    _readMarkTime = candidate.time;
    final remaining = _messages
        .where((m) => m.time > _readMarkTime && m.senderId != _myId)
        .length;
    unawaited(
      chats.markReadUpTo(
        api,
        _myId,
        widget.chatId,
        candidate.id,
        candidate.time,
        remaining: _chatController.hasNewerHistory || _chatController.hasGap
            ? null
            : remaining,
      ),
    );
  }

  bool _unreadSeparatorScrolledPast(
    bool atBottom,
    int topIndex,
    RenderBox listBox,
    double viewportBottom,
  ) {
    if (atBottom) return true;
    final ua = _unreadAnchorTime;
    if (ua == null) return false;
    final firstUnread = _messages.indexWhere((m) => m.time > ua);
    if (firstUnread == -1) return true;
    if (topIndex >= 0 && topIndex > firstUnread) return true;
    final box = _messageKeys[_messages[firstUnread].id]?.currentContext
        ?.findRenderObject();
    if (box is RenderBox && box.attached) {
      final top = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
      if (top <= 0) return true;
    }
    return false;
  }

  Future<void> _markMessageUnread(CachedMessage message) async {
    final unread = await chats.markUnread(
      api,
      _myId,
      widget.chatId,
      message.time,
    );
    if (!mounted) return;
    if (unread == null) {
      showCustomNotification(context, 'Не удалось пометить непрочитанным');
      return;
    }
    Navigator.of(context).pop();
  }

  bool _canShowReadBy(CachedMessage message) {
    if (message.isControl || message.deleted) return false;
    if (int.tryParse(message.id) == null) return false;
    final type = chat?.type ?? widget.chatType;
    return type == 'CHAT' || type == 'GROUP';
  }

  Future<List<MessageReader>> _loadReadBy(CachedMessage message) async {
    final marks = await chats.getReadMarks(api, _myId, widget.chatId);
    final reactions = await messagesModule.getDetailedReactions(
      widget.chatId,
      message.id,
    );

    final readerIds = <int>{
      ...marks.entries.where((e) => e.value >= message.time).map((e) => e.key),
      ...reactions.keys,
    }..removeAll({_myId, message.senderId});
    if (readerIds.isEmpty || !mounted) return const [];

    await messagesModule.ensureContactNames(readerIds);
    await animojiModule.ensureLoaded();
    if (!mounted) return const [];

    final animojiByEmoji = {
      for (final animoji in animojiModule.animojis)
        EmojiKeywordIndex.normalize(animoji.emoji): animoji,
    };
    final unknownName = AppLocalizations.of(
      context,
    )!.msgActionsReadByUnknownUser;

    final readers = readerIds.map((id) {
      final emoji = reactions[id];
      final animoji = emoji == null
          ? null
          : animojiByEmoji[EmojiKeywordIndex.normalize(emoji)];
      final name = ContactCache.get(id);
      return MessageReader(
        id: id,
        name: name == null || name.isEmpty ? unknownName : name,
        avatarUrl: ContactCache.getAvatar(id),
        reaction: emoji == null
            ? null
            : ReactionEmoji(
                emoji: emoji,
                animationUrl: animoji?.lottieUrl,
                staticUrl: animoji?.iconUrl,
              ),
      );
    }).toList();

    readers.sort((a, b) {
      final aReacted = a.reaction != null;
      final bReacted = b.reaction != null;
      if (aReacted != bReacted) return aReacted ? -1 : 1;
      return (marks[b.id] ?? 0).compareTo(marks[a.id] ?? 0);
    });
    return readers;
  }

  bool _canPinMessage(CachedMessage message) {
    if (message.isControl) return false;
    if (int.tryParse(message.id) == null) return false;
    return chat?.canPinMessages(_myId) ?? false;
  }

  Future<void> _togglePinMessage(CachedMessage message) async {
    final messageId = int.tryParse(message.id);
    if (messageId == null) return;
    final previousChat = chat;
    final willUnpin = chat?.pinnedMsgId == messageId;
    if (willUnpin) {
      _applyPinnedMessageLocally();
    } else {
      final preview = _pinnedPreviewFor(message);
      _applyPinnedMessageLocally(
        messageId: messageId,
        text: preview.text,
        time: message.time,
        isPreview: preview.isPreview,
      );
    }
    final error = await chats.setPinnedMessage(
      api,
      chatId: widget.chatId,
      messageId: willUnpin ? null : messageId,
      notify: !willUnpin,
    );
    if (!mounted) return;
    if (error != null) {
      if (previousChat != null) setState(() => chat = previousChat);
      showCustomNotification(context, error);
      return;
    }
    showCustomNotification(
      context,
      willUnpin ? 'Сообщение откреплено' : 'Сообщение закреплено',
    );
  }

  Future<void> _unpinCurrentMessage() async {
    final previousChat = chat;
    _applyPinnedMessageLocally();
    final error = await chats.setPinnedMessage(
      api,
      chatId: widget.chatId,
      messageId: null,
      notify: false,
    );
    if (!mounted) return;
    if (error != null) {
      if (previousChat != null) setState(() => chat = previousChat);
      showCustomNotification(context, error);
      return;
    }
    showCustomNotification(context, 'Сообщение откреплено');
  }

  ({String? text, bool isPreview}) _pinnedPreviewFor(CachedMessage message) {
    final payload = message.payload;
    if (payload != null) return pinnedMessagePreview(payload);
    return pinnedMessagePreview({
      'text': message.text,
      'attaches':
          message.attachments?.map((a) => a.toMap()).toList() ?? const [],
    });
  }

  void _applyPinnedMessageLocally({
    int? messageId,
    String? text,
    int? time,
    bool isPreview = false,
  }) {
    final current = chat;
    if (current == null) return;
    setState(() {
      chat = current.copyWith(
        pinnedMsgId: messageId,
        pinnedMsgText: text,
        pinnedMsgTime: time,
        pinnedMsgIsPreview: isPreview,
      );
    });
  }

  void _jumpToPinnedMessage() {
    final id = chat?.pinnedMsgId;
    if (id == null) return;
    final messageId = id.toString();
    if (_messages.any((m) => m.id == messageId)) {
      _scrollToLoadedMessage(messageId);
      return;
    }
    setState(_beginTargetNavigation);
    unawaited(_runGoToMessage(messageId, chat?.pinnedMsgTime ?? 0));
  }

  bool _badgeRefreshing = false;
  bool _badgeRefreshQueued = false;

  void _onChatsBump() {
    unawaited(_reloadChatMeta());
    if (_badgeRefreshing) {
      _badgeRefreshQueued = true;
      return;
    }
    unawaited(_runBadgeRefresh());
  }

  Future<void> _reloadChatMeta() async {
    if (_myId == 0) return;
    final rows = await chats.getChat(_myId, widget.chatId);
    if (!mounted || rows.isEmpty) return;
    final fresh = rows.first;
    final current = chat;
    if (current != null &&
        current.pinnedMsgId == fresh.pinnedMsgId &&
        current.pinnedMsgText == fresh.pinnedMsgText &&
        current.pinnedMsgTime == fresh.pinnedMsgTime &&
        current.pinnedMsgIsPreview == fresh.pinnedMsgIsPreview &&
        current.owner == fresh.owner &&
        current.unreadCount == fresh.unreadCount &&
        current.lastMsgTime == fresh.lastMsgTime &&
        mapEquals(current.participants, fresh.participants) &&
        current.options.length == fresh.options.length &&
        current.options.containsAll(fresh.options) &&
        current.admins.length == fresh.admins.length &&
        current.admins.containsAll(fresh.admins)) {
      return;
    }
    setState(() => chat = fresh);
    _syncOtherReadTime();
  }

  Future<void> _runBadgeRefresh() async {
    _badgeRefreshing = true;
    try {
      await _refreshBadge();
    } finally {
      _badgeRefreshing = false;
      if (_badgeRefreshQueued && mounted) {
        _badgeRefreshQueued = false;
        unawaited(_runBadgeRefresh());
      }
    }
  }

  Future<void> _refreshBadge() async {
    if (_myId == 0) return;
    final total = await AppDatabase.sumUnread(
      _myId,
      excludeChatId: widget.chatId,
      excludeChatIds: ArchivedChatsStore.instance.archivedChatIds(_myId),
    );
    if (mounted) _otherUnread.value = total;
  }

  Future<void> _loadHistory() async {
    await _localPreload;
    if (!mounted) return;
    if (_myId == 0) {
      final activeProfile = await AppDatabase.loadActiveProfile();
      if (!mounted) return;
      _myId = activeProfile?.id ?? 0;
    }
    if (_commentsMode) {
      await _loadCommentsHistory();
      return;
    }
    if (widget.chatType == 'DIALOG') {
      unawaited(_loadOtherPresence());
    }
    unawaited(_refreshScheduledCount());
    await _chatController.loadRemainingHistory(
      onApplyMerged: _applyMergedMessages,
      onLoadingFinished: () {
        setState(() {
          _isLoading = false;
          _onLoadingFinished();
        });
      },
      onPreview: () => _previewChat = true,
      onSenderNames: () {
        _loadForwardedSenderNames();
        _loadGroupSenderNames();
      },
    );
  }

  void _maybeLoadMoreHistory() {
    if (!_scrollController.hasClients) return;
    if (_historyAutoloadSuppressed) return;
    if (_isLoading) return;
    if (_commentsMode) {
      if (_commentsLoadingMore || !_commentsHasMore || _messages.isEmpty) {
        return;
      }
      final pos = _scrollController.position;
      if (pos.pixels - pos.minScrollExtent <= _historyPrefetchExtent) {
        unawaited(_loadMoreComments());
      }
      return;
    }
    _maybeFillGap();
    if (_chatController.hasNewerHistory &&
        !_isLoadingMore &&
        !_chatController.isLoadingNewer) {
      final pos = _scrollController.position;
      if (pos.pixels - pos.minScrollExtent <= _historyPrefetchExtent) {
        unawaited(_loadNewerHistory());
        return;
      }
    }
    if (_isLoadingMore || _chatController.isLoadingNewer || !_hasMoreHistory) {
      return;
    }
    if (_messages.isEmpty) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    if (pos.maxScrollExtent - pos.pixels <= _historyPrefetchExtent) {
      unawaited(_loadMoreHistory());
    }
  }

  void _maybeFillGap() {
    final controller = _chatController;
    if (!controller.hasGap || controller.loadingGap) return;
    final oldestRendered = _oldestRenderedMessageTime();
    for (final gap in controller.gaps) {
      if (!ChatController.gapFillLeavesViewportInPlace(gap, oldestRendered)) {
        continue;
      }
      unawaited(_fillGapForward(gap));
      return;
    }
  }

  int? _oldestRenderedMessageTime() {
    for (final message in _messages) {
      final box = _messageKeys[message.id]?.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached) return message.time;
    }
    return null;
  }

  Future<void> _fillGapForward(HistoryGap gap) =>
      _loadHistoryKeepingViewport(
        (anchor) => _chatController.fillGapForward(gap, beforeApply: anchor),
      );

  Future<void> _loadNewerHistory() => _loadHistoryKeepingViewport(
    (anchor) => _chatController.loadNewerHistory(beforeApply: anchor),
  );

  Future<void> _loadHistoryKeepingViewport(
    Future<int> Function(String? Function()) load,
  ) async {
    String? anchorId;
    double? anchorAt;
    double? anchorAlignment;
    final added = await load(() {
      final id = anchorId = _viewportAnchorId();
      if (id != null) {
        anchorAt = _messageContentOffset(id);
        anchorAlignment = _messageAlignmentInList(id);
      }
      return id;
    });
    if (!mounted) return;

    _updateScrollDownVisible();
    if (added == 0) return;
    _syncReactionNotifiersFromMessages();
    _pruneReactionNotifiers();
    _bumpMessages();

    _historyAutoloadSuppressCount++;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final id = anchorId;
      final at = anchorAt;
      if (id != null && at != null && !_restoreContentOffset(id, at)) {
        _historyAutoloadSuppressCount++;
        _alignLoadedMessage(
          id,
          anchorAlignment ?? 0,
          0,
          epoch: _userGestureEpoch,
          onSettled: () => _historyAutoloadSuppressCount--,
        );
      }
    } finally {
      _historyAutoloadSuppressCount--;
    }
    _loadForwardedSenderNames();
    _loadGroupSenderNames();
  }

  bool _consumeRetainOffset() {
    if (!_retainOffsetOnce) return false;
    _retainOffsetOnce = false;
    return true;
  }

  void _retainOffsetForNextLayout() {
    _retainOffsetOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _retainOffsetOnce = false;
    });
  }

  String? _viewportAnchorId() {
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox || !listBox.attached || !listBox.hasSize) {
      return null;
    }
    final height = listBox.size.height;
    String? newest;
    for (final message in _messages) {
      final box = _messageKeys[message.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final dy = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
      if (dy < height && dy + box.size.height > 0) newest = message.id;
    }
    return newest;
  }

  Future<void> _holdScrollAfterAppend(
    String? anchorId,
    double? anchorAt,
  ) async {
    if (anchorId == null || anchorAt == null) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients) return;
    if (_scrollController.position.userScrollDirection !=
        ScrollDirection.idle) {
      return;
    }
    _restoreContentOffset(anchorId, anchorAt);
  }

  double? _messageOffsetInList(String messageId) {
    final listBox = _listKey.currentContext?.findRenderObject();
    final box = _keyForMessage(messageId).currentContext?.findRenderObject();
    if (listBox is! RenderBox || box is! RenderBox || !box.attached) {
      return null;
    }
    return box.localToGlobal(Offset.zero, ancestor: listBox).dy;
  }

  double? _messageContentOffset(String messageId) {
    if (!_scrollController.hasClients) return null;
    final dy = _messageOffsetInList(messageId);
    if (dy == null) return null;
    return dy - _scrollController.position.pixels;
  }

  double? _messageAlignmentInList(String messageId) {
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox || listBox.size.height <= 0) return null;
    final dy = _messageOffsetInList(messageId);
    if (dy == null) return null;
    return (dy / listBox.size.height).clamp(0.0, 1.0);
  }

  bool _restoreContentOffset(String messageId, double before) {
    if (!_scrollController.hasClients) return false;
    final after = _messageContentOffset(messageId);
    if (after == null) return false;
    final delta = before - after;
    if (delta.abs() <= 0.5) return true;
    final pos = _scrollController.position;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if ((target - pos.pixels).abs() <= 0.5) return true;
    _scrollController.jumpTo(target);
    return true;
  }

  Future<bool> _loadMessageWindow(String messageId, int targetTime) async {
    final postId = widget.commentPostId;
    if (postId != null) {
      return _loadCommentWindow(postId, messageId, targetTime);
    }
    final found = await _chatController.loadMessageWindow(
      targetId: messageId,
      targetTime: targetTime,
    );
    if (!mounted || !found) return false;
    _syncReactionNotifiersFromMessages();
    _pruneReactionNotifiers();
    _bumpMessages();
    _loadForwardedSenderNames();
    _loadGroupSenderNames();
    return true;
  }

  Future<bool> _loadCommentWindow(
    String postId,
    String messageId,
    int targetTime,
  ) async {
    if (targetTime <= 0) return false;
    final comments = await commentsModule.fetchHistory(
      _myId,
      widget.chatId,
      postId,
      fromTime: targetTime + 1,
      forward: ChatController.jumpWindowAfter,
      backward: ChatController.jumpWindowBefore + 1,
      silent: true,
    );
    if (!mounted ||
        !comments.any(
          (message) => message.id == messageId && !message.isRemoved,
        )) {
      return false;
    }
    final existing = {for (final message in _messages) message.id};
    final fresh = comments
        .where((message) => existing.add(message.id))
        .toList();
    _messages = [..._messages, ...fresh]
      ..sort((a, b) => a.time.compareTo(b.time));
    _syncReactionNotifiersFromMessages();
    unawaited(_resolveCommentNames(fresh));
    _bumpMessages();
    return true;
  }

  Future<void> _walkHistoryBack({
    required bool Function() reached,
    required int maxPages,
    int targetTime = 0,
  }) async {
    if (reached()) return;
    _historyAutoloadSuppressCount++;
    try {
      var page = 0;
      while (mounted &&
          page < maxPages &&
          _hasMoreHistory &&
          !reached() &&
          (_messages.isEmpty || _messages.first.time > targetTime)) {
        page++;
        final before = _messages.isEmpty ? 0 : _messages.first.time;
        await _loadMoreHistory(
          resolveSenderNames: false,
          pageSize: ChatController.historyWalkPageSize,
          persist: false,
          keepViewport: false,
        );
        if (!mounted) return;
        final after = _messages.isEmpty ? 0 : _messages.first.time;
        if (after == before) break;
      }
    } finally {
      _historyAutoloadSuppressCount--;
    }
    if (!mounted) return;
    _chatController.persistSessionCache();
    _loadForwardedSenderNames();
    _loadGroupSenderNames();
  }

  Future<void> _loadMoreHistory({
    bool resolveSenderNames = true,
    int? pageSize,
    bool persist = true,
    bool keepViewport = true,
  }) async {
    Future<int> load(String? Function()? anchor) async {
      var count = 0;
      await _chatController.loadMoreHistory(
        pageSize: pageSize,
        persist: persist,
        anchorId: anchor,
        onLoadingStarted: _bumpMessages,
        onLoaded: (added) => count = added,
        onError: (_) {},
      );
      if (mounted && count == 0) _bumpMessages();
      return count;
    }

    if (keepViewport) {
      await _loadHistoryKeepingViewport(load);
    } else {
      final added = await load(null);
      if (!mounted || added == 0) return;
      _syncReactionNotifiersFromMessages();
      _pruneReactionNotifiers();
      _bumpMessages();
      if (resolveSenderNames) {
        _loadForwardedSenderNames();
        _loadGroupSenderNames();
      }
    }
  }

  void _applyMergedMessages(
    List<CachedMessage> decodedDesc, {
    bool markLoaded = false,
  }) {
    final changed = _chatController.mergeLatest(decodedDesc);
    unawaited(_requestCommentCounts());

    if (!changed && !markLoaded) return;

    setState(() {
      if (markLoaded) {
        _isLoading = false;
        _onLoadingFinished();
      }
    });
    if (changed) {
      _syncReactionNotifiersFromMessages();
      _pruneReactionNotifiers();
      _chatController.persistSessionCache();
      _reapplyPinIfNeeded();
    }
  }

  Future<void> _requestCommentCounts() async {
    if (_commentsMode) return;
    if ((chat?.type ?? widget.chatType) != 'CHANNEL') return;
    final pending = <String>[];
    for (final m in _messages) {
      if (m.isControl) continue;
      if (_commentCountsRequested.contains(m.id)) continue;
      _commentCountsRequested.add(m.id);
      pending.add(m.id);
    }
    if (pending.isEmpty) return;
    try {
      await commentsModule.fetchInfo(
        accountId: _myId,
        chatId: widget.chatId,
        postIds: pending,
      );
    } catch (_) {
      _commentCountsRequested.removeAll(pending);
    }
  }

  void _onCommentsInfo(Map<String, CommentsInfo> info) {
    if (!mounted) return;
    var changed = false;
    for (final m in _messages) {
      final count = info[m.id]?.totalCount;
      if (count == null) continue;
      if (_commentCounts[m.id] != count) {
        _commentCounts[m.id] = count;
        changed = true;
      }
    }
    if (changed) setState(() {});
  }

  String _commentsLabelFor(String postId) {
    final l10n = AppLocalizations.of(context)!;
    final count = _commentCounts[postId];
    if (count == null || count == 0) return l10n.commentsWrite;
    return l10n.commentsCount(count);
  }

  void _openComments(CachedMessage post) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              chatId: widget.chatId,
              name: widget.name,
              imageUrl: widget.imageUrl,
              chatType: 'CHANNEL',
              commentPostId: post.id,
              postMessage: _stripInlineKeyboard(post),
            ),
          ),
        )
        .then((_) => _refreshCommentCount(post.id));
  }

  void _refreshCommentCount(String postId) {
    if (!mounted) return;
    _commentCountsRequested.remove(postId);
    unawaited(_requestCommentCounts());
  }

  CachedMessage _stripInlineKeyboard(CachedMessage post) {
    final attaches = post.attachments;
    if (attaches == null || attaches.isEmpty) return post;
    final filtered = attaches
        .where((a) => a.type != AttachmentType.inlineKeyboard)
        .toList();
    if (filtered.length == attaches.length) return post;
    return post.copyWith(attachments: filtered);
  }

  Future<void> _loadCommentsHistory() async {
    final post = widget.postMessage;
    final List<CachedMessage> loaded;
    try {
      loaded = await commentsModule.fetchHistory(
        _myId,
        widget.chatId,
        widget.commentPostId!,
        fromTime: post?.time ?? DateTime.now().millisecondsSinceEpoch,
        forward: 30,
        backward: 0,
      );
    } catch (_) {
      if (mounted && _isLoading) {
        setState(() {
          _commentsHasMore = false;
          _isLoading = false;
          _onLoadingFinished();
        });
      }
      return;
    }
    if (!mounted) return;
    final comments = [...loaded]..sort((a, b) => a.time.compareTo(b.time));
    final currentPost = _messages
        .where((message) => message.id == widget.commentPostId)
        .firstOrNull;
    _messages = [?(currentPost ?? post), ...comments];
    _commentsHasMore = comments.isNotEmpty;
    _syncReactionNotifiersFromMessages();
    unawaited(_resolveCommentNames(comments));
    _bumpMessages();
    setState(() {
      _isLoading = false;
      _onLoadingFinished();
    });
  }

  Future<void> _loadMoreComments() async {
    if (_commentsLoadingMore || !_commentsHasMore || _messages.isEmpty) return;
    _commentsLoadingMore = true;
    final newest = _messages.last;
    try {
      final more = await commentsModule.fetchHistory(
        _myId,
        widget.chatId,
        widget.commentPostId!,
        fromTime: newest.time,
        forward: 30,
        backward: 0,
      );
      if (!mounted) return;
      for (final comment in more) {
        final tempId = comment.acknowledgedTempId;
        if (tempId != null) _settleOutgoing(tempId, comment);
      }
      final existing = _messages.map((m) => m.id).toSet();
      final fresh = more.where((c) => !existing.contains(c.id)).toList();
      if (fresh.isEmpty) {
        _commentsHasMore = false;
      } else {
        _messages = [..._messages, ...fresh]
          ..sort((a, b) => a.time.compareTo(b.time));
        _syncReactionNotifiersFromMessages();
        unawaited(_resolveCommentNames(fresh));
        _bumpMessages();
      }
    } finally {
      _commentsLoadingMore = false;
    }
  }

  void _onLiveComment(CommentAddedEvent event) {
    if (!mounted) return;
    final comment = event.comment;
    if (comment.senderId == _myId) {
      final tempId = comment.acknowledgedTempId;
      if (tempId != null) _settleOutgoing(tempId, comment);
      return;
    }
    if (_messages.any((m) => m.id == comment.id)) return;
    final nearBottom = _isNearListBottom();
    final anchorId = nearBottom ? null : _viewportAnchorId();
    final anchorAt = anchorId == null ? null : _messageContentOffset(anchorId);
    if (!nearBottom) _retainOffsetForNextLayout();
    _appendLiveMessage(comment);
    _syncReactionNotifiersFromMessages();
    _bumpMessages();
    unawaited(_resolveCommentNames([comment]));
    if (nearBottom) {
      _scrollToBottom();
    } else {
      _noteMissedMessage();
      unawaited(_holdScrollAfterAppend(anchorId, anchorAt));
    }
  }

  bool _isNearListBottom() {
    if (!_scrollController.hasClients) return true;
    return _scrollController.position.pixels <= _historyPrefetchExtent;
  }

  Future<void> _resolveCommentNames(List<CachedMessage> list) async {
    final ids = list
        .map((m) => m.senderId)
        .where((id) => id != 0 && ContactCache.get(id) == null)
        .toSet();
    if (ids.isEmpty) return;
    final resolved = await messagesModule.ensureContactNames(ids);
    if (resolved && mounted) _bumpMessages();
  }

  void _syncReactionNotifiersFromMessages({bool updateExisting = false}) {
    for (final m in _messages) {
      final existing = _reactionNotifiers[m.id];
      if (existing != null && !updateExisting) continue;
      final info = m.payload?['reactionInfo'];
      final reactions = info is Map ? Map<String, dynamic>.from(info) : null;
      if (existing == null) {
        _reactionNotifiers[m.id] = ValueNotifier(reactions);
      } else {
        existing.value = reactions;
      }
    }
  }

  @override
  void deactivate() {
    _saveDraft();
    super.deactivate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_voiceRec.isRecording.value) {
        unawaited(_voiceRec.stop(cancel: true));
      }
      if (_note.isRecording.value) {
        unawaited(_note.stop(cancel: true));
      }
    }
    if (state == AppLifecycleState.resumed &&
        _usesDesktopReadVisibility &&
        !_commentsMode &&
        identical(ChatScreen._visibleDesktopChat, this)) {
      unawaited(PushService.clearChatNotification(widget.chatId));
      _scheduleReadMarker();
    }
    if (state != AppLifecycleState.resumed) _saveDraft();
    super.didChangeAppLifecycleState(state);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final view = View.of(context);
    final keyboardOpen = view.viewInsets.bottom / view.devicePixelRatio > 100;
    if (_keyboardWasOpen && !keyboardOpen && _messageFocusNode.hasFocus) {
      _messageFocusNode.unfocus();
    }
    _keyboardWasOpen = keyboardOpen;
  }

  @override
  void dispose() {
    ChatScreen._open.remove(this);
    if (!_commentsMode) {
      unawaited(NotificationBridge.instance.clearActiveChat(widget.chatId));
    }
    _chatController.persistSessionCache();
    if (_previewChat) {
      unawaited(chats.subscribeChat(api, widget.chatId, subscribe: false));
    }
    WidgetsBinding.instance.removeObserver(this);
    _uploadEventSub?.cancel();
    chats.chatsChanged.removeListener(_onChatsBump);
    chats.historyResyncRevision.removeListener(_onPushHistoryResync);
    _otherUnread.dispose();
    _animojiHold.dispose();
    _draftController.removeListener(_scheduleDraftSave);
    _saveDraft();
    _messageEdit.composerChanges.removeListener(_onTextChanged);
    _scrollController.removeListener(_onScrollForDate);
    _scrollController.removeListener(_maybeLoadMoreHistory);
    _scrollController.removeListener(_recordScrollPixels);
    _scrollController.removeListener(_scheduleReadMarker);
    _scrollController.removeListener(_updateScrollDownVisible);
    _readMarkTimer?.cancel();
    AppVisualStyle.current.removeListener(_onVisualStyleChanged);
    MediaPlayback.instance.leaveChat(widget.chatId);
    AppChatChrome.current.removeListener(_onVisualStyleChanged);
    AppComposerStyle.current.removeListener(_onVisualStyleChanged);
    AppComposerBackground.current.removeListener(_onVisualStyleChanged);
    _composerHeight.dispose();
    _pinnedBannerHeight.dispose();
    _floatingDateTimer?.cancel();
    _floatingDateCurved.dispose();
    _floatingDateAnimController.dispose();
    _floatingDate.dispose();
    _scrollDownCurved.dispose();
    _scrollDownAnimController.dispose();
    _newMessageCount.dispose();
    _hasText.dispose();
    _scheduledCount.dispose();
    _showAttachmentPanel.removeListener(_onAttachPanelToggle);
    _showAttachmentPanel.dispose();
    _detachUploadStatus();
    _pushSub?.cancel();
    _messageEventSub?.cancel();
    _commentsInfoSub?.cancel();
    _commentSub?.cancel();
    _connSub?.cancel();
    _voiceRec.dispose();
    _note.dispose();
    debugForceOffline.removeListener(_recomputeHeaderStatus);
    for (final n in _reactionNotifiers.values) {
      n.dispose();
    }
    _reactionNotifiers.clear();
    _reactionAnimation.dispose();
    ChatActivityStore.instance
        .listenable(widget.chatId)
        .removeListener(_recomputeHeaderStatus);
    ChatMembersStore.instance
        .listenable(widget.chatId)
        .removeListener(_recomputeHeaderStatus);
    PresenceFetch.revision.removeListener(_onPresenceChanged);
    ContactsModule.revision.removeListener(_onContactsChanged);
    if (_wallpaperListening) {
      ChatWallpaperStore.instance.revision.removeListener(
        _applyEffectiveWallpaper,
      );
    }
    if (_encryptionListening) {
      ChatEncryptionStore.instance.revision.removeListener(_applyEncryption);
    }
    _headerStatusNotifier.dispose();
    _otherReadTime.dispose();
    _chatController.dispose();
    if (isDesktopPlatform) trimChatImages(PaintingBinding.instance.imageCache);
    _prank.dispose();
    _uploadStatus.dispose();
    _attachAnim.dispose();
    _commandPanel.dispose();
    _mentionPanel.dispose();
    _selectionAnim.dispose();
    _searchAnim.dispose();
    _searchFocusNode.dispose();
    _search.dispose();
    _selectedIds.dispose();
    _textSelection.dispose();
    _textSelectionDrag.dispose();
    _messageEdit.dispose();
    _draftController.dispose();
    _messageFocusNode.dispose();
    _stickers.dispose();
    _scrollController.dispose();
    _shimmerStartTimer?.cancel();
    _shimmerController.dispose();
    _replyTo.dispose();
    _pendingForwards.dispose();
    _highlightTimer?.cancel();
    _highlightMessageId.dispose();
    _goToMessageSettleTimer?.cancel();
    _jumpCacheExtent.dispose();
    _routeSettle.dispose();
    _messageKeys.clear();
    super.dispose();
  }

  void _onTextChanged() {
    final newHasText = _messageController.text.trim().isNotEmpty;
    if (newHasText != _hasText.value) {
      _hasText.value = newHasText;
    }
    _commandPanel.update();
    _mentionPanel.update();
  }

  bool _mentionsAvailable() =>
      !_commentsMode && (chat?.type ?? widget.chatType) == 'CHAT';

  void _onMentionSelected(MentionCandidate candidate, MentionQuery query) {
    _messageController.insertMention(
      userId: candidate.id,
      name: candidate.name,
      start: query.start,
      end: query.end,
    );
    _messageFocusNode.requestFocus();
  }

  void _onCommandSelected(SlashCommand c) {
    final text = '${c.name} ';
    _messageController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _messageFocusNode.requestFocus();
  }

  void _restoreDraft() {
    if (_myId == 0 ||
        _commentsMode ||
        _draftController.text.isNotEmpty) {
      return;
    }
    final shared = widget.initialText?.trim();
    final draft = DraftStore.instance.getDraft(_myId, widget.chatId);
    final useSharedText = shared != null && shared.isNotEmpty;
    final text = useSharedText ? shared : draft?.text;
    if (text == null || text.isEmpty) return;
    _draftController.text = text;
    if (!useSharedText && draft != null) {
      _draftController.setFormatRanges(draft.links);
    }
    _draftController.selection = TextSelection.collapsed(offset: text.length);
  }

  void _scheduleDraftSave() {
    if (_draftController.text.trim().isEmpty) {
      _saveDraft();
    } else {
      _draftSave.run(_saveDraft);
    }
  }

  void _saveDraft() {
    _draftSave.cancel();
    if (_myId == 0 || _commentsMode) return;
    final content = _draftController.buildContent();
    unawaited(
      DraftStore.instance.set(
        _myId,
        widget.chatId,
        content.text,
        links: parseFormatElements(
          content.elements,
        ).where((range) => range.format == TextFormat.link).toList(),
      ),
    );
  }

  void _onAttachPanelToggle() {
    if (_showAttachmentPanel.value) {
      _attachAnim.duration = AppVisualStyle.motion(320);
      _attachAnim.forward();
    } else {
      _attachAnim.reverse();
    }
  }

  int _computeOtherReadTime() {
    final c = chat;
    if (c == null) return 0;
    int otherReadTime = 0;
    for (final entry in c.participants.entries) {
      if (entry.key != _myId && entry.value > otherReadTime) {
        otherReadTime = entry.value;
      }
    }
    return otherReadTime;
  }

  void _syncOtherReadTime() {
    final t = _computeOtherReadTime();
    if (_otherReadTime.value != t) _otherReadTime.value = t;
  }

  String? _effectiveStatus(CachedMessage msg) {
    if (msg.senderId != _myId) return null;
    if (msg.status == 'sending' ||
        msg.status == 'pending' ||
        msg.status == 'error') {
      return msg.status;
    }
    return 'sent';
  }

  void _onIncomingPush(Packet packet) {
    if (!mounted) return;
    switch (packet.opcode) {
      case Opcode.notifTyping:
        _onTyping(packet);
      case Opcode.notifMsgDelayed:
        final p = packet.payload;
        if (p is Map && p['chatId'] == widget.chatId) {
          // lastDelayedUpdateTime — авторитетный признак от сервера:
          // 0 — отложенных в чате не осталось, иначе они есть. Реагируем
          // мгновенно по пушу, не дожидаясь повторного запроса.
          final t = p['lastDelayedUpdateTime'];
          if (t is int && t == 0) {
            _scheduledCount.value = 0;
          } else {
            if (_scheduledCount.value == 0) _scheduledCount.value = 1;
            _refreshScheduledCount();
          }
        }
    }
  }

  void _markHasScheduled() {
    if (_scheduledCount.value == 0) _scheduledCount.value = 1;
  }

  Future<void> _refreshScheduledCount() async {
    if (_myId == 0) return;
    try {
      final list = await messagesModule.fetchDelayedMessages(
        _myId,
        widget.chatId,
      );
      if (mounted) _scheduledCount.value = list.length;
    } catch (_) {}
  }

  void _appendLiveMessage(CachedMessage message) {
    if (!_isLoading &&
        _isNearBottom() &&
        (_messages.isEmpty || message.time >= _messages.last.time)) {
      if (_arrivals.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _arrivals.clear());
      }
      _arrivals.add(message.id);
    }
    _messages.add(message);
  }

  void _bumpMessages() {
    if (!_commentsMode &&
        _chatController.trimToWindow(
          anchorId: _isNearBottom() ? null : _viewportAnchorId(),
          keepOldest: _chatController.hasNewerHistory,
        )) {
      _pruneReactionNotifiers();
    }
    _combinedItemsCache = null;
    _messagesRev.value++;
  }

  void _enterSelection(CachedMessage message) {
    if (message.isControl) return;
    _exitTextSelection();
    Haptics.medium();
    if (_selectedIds.value.contains(message.id)) return;
    _selectedIds.value = {..._selectedIds.value, message.id};
    _syncSelectionAnim();
  }

  void _toggleSelection(CachedMessage message) {
    if (message.isControl) return;
    final next = Set<String>.from(_selectedIds.value);
    if (!next.remove(message.id)) next.add(message.id);
    Haptics.selection();
    _selectedIds.value = next;
    if (!next.contains(message.id)) _exitTextSelection(message.id);
    _syncSelectionAnim();
  }

  void _clearSelection() {
    _exitTextSelection();
    if (_selectedIds.value.isEmpty) return;
    _selectedIds.value = const {};
    _syncSelectionAnim();
  }

  void _startTextSelection(
    CachedMessage message,
    Offset globalPosition,
    MessageTextSelectionGranularity granularity,
    RenderSelectableTextHitArea? area,
  ) {
    if (message.isControl || message.selectableText == null) return;
    if (area != null) {
      _messageFocusNode.unfocus();
      _searchFocusNode.unfocus();
    }
    _textSelection.value = MessageTextSelectionRequest(
      id: message.id,
      position: globalPosition,
      granularity: granularity,
      area: area,
    );
    _textSelectionDrag.value = (position: null, active: true);
  }

  void _updateTextSelection(String messageId, MessageTextSelectionDrag drag) {
    if (_textSelection.value?.id == messageId) _textSelectionDrag.value = drag;
  }

  bool _copySelectedMessageText() {
    return _textSelection.value?.area != null &&
        !(chat?.copyDisabled ?? false) &&
        _textSelectionController.copy();
  }

  void _exitTextSelectionRequest(MessageTextSelectionRequest request) {
    if (identical(request, _textSelection.value)) _exitTextSelection();
  }

  void _exitTextSelection([String? onlyId]) {
    final current = _textSelection.value;
    if (current == null) return;
    if (onlyId != null && current.id != onlyId) return;
    _textSelection.value = null;
  }

  void _syncSelectionAnim() {
    if (_selectedIds.value.isEmpty) {
      _selectionAnim.reverse();
    } else if (_selectionAnim.status != AnimationStatus.forward &&
        _selectionAnim.value < 1) {
      _selectionAnim.duration = AppVisualStyle.motion(260);
      _selectionAnim.forward();
    }
  }

  List<CachedMessage> _selectedMessages(Set<String> ids) =>
      _messages.where((m) => ids.contains(m.id)).toList();

  List<CachedMessage> _copyableSelection(Set<String> ids) => [
    for (final m in _messages)
      if (ids.contains(m.id) && (m.selectableText ?? '').isNotEmpty) m,
  ];

  CachedMessage? _singleEditable(Set<String> ids) {
    if (ids.length != 1) return null;
    final list = _selectedMessages(ids);
    if (list.isEmpty) return null;
    return _canEditMessage(list.first) ? list.first : null;
  }

  void _copySelected(List<CachedMessage> messages) {
    if (messages.isEmpty) return;
    final text = messages.map((m) => m.selectableText!).join('\n\n');
    Clipboard.setData(ClipboardData(text: text));
    Haptics.tap();
    showCustomNotification(context, 'Скопировано');
    _clearSelection();
  }

  void _editSelected(CachedMessage message) {
    _clearSelection();
    _startEditMessage(message);
  }

  Future<void> _deleteSelected() async {
    final msgs = _selectedMessages(_selectedIds.value);
    if (msgs.isEmpty) return;

    final serverMsgs = msgs.where((m) => !m.id.startsWith('temp_')).toList();
    final canForEveryone = serverMsgs.every((m) => m.senderId == _myId);
    final forEveryone = serverMsgs.isEmpty
        ? false
        : await _showDeleteMessageDialog(canForEveryone);
    if (forEveryone == null || !mounted) return;

    final ids = msgs
        .map((m) => _chatController.resolveOutgoingId(m.id))
        .toList();
    final ok = await _chatController.deleteMessages(
      ids,
      forEveryone: forEveryone,
    );
    if (!mounted) return;
    if (!ok) {
      Haptics.error();
      showCustomNotification(context, 'Не удалось удалить сообщения');
      return;
    }
    for (final id in ids) {
      _startDeleteAnimation(id);
    }
    _clearSelection();
  }

  void _replySelected() {
    final msgs = _selectedMessages(_selectedIds.value);
    if (msgs.isEmpty) return;
    final message = msgs.first;
    _clearSelection();
    _startReply(message);
  }

  void _forwardSelected() {
    final msgs = _selectedMessages(_selectedIds.value);
    _clearSelection();
    unawaited(_forwardMessages(msgs));
  }

  Future<void> _forwardMessages(List<CachedMessage> msgs) async {
    final forwardable = msgs
        .where((message) => int.tryParse(message.id) != null)
        .toList();
    if (forwardable.isEmpty) {
      showCustomNotification(context, 'Нечего пересылать');
      return;
    }

    final target = await openForwardScreen(
      context: context,
      messageCount: forwardable.length,
    );
    if (target == null || !mounted) return;

    final ordered = [...forwardable]..sort((a, b) => a.time.compareTo(b.time));
    final request = ForwardRequest(
      sourceChatId: widget.chatId,
      sourceChatName: widget.name,
      sourceChatIconUrl: widget.imageUrl,
      sourceChatType: widget.chatType,
      messages: ordered,
    );

    if (target.chatId == widget.chatId) {
      _setForwardRequest(request);
      return;
    }

    pushSwipeable(
      context,
      (_) => ChatScreen(
        chatId: target.chatId,
        name: target.name,
        imageUrl: target.imageUrl,
        chatType: target.chatType,
        forwardRequest: request,
      ),
    );
  }

  void _setForwardRequest(ForwardRequest request) {
    _cancelReply();
    _forwardRequest = request;
    _pendingForwards.value = request.messages;
  }

  void _cancelForward() {
    _forwardRequest = null;
    _pendingForwards.value = const [];
  }

  Future<bool> _sendForwardRequest() async {
    var request = _forwardRequest;
    if (request == null) return true;
    if (api.state != SessionState.online) {
      showCustomNotification(context, 'Нет соединения');
      return false;
    }
    Haptics.send();
    while (request != null && request.messages.isNotEmpty) {
      if (!identical(_forwardRequest, request)) return false;
      final source = request.messages.first;
      final optimistic = MessagesModule.buildForwardMessage(
        myId: _myId,
        targetChatId: widget.chatId,
        sourceChatId: request.sourceChatId,
        source: source,
        tempId: _nextTempId(),
        time: DateTime.now().millisecondsSinceEpoch,
        status: 'sending',
        sourceChatName: request.sourceChatName,
        sourceChatIconUrl: request.sourceChatIconUrl,
        sourceChatType: request.sourceChatType,
      );
      _appendLiveMessage(optimistic);
      _bumpMessages();
      _scrollToBottom();
      await _syncForwardOutgoing(optimistic);
      final sent = await _sendOneForward(optimistic, request.sourceChatId);
      if (!sent || !mounted) return false;
      if (!identical(_forwardRequest, request)) return false;
      final remaining = request.messages.skip(1).toList(growable: false);
      if (remaining.isEmpty) {
        _cancelForward();
        return true;
      }
      request = request.withMessages(remaining);
      _forwardRequest = request;
      _pendingForwards.value = request.messages;
    }
    _cancelForward();
    return true;
  }

  Future<bool> _sendOneForward(
    CachedMessage optimistic,
    int sourceChatId,
  ) async {
    final link = optimistic.payload?['link'];
    final rawWireId = link is Map ? link['messageId'] : null;
    final wireId = rawWireId is int ? rawWireId : null;
    if (wireId == null) return false;
    try {
      final response = messagesModule.forwardMessage(
        widget.chatId,
        sourceChatId,
        wireId,
        tempId: optimistic.id,
      );
      final realId = await chats.waitForOutgoing(
        optimistic,
        response,
        (message) => message.id,
      );
      if (realId.isEmpty) return true;
      final sent = optimistic.confirmedAs(realId);
      _settleOutgoing(optimistic.id, sent);
      await _syncForwardOutgoing(sent, removeId: optimistic.id);
      return true;
    } catch (_) {
      if (_chatController.resolveOutgoingId(optimistic.id) != optimistic.id) {
        return true;
      }
      _settleOutgoing(optimistic.id, optimistic.copyWith(status: 'error'));
      await AppDatabase.updateOutgoingStatus(
        optimistic.accountId,
        optimistic.chatId,
        optimistic.id,
        'error',
      );
      if (mounted) {
        Haptics.error();
        showCustomNotification(context, 'Не удалось переслать');
      }
      return false;
    }
  }

  Future<void> _syncForwardOutgoing(
    CachedMessage message, {
    String? removeId,
  }) async {
    await _persistOutgoing(message, removeId: removeId);
    try {
      await chats.applyOutgoing(
        _myId,
        widget.chatId,
        messageId: message.id,
        time: message.time,
        text: MessagesModule.forwardPreviewText(message),
        status: message.status ?? 'sending',
      );
    } catch (_) {}
  }

  Widget _buildComposerArea(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _selectionAnim,
          builder: (context, child) {
            final t = Curves.easeOut.transform(
              _selectionAnim.value.clamp(0.0, 1.0),
            );
            if (t == 0) return child!;
            if (t == 1) return const SizedBox.shrink();
            return ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1 - t,
                child: Transform.translate(
                  offset: Offset(0, 48 * t),
                  child: Opacity(opacity: 1 - t, child: child),
                ),
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _attachAnim,
                builder: (context, _) {
                  if (_attachAnim.value == 0) {
                    return const SizedBox.shrink();
                  }
                  final curve = _attachAnim.status == AnimationStatus.reverse
                      ? Curves.easeIn
                      : Curves.easeOut;
                  final t = curve.transform(_attachAnim.value);
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        heightFactor: t,
                        child: Opacity(
                          opacity: t,
                          child: AttachmentPanel(
                            onClose: () => _showAttachmentPanel.value = false,
                            onPickFile: _pickAndUploadFile,
                            onSendById: _sendFileById,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              AnimatedBuilder(
                animation: _stickers.anim,
                builder: (context, _) => ComposerInputBar(
                  bottomSafe: _stickers.anim.value == 0,
                  chatType: _commentsMode ? 'CHAT' : widget.chatType,
                  chrome: _effectiveChrome,
                  vignette: _chromeVignette,
                  style: AppAppearance.composerStyle,
                  background: AppAppearance.composerBackground,
                  backdropKey: _pillBackdrop,
                  attachAnim: _attachAnim,
                  replyTo: _replyTo,
                  forwardMessages: _pendingForwards,
                  myId: _myId,
                  hasText: _hasText,
                  uploadStatus: _uploadStatus,
                  messageEdit: _messageEdit,
                  onEditPrevious: _editPreviousMessage,
                  onCancelEdit: _cancelMessageEdit,
                  onSaveEdit: _saveMessageEdit,
                  messageFocusNode: _messageFocusNode,
                  voiceRec: _voiceRec,
                  note: _note,
                  onToggleStickerPanel: _toggleStickerPanel,
                  onSendText: _sendMessage,
                  onScheduleMessage: _scheduleMessage,
                  onOpenAttach: _openAttachmentSheet,
                  onOpenAttachScheduled: _openAttachmentSheetScheduled,
                  onSendHistory: _sendHistoryFile,
                  onCancelReply: _cancelReply,
                  onCancelForward: _cancelForward,
                  attachmentPreview: _desktopAttachments.isEmpty
                      ? null
                      : DesktopAttachmentPreview(
                          attachments: List.unmodifiable(_desktopAttachments),
                          onRemove: (attachment) {
                            setState(
                              () => _desktopAttachments.remove(attachment),
                            );
                            _messageFocusNode.requestFocus();
                          },
                        ),
                  onClipboardFiles: _stageDesktopFiles,
                  onClipboardImage: _canComposeDesktopAttachments
                      ? _stageDesktopClipboardImage
                      : null,
                  onClipboardImageError: _canComposeDesktopAttachments
                      ? _showDesktopClipboardError
                      : null,
                  onPickReplyChat: _commentsMode || !_crossChatReplySupported
                      ? null
                      : () => unawaited(_pickReplyChat()),
                  formatElapsed: formatVoiceElapsed,
                  allowLinkFormatting: !_encryptionEnabled,
                  isMuted: chat?.isMuted ?? false,
                  onToggleMute: _toggleChatMute,
                  channelSubscribed: !_previewChat,
                  channelSubscribing: _subscribing,
                  onSubscribe: _subscribeChannel,
                  showStickerButton: !_commentsMode,
                  showAttachButton: !_commentsMode,
                  forceSend: _commentsMode,
                  hintText: _desktopAttachments.isNotEmpty
                      ? AppLocalizations.of(
                          context,
                        )!.chatDesktopAttachmentCaption
                      : _commentsMode
                      ? AppLocalizations.of(context)!.commentsWrite
                      : AppLocalizations.of(context)!.composerHint,
                ),
              ),
              StickerPanelView(
                stickers: _stickers,
                onStickerTap: _sendSticker,
                onEmojiTap: _insertAnimoji,
              ),
            ],
          ),
        ),
        AnimatedBuilder(
          animation: _selectionAnim,
          builder: (context, child) {
            final t = Curves.easeOut.transform(
              _selectionAnim.value.clamp(0.0, 1.0),
            );
            if (t == 0) return const SizedBox.shrink();
            return ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: t,
                child: Opacity(opacity: t, child: child),
              ),
            );
          },
          child: ValueListenableBuilder<Set<String>>(
            valueListenable: _selectedIds,
            builder: (context, selected, _) => SelectionBottomBar(
              cs: cs,
              selected: selected,
              onReply: _replySelected,
              onForward: _forwardSelected,
              allowForward: !(chat?.forwardDisabled ?? false),
            ),
          ),
        ),
      ],
    );
    Widget wrapChrome(Widget child) {
      if (_composerFrosted) {
        if (ComposerChrome.isGlossy(AppAppearance.composerStyle)) {
          return child;
        }
        return _FrostedPanel(
          sigma: AppFrost.sigma,
          tint: AppFrost.glassTint(cs),
          border: Border(top: AppFrost.hairline(cs)),
          backdropKey: _barBackdrop,
          child: child,
        );
      }
      if (_effectiveChrome != ChatChromeStyle.blur) return child;
      return _FrostedPanel(
        tint: AppFrost.blurPanelTint(cs),
        border: Border(top: AppFrost.hairline(cs)),
        backdropKey: _barBackdrop,
        child: child,
      );
    }

    final base = wrapChrome(content);
    return AnimatedBuilder(
      animation: _searchAnim,
      builder: (context, _) {
        final s = Curves.easeOut.transform(_searchAnim.value.clamp(0.0, 1.0));
        if (s == 0) return base;
        if (s >= 1) return const SizedBox.shrink();
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - s,
            child: Opacity(
              opacity: 1 - s,
              child: IgnorePointer(child: base),
            ),
          ),
        );
      },
    );
  }

  bool _canEditMessage(CachedMessage message) =>
      !_encryptionEnabled &&
      (_commentsMode || widget.chatType != 'CHANNEL' || !_previewChat) &&
      _chatController.canEditMessage(message);

  bool get _canEditPrevious =>
      _messageEdit.canEditPrevious &&
      !_encryptionEnabled &&
      _mentionPanel.anim.isDismissed &&
      _commandPanel.anim.isDismissed &&
      !_stickers.showPanel.value &&
      _stickers.anim.isDismissed &&
      !_showAttachmentPanel.value &&
      _attachAnim.isDismissed &&
      _desktopAttachments.isEmpty &&
      !_preparingDesktopAttachments;

  bool _editPreviousMessage() {
    if (!_canEditPrevious) return false;
    final current = _messageEdit.message;
    final target = _chatController.editableMessageBefore(current);
    if (target != null) return _startEditMessage(target);
    if (_commentsMode || _myId == 0) return false;
    if (_editLookup == null) unawaited(_findCachedEditTarget(current));
    return true;
  }

  Future<void> _findCachedEditTarget(CachedMessage? current) async {
    final lookup = Object();
    _editLookup = lookup;
    final value = _messageController.value;
    bool stillRequested() =>
        mounted &&
        identical(_editLookup, lookup) &&
        _isRouteCurrent &&
        _messageFocusNode.hasFocus &&
        _messageController.value == value &&
        _messageEdit.message == current &&
        _canEditPrevious;
    try {
      final cached = await _chatController.findCachedEditTarget(
        current,
        stillRequested: stillRequested,
      );
      if (!stillRequested()) return;
      final target = _chatController.editableMessageBefore(current) ?? cached;
      if (target != null) _startEditMessage(target);
    } catch (error) {
      logger.w('Could not find an earlier editable message: $error');
    } finally {
      if (identical(_editLookup, lookup)) _editLookup = null;
    }
  }

  bool _startEditMessage(CachedMessage message) {
    if (!_canEditMessage(message) ||
        _voiceRec.isRecording.value ||
        _note.isRecording.value ||
        !_messageEdit.start(message)) {
      return false;
    }
    _showAttachmentPanel.value = false;
    _stickers.hide();
    _closeDesktopInsertPanel();
    _messageFocusNode.requestFocus();
    return true;
  }

  bool _cancelMessageEdit() {
    final hadLookup = _editLookup != null;
    _editLookup = null;
    if (!_messageEdit.cancel()) return hadLookup;
    _messageFocusNode.requestFocus();
    return true;
  }

  Future<void> _saveMessageEdit() async {
    final message = _messageEdit.message;
    if (message == null || _messageEdit.isSaving) return;
    final l10n = AppLocalizations.of(context)!;
    final content = _messageController.buildContent();
    final rawText = content.text;
    final newText = rawText.trim();
    if (newText.isEmpty) {
      showCustomNotification(context, l10n.composerEditEmpty);
      return;
    }
    if (!_messageEdit.hasChanges) {
      _cancelMessageEdit();
      return;
    }
    if (!_messageEdit.beginSave()) return;
    _editLookup = null;
    final elements = trimFormatElements(content.elements, rawText, newText);
    CachedMessage? current;
    var ok = false;
    try {
      current = _messages.where((m) => m.id == message.id).firstOrNull;
      if (current == null && !_commentsMode) {
        final row = await AppDatabase.loadMessage(
          _myId,
          widget.chatId,
          message.id,
        );
        if (row != null) current = CachedMessage.fromDbRow(row);
      }
      if (!mounted) return;
      if (current == null || !_canEditMessage(current)) {
        _messageEdit.finishSave(success: false);
        showCustomNotification(context, l10n.composerEditUnavailable);
        return;
      }
      ok = await messagesModule.editMessage(
        widget.chatId,
        message.id,
        text: newText,
        elements: elements,
      );
    } catch (error) {
      logger.w('Failed to edit message: $error');
    }
    if (!mounted) return;
    _messageEdit.finishSave(success: ok);
    if (!ok) {
      Haptics.error();
      showCustomNotification(context, l10n.composerEditFailed);
      return;
    }

    final idx = _messages.indexWhere((m) => m.id == message.id);
    final old = idx == -1 ? current : _messages[idx];
    if (old != null && !old.deleted) {
      final newHistory = KometSettings.viewRedacted.value && old.text != newText
          ? CachedMessage.appendEditHistory(
              old.editHistory,
              old.text,
              DateTime.now().millisecondsSinceEpoch,
            )
          : old.editHistory;
      final edited = CachedMessage(
        id: old.id,
        accountId: old.accountId,
        chatId: old.chatId,
        senderId: old.senderId,
        text: newText,
        time: old.time,
        status: 'EDITED',
        payload: {...?old.payload, 'elements': elements},
        attachments: old.attachments,
        isControl: old.isControl,
        deleted: old.deleted,
        editHistory: newHistory,
      );
      if (idx != -1) {
        _messages[idx] = edited;
        _bumpMessages();
      }
      unawaited(_persistOutgoing(edited));
    }
    Haptics.send();
  }

  Future<void> _confirmDeleteMessage(String messageId, bool isMe) async {
    final id = _chatController.resolveOutgoingId(messageId);
    final forEveryone = id.startsWith('temp_')
        ? false
        : await _showDeleteMessageDialog(isMe);
    if (forEveryone == null || !mounted) return;
    final ok = await _chatController.deleteMessages([
      id,
    ], forEveryone: forEveryone);
    if (!mounted) return;
    if (!ok) {
      Haptics.error();
      showCustomNotification(context, 'Не удалось удалить сообщение');
      return;
    }
    _startDeleteAnimation(id);
  }

  void _startDeleteAnimation(String messageId) {
    if (!_deletingIds.add(messageId)) return;
    Haptics.tap();
    _bumpMessages();
  }

  Future<void> _finalizeDelete(String messageId) async {
    if (!mounted) return;
    _deletingIds.remove(messageId);
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      _messages.removeAt(idx);
      _reactionNotifiers.remove(messageId)?.dispose();
    }
    _bumpMessages();
    try {
      await AppDatabase.deleteMessage(_myId, widget.chatId, messageId);
      await chats.reconcileLastMessage(_myId, widget.chatId);
    } catch (_) {}
  }

  Future<bool?> _showDeleteMessageDialog(bool canForEveryone) {
    final cs = Theme.of(context).colorScheme;
    var alsoForEveryone = canForEveryone;
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocalState) {
            return AlertDialog(
              backgroundColor: cs.surfaceContainerHigh,
              shape: AppShape.dialogBorder,
              title: const Text('Удалить сообщение'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Вы точно хотите удалить это сообщение?',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
                  ),
                  if (canForEveryone) ...[
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () => setLocalState(
                        () => alsoForEveryone = !alsoForEveryone,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        children: [
                          Checkbox(
                            value: alsoForEveryone,
                            onChanged: (v) => setLocalState(
                              () => alsoForEveryone = v ?? false,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Также удалить для ${widget.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Отмена'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, canForEveryone && alsoForEveryone),
                  child: Text('Удалить', style: TextStyle(color: cs.error)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _settleOutgoing(String tempId, CachedMessage message) {
    if (!mounted || !_chatController.settleOutgoing(tempId, message)) return;
    if (message.id != tempId) {
      MessageDecryptionCache.instance.adopt(tempId, message.id);
      if (_arrivals.remove(tempId)) _arrivals.add(message.id);
      if (_selectedIds.value.contains(tempId)) {
        _selectedIds.value = {..._selectedIds.value}
          ..remove(tempId)
          ..add(message.id);
      }
    }
    _bumpMessages();
  }

  void _onMessageEvent(MessageEvent event) {
    if (!mounted) return;
    if (_commentsMode) return;
    switch (event) {
      case MessageAddedEvent(:final message):
        if (message.senderId == _myId && !message.isControl) return;
        if (_messages.any((m) => m.id == message.id)) return;
        if (_chatController.hasNewerHistory) {
          _clearTyping(message.senderId);
          _noteMissedMessage();
          _prank.checkTrigger(message);
          return;
        }
        final nearBottom = _isNearBottom();
        final anchorId = nearBottom ? null : _viewportAnchorId();
        final anchorAt = anchorId == null
            ? null
            : _messageContentOffset(anchorId);
        if (!nearBottom) _retainOffsetForNextLayout();
        _appendLiveMessage(message);
        _bumpMessages();
        _clearTyping(message.senderId);
        Haptics.tap();
        if (nearBottom) {
          _scrollToBottom();
          _scheduleReadMarker();
        } else {
          _noteMissedMessage();
          unawaited(_holdScrollAfterAppend(anchorId, anchorAt));
          _reapplyPinIfNeeded();
        }
        _prank.checkTrigger(message);
      case MessageEditedEvent(:final message):
        final idx = _messages.indexWhere((m) => m.id == message.id);
        if (idx == -1) return;
        _messages[idx] = message;
        _bumpMessages();
      case MessageSentEvent(:final tempId, :final message):
        _settleOutgoing(tempId, message);
      case MessageRemovedEvent(:final messageId):
        final idx = _messages.indexWhere((m) => m.id == messageId);
        if (idx == -1) return;
        _messages.removeAt(idx);
        _bumpMessages();
        _reactionNotifiers.remove(messageId)?.dispose();
      case MessageMarkedDeletedEvent(:final messageId):
        final idx = _messages.indexWhere((m) => m.id == messageId);
        if (idx == -1) return;
        if (_messages[idx].deleted) return;
        _messages[idx] = _messages[idx].copyWith(deleted: true);
        _bumpMessages();
      case MessageReactionsChangedEvent(:final messageId, :final reactionInfo):
        _reactionNotifiers[messageId]?.value = reactionInfo;
      case MessageReadEvent(:final accountId, :final mark, :final unreadCount):
        if (accountId != _myId || mark < _readMarkTime) return;
        _readMarkTime = mark;
        final anchor = unreadCount == 0 ? null : mark;
        if (anchor == null) _awaitingPosition = false;
        if (_unreadAnchorTime == anchor) return;
        _unreadAnchorTime = anchor;
        _bumpMessages();
    }
  }

  Future<void> _loadOtherPresence() async {
    if (_myId == 0) return;
    final otherId = widget.chatId ^ _myId;
    if (otherId <= 0) return;
    if (PresenceFetch.live(otherId) != null) return;
    try {
      final entry = await PresenceFetch.get(otherId);
      if (!mounted || entry == null) return;
      PresenceFetch.apply(otherId, entry);
    } catch (_) {}
  }

  void _onPresenceChanged() {
    if (!mounted) return;
    final otherId = _resolveOtherId();
    if (otherId == null) return;
    final p = PresenceFetch.live(otherId);
    if (p == null) return;
    _otherStatus = (p['status'] as int?) ?? 0;
    _otherSeenTime = p['seen'] as int?;
    _recomputeHeaderStatus();
  }

  void _onVisualStyleChanged() {
    if (mounted) {
      setState(() {});
      _bumpMessages();
    }
  }

  void _onContactsChanged() {
    if (mounted) setState(() {});
  }

  String _headerAvatarUrl() {
    if (!_commentsMode && widget.chatType == 'DIALOG') {
      final otherId = _resolveOtherId();
      if (otherId != null) {
        final cached = ContactCache.getAvatar(otherId);
        if (cached != null && cached.isNotEmpty) return cached;
      }
    }
    return widget.imageUrl;
  }

  String _headerName() {
    if (_commentsMode) return AppLocalizations.of(context)!.commentsTitle;
    if (widget.chatType == 'DIALOG') {
      final otherId = _resolveOtherId();
      if (otherId != null) {
        final cached = ContactCache.get(otherId);
        if (cached != null && cached.isNotEmpty) return cached;
      }
    }
    return widget.name;
  }

  PreferredSizeWidget _buildAppBar(ColorScheme cs) {
    final glossy = AppVisualStyle.current.value.glossyChrome;
    final searchT = Curves.easeOut.transform(_searchAnim.value.clamp(0.0, 1.0));
    final height = glossy
        ? ui.lerpDouble(_glossyHeaderHeight, _glossySearchHeight, searchT)!
        : kToolbarHeight;
    final chrome = _effectiveChrome;
    final barExtent = MediaQuery.paddingOf(context).top + height;
    final fadeStop = ((barExtent - _edgeFadeHeight) / barExtent).clamp(
      0.0,
      1.0,
    );
    return AppBar(
      backgroundColor: AppVisualStyle.isTelegram
          ? cs.surface
          : chrome == ChatChromeStyle.color
          ? (glossy ? Colors.transparent : cs.surfaceContainerHigh)
          : Colors.transparent,
      flexibleSpace: chrome == ChatChromeStyle.blur
          ? _FrostedPanel(
              tint: AppFrost.blurPanelTint(cs),
              border: Border(bottom: AppFrost.hairline(cs)),
              backdropKey: _barBackdrop,
              child: const SizedBox.expand(),
            )
          : (_chromeVignette && !glossy)
          ? IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      cs.surface,
                      cs.surface,
                      cs.surface.withValues(alpha: 0.0),
                    ],
                    stops: [0.0, fadeStop, 1.0],
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            )
          : (chrome == ChatChromeStyle.transparent && !glossy)
          ? _FrostedPanel(
              sigma: AppFrost.sigma,
              tint: AppFrost.glassTint(cs),
              border: Border(bottom: AppFrost.hairline(cs)),
              backdropKey: _barBackdrop,
              child: const SizedBox.expand(),
            )
          : null,
      foregroundColor: cs.onSurface,
      surfaceTintColor: Colors.transparent,
      iconTheme: IconThemeData(color: cs.onSurface),
      elevation: 0,
      toolbarHeight: height,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      centerTitle: false,
      title: SizedBox(
        height: height,
        child: AnimatedBuilder(
          animation: Listenable.merge([_selectionAnim, _searchAnim]),
          builder: (context, _) {
            final t = Curves.easeOut.transform(
              _selectionAnim.value.clamp(0.0, 1.0),
            );
            final s = Curves.easeOut.transform(
              _searchAnim.value.clamp(0.0, 1.0),
            );
            return ValueListenableBuilder<Set<String>>(
              valueListenable: _selectedIds,
              builder: (context, selected, _) => Stack(
                fit: StackFit.expand,
                children: [
                  if (t < 1 && s < 1)
                    IgnorePointer(
                      ignoring: t > 0.5 || s > 0.5,
                      child: Opacity(
                        opacity: (1 - t) * (1 - s),
                        child: Transform.translate(
                          offset: Offset(0, -height * 0.4 * t),
                          child: ChatHeaderRow(
                            glossy: glossy,
                            frosted:
                                glossy && chrome == ChatChromeStyle.transparent,
                            backdropVisible: t == 0 && s == 0,
                            liquid: _liquidChrome,
                            backdropKey: _pillBackdrop,
                            cs: cs,
                            embedded: widget.embedded,
                            chatId: widget.chatId,
                            heroTag: _profileHeroTag,
                            name: _headerName(),
                            imageUrl: _headerAvatarUrl(),
                            chatType: widget.chatType,
                            isOfficial: chat?.isOfficial ?? false,
                            encrypted: _encryptionEnabled,
                            myId: _myId,
                            headerStatus: _headerStatusNotifier,
                            scheduledCount: _scheduledCount,
                            otherUnread: _otherUnread,
                            showCall:
                                !_commentsMode &&
                                widget.chatType == 'DIALOG' &&
                                widget.chatId != 0 &&
                                !_peerIsBot,
                            onClose: widget.onClose,
                            onOpenInfo: _commentsMode ? () {} : _openChatInfo,
                            onOpenProfile:
                                !_commentsMode &&
                                    widget.chatType == 'DIALOG' &&
                                    widget.chatId != 0
                                ? _openHeaderProfile
                                : null,
                            onOpenScheduled: _openScheduledMessages,
                            onCall: _startCall,
                            onMenu: _commentsMode ? (_) {} : _openChatMenu,
                          ),
                        ),
                      ),
                    ),
                  if (t > 0)
                    IgnorePointer(
                      ignoring: t < 0.5,
                      child: Opacity(
                        opacity: t,
                        child: Transform.translate(
                          offset: Offset(0, height * 0.4 * (1 - t)),
                          child: SelectionTopBar(
                            cs: cs,
                            selected: selected,
                            glossy: glossy,
                            copyMsgs: _copyableSelection(selected),
                            editMsg: _singleEditable(selected),
                            onClear: _clearSelection,
                            onCopy: _copySelected,
                            onEdit: _editSelected,
                            onDelete: _deleteSelected,
                          ),
                        ),
                      ),
                    ),
                  if (s > 0)
                    IgnorePointer(
                      ignoring: s < 0.5,
                      child: Opacity(
                        opacity: s,
                        child: SearchTopBar(
                          cs: cs,
                          glossy: glossy,
                          search: _search,
                          focusNode: _searchFocusNode,
                          onClose: _closeSearch,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  bool get _hasMiniApp {
    if (widget.chatType != 'DIALOG' || _commentsMode) return false;
    final peerId = _resolveOtherId();
    if (peerId == null) return false;
    if (hasMiniAppOption(ContactCache.getOptions(peerId))) return true;
    return hasMiniAppOption(chat?.options);
  }

  Future<void> _openMiniApp() async {
    final peerId = _resolveOtherId();
    if (peerId == null) return;
    await openMiniApp(
      context,
      botId: peerId,
      chatId: widget.chatId,
      title: _headerName(),
    );
  }

  void _openChatMenu(BuildContext btnContext) {
    final box = btnContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = globalBoxRect(box);
    showChatMenu(
      context: context,
      anchorRect: anchorRect,
      items: [
        if (_hasMiniApp)
          ChatMenuItem(
            icon: Symbols.apps,
            label: AppLocalizations.of(context)!.miniAppOpen,
            dividerAfter: true,
            onTap: () => unawaited(_openMiniApp()),
          ),
        ChatMenuItem(
          icon: (chat?.isMuted ?? false)
              ? Symbols.volume_off
              : Symbols.volume_up,
          label: (chat?.isMuted ?? false)
              ? 'Включить уведомления'
              : 'Отключить уведомления',
          dividerAfter: true,
          onTap: _toggleChatMute,
        ),
        ChatMenuItem(icon: Symbols.search, label: 'Поиск', onTap: _openSearch),
        ChatMenuItem(
          icon: Symbols.wallpaper,
          label: 'Изменить обои',
          onTap: _openWallpaperSheet,
        ),
        ChatMenuItem(
          icon: Symbols.mop,
          label: 'Очистить историю',
          onTap: _clearHistory,
        ),
        ChatMenuItem(
          icon: _encryptionEnabled ? Symbols.lock : Symbols.lock_open,
          label: 'Шифрование сообщений',
          onTap: _openEncryptionSettings,
        ),
        ChatMenuItem(
          icon: Symbols.delete,
          label: 'Удалить чат',
          onTap: _deleteChat,
        ),
      ],
    );
  }

  Future<void> _subscribeChannel() async {
    if (_subscribing) return;
    setState(() => _subscribing = true);
    try {
      var link = _channelLink;
      if (link == null || link.isEmpty) {
        final info = await chats.getChatInfo(api, widget.chatId);
        link = info?['link'] as String?;
      }
      if (link == null || link.isEmpty) {
        throw const PacketError('Не удалось получить ссылку канала');
      }
      final result = await chats.joinChannel(api, link, _myId);
      if (!mounted) return;
      setState(() {
        _previewChat = false;
        _subscribing = false;
        chat = result.chat;
      });
      ChatMembersStore.instance.setCount(
        widget.chatId,
        result.subscribersCount,
      );
      _recomputeHeaderStatus();
      showCustomNotification(context, 'Вы подписались на канал');
    } catch (e) {
      if (!mounted) return;
      setState(() => _subscribing = false);
      showCustomNotification(
        context,
        e is PacketError ? e.message : 'Не удалось подписаться',
      );
    }
  }

  Future<void> _toggleChatMute() async {
    final current = chat;
    if (current == null) return;
    final muted = current.isMuted;
    final target = muted ? ChatsModule.muteOff : ChatsModule.muteForever;
    final error = await chats.setChatMute(
      api,
      chatId: widget.chatId,
      dontDisturbUntil: target,
    );
    if (!mounted) return;
    if (error != null) {
      showCustomNotification(context, error);
      return;
    }
    setState(() => chat = current.copyWith(dontDisturbUntil: target));
    showCustomNotification(
      context,
      muted ? 'Уведомления включены' : 'Уведомления отключены',
    );
  }

  bool _encryptionListening = false;

  Future<void> _loadEncryption() async {
    await ChatEncryptionStore.instance.load();
    if (!mounted) return;
    if (!_encryptionListening) {
      _encryptionListening = true;
      ChatEncryptionStore.instance.revision.addListener(_applyEncryption);
    }
    _applyEncryption();
  }

  void _applyEncryption() {
    if (!mounted) return;
    final enabled = ChatEncryptionStore.instance.isEnabled(
      _myId,
      widget.chatId,
    );
    if (enabled != _encryptionEnabled) {
      setState(() => _encryptionEnabled = enabled);
    }
    if (enabled && _myId != 0) {
      unawaited(ChatCryptoService.instance.warmKey(_myId, widget.chatId));
    }
  }

  Future<void> _openEncryptionSettings() async {
    if (_myId == 0) return;
    await pushSwipeable(
      context,
      (context) =>
          ChatEncryptionScreen(accountId: _myId, chatId: widget.chatId),
    );
    if (!mounted) return;
    _applyEncryption();
  }

  bool _wallpaperListening = false;

  Future<void> _loadWallpaper() async {
    await ChatWallpaperStore.instance.load();
    if (!mounted) return;
    if (!_wallpaperListening) {
      _wallpaperListening = true;
      ChatWallpaperStore.instance.revision.addListener(
        _applyEffectiveWallpaper,
      );
    }
    _applyEffectiveWallpaper();
  }

  ChatWallpaper? _effectiveWallpaper(int accountId) {
    final store = ChatWallpaperStore.instance;
    return store.get(accountId, widget.chatId) ??
        store.get(accountId, kGlobalWallpaperChatId);
  }

  void _applyEffectiveWallpaper() {
    if (!mounted) return;
    final wp = _effectiveWallpaper(_myId);
    if (!identical(wp, _wallpaper)) setState(() => _wallpaper = wp);
  }

  Future<void> _openWallpaperSheet() async {
    if (_myId == 0) return;
    final pick = await showChatWallpaperSheet(context, current: _wallpaper);
    if (pick == null || !mounted) return;
    final store = ChatWallpaperStore.instance;
    switch (pick.type) {
      case WallpaperPickType.none:
        await store.clear(_myId, widget.chatId);
        _applyEffectiveWallpaper();
        break;
      case WallpaperPickType.theme:
        final theme = pick.wallpaper;
        if (theme == null) break;
        await store.setTheme(
          _myId,
          widget.chatId,
          theme.themeId!,
          intensity: theme.intensity,
          patternBlur: theme.patternBlur,
        );
        _applyEffectiveWallpaper();
        break;
      case WallpaperPickType.gallery:
        await _pickWallpaperFromGallery();
        break;
    }
  }

  Future<void> _pickWallpaperFromGallery() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.first.bytes;
    if (bytes == null) {
      if (mounted) showCustomNotification(context, 'Не удалось прочитать файл');
      return;
    }
    if (!mounted) return;
    final settings = await Navigator.of(context).push<WallpaperImageSettings>(
      MaterialPageRoute(
        builder: (_) => DesktopEscapeScope.route(
          child: ChatWallpaperPreviewScreen(imageBytes: bytes),
        ),
      ),
    );
    if (settings == null || !mounted) return;
    final wp = await ChatWallpaperStore.instance.setImage(
      _myId,
      widget.chatId,
      bytes,
      settings: settings,
    );
    if (!mounted) return;
    if (wp == null) {
      showCustomNotification(context, 'Не удалось сохранить обои');
      return;
    }
    _applyEffectiveWallpaper();
  }

  Future<void> _clearHistory() async {
    final current = chat;
    final canClearForAll =
        (widget.chatType == 'CHAT' || widget.chatType == 'CHANNEL') &&
        (current?.iAmAdmin(_myId) ?? false);
    final choice = await showBlurredConfirm(
      context,
      title: 'Очистить историю',
      message:
          'Все сообщения в этом чате будут удалены без возможности '
          'восстановления.',
      confirmLabel: 'Очистить',
      cancelLabel: 'Отмена',
      destructive: true,
      checkboxLabel: canClearForAll ? 'Для всех' : null,
    );
    if (!mounted || !choice.confirmed) return;
    final err = await chats.clearHistory(
      api,
      chatId: widget.chatId,
      lastEventTime: current?.lastEventTime ?? 0,
      forAll: canClearForAll && choice.checked,
    );
    if (!mounted) return;
    if (err != null) {
      showCustomNotification(context, err);
      return;
    }
    setState(() {
      _messages = [];
      _hasMoreHistory = false;
      _combinedItemsCache = null;
    });
    _messagesRev.value++;
  }

  Future<void> _deleteChat() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Удалить чат',
      message: 'Чат будет удалён вместе со всей перепиской.',
      confirmLabel: 'Удалить',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    final err = await chats.deleteChat(
      api,
      chatId: widget.chatId,
      lastEventTime: chat?.lastEventTime ?? 0,
      forAll: false,
    );
    if (!mounted) return;
    if (err != null) {
      showCustomNotification(context, err);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _startCall() async {
    if (widget.chatType != 'DIALOG' || _peerIsBot) {
      showCustomNotification(context, 'Звонки доступны только в диалогах');
      return;
    }
    // Звонок уже идёт (возможно, свёрнут) — просто открываем его экран снова.
    final navigator = Navigator.of(context);
    final active = CallController.instance.activeSession;
    if (active != null) {
      await navigator.push(
        MaterialPageRoute(
          builder: (_) => CallScreen(
            name: widget.name,
            avatarUrl: widget.imageUrl.isNotEmpty ? widget.imageUrl : null,
            session: active,
          ),
        ),
      );
      _onCallScreenClosed();
      return;
    }
    final peerId = widget.chatId ^ _myId;
    if (peerId <= 0) return;
    try {
      final session = await CallController.instance.startOutgoing(peerId);
      if (!mounted) return;
      await navigator.push(
        MaterialPageRoute(
          builder: (_) => CallScreen(
            name: widget.name,
            avatarUrl: widget.imageUrl.isNotEmpty ? widget.imageUrl : null,
            session: session,
          ),
        ),
      );
      _onCallScreenClosed();
    } catch (_) {
      if (!mounted) return;
      showCustomNotification(context, 'Не удалось начать звонок');
    }
  }

  void _onCallScreenClosed() {
    if (!mounted) return;
    if (CallController.instance.activeSession != null) return;
    unawaited(_refreshAfterCall());
  }

  void _onPushHistoryResync() {
    if (!mounted || _myId == 0 || _commentsMode || !accountModule.isLoggedIn) {
      return;
    }
    unawaited(_refreshHistoryAfterPushResync());
  }

  Future<void> _refreshHistoryAfterPushResync() async {
    final generation = chats.historyResyncRevision.value;
    final epoch = api.sessionEpoch;
    final controller = _chatController;
    bool isCurrent() =>
        mounted &&
        epoch == api.sessionEpoch &&
        generation == chats.historyResyncRevision.value;

    try {
      final detached = controller.hasNewerHistory;
      final visible = _viewportAnchorId();
      final visibleTime = _messages
          .where((message) => message.id == visible)
          .firstOrNull
          ?.time;
      final server = await messagesModule.fetchHistory(
        _myId,
        widget.chatId,
        count: 100,
      );
      if (!isCurrent()) return;
      final middle = detached && visibleTime != null
          ? await messagesModule.fetchHistory(
              _myId,
              widget.chatId,
              fromTime: visibleTime,
              backward: 50,
              forward: 50,
            )
          : server;
      if (!isCurrent()) return;

      final removed = (await chats.reconcileDeletedFromFetch(
        _myId,
        widget.chatId,
        middle,
        loadedWindow: List.of(_messages),
      )).toSet();
      if (!isCurrent()) return;

      final anchor = _viewportAnchorId();
      final after = anchor == null ? null : _messageContentOffset(anchor);
      final visibleOldest = controller.oldestPersisted?.time ?? 0;
      final visibleNewest = controller.newestPersisted?.time ?? 0;
      final keepDeleted = KometSettings.viewDeleted.value;
      if (removed.isNotEmpty) {
        _messages = [
          for (final message in _messages)
            if (!removed.contains(message.id))
              message
            else if (keepDeleted)
              message.copyWith(deleted: true),
        ];
      }

      if (controller.hasNewerHistory) {
        controller.mergeMessages(
          middle
              .where(
                (message) =>
                    visibleOldest <= message.time &&
                    message.time <= visibleNewest,
              )
              .toList(),
          anchorId: anchor,
          refreshPayload: true,
        );
      } else {
        controller.mergeLatest(server, anchorId: anchor, refreshPayload: true);
      }
      _syncReactionNotifiersFromMessages(updateExisting: true);
      _pruneReactionNotifiers();
      controller.persistSessionCache();
      _bumpMessages();
      unawaited(_holdScrollAfterAppend(anchor, after));
      _loadForwardedSenderNames();
      _loadGroupSenderNames();
    } catch (error) {
      logger.w('Could not refresh chat history after push resync: $error');
    }
  }

  Future<void> _refreshAfterCall() async {
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted || _myId == 0) return;
    try {
      final serverMessages = await messagesModule.fetchHistory(
        _myId,
        widget.chatId,
      );
      if (KometSettings.viewDeleted.value) {
        await chats.reconcileDeletedFromFetch(
          _myId,
          widget.chatId,
          serverMessages,
        );
      }
      final rows = await AppDatabase.loadMessages(
        _myId,
        widget.chatId,
        limit: 100,
        onlyVisible: !KometSettings.viewDeleted.value,
      );
      final decoded = await CachedMessage.fromDbRowsAsync(rows);
      if (mounted) _applyMergedMessages(decoded);
    } catch (e) {
      logger.w('Обновление после звонка не удалось: $e');
    }
  }

  void _seedPresenceFromChat() {
    if (_otherStatus != 0 || _otherSeenTime != null) return;
    final otherId = _resolveOtherId();
    if (otherId == null) return;
    final p = PresenceFetch.live(otherId);
    if (p == null) return;
    _otherStatus = (p['status'] as int?) ?? 0;
    _otherSeenTime = p['seen'] as int?;
  }

  void _recomputeHeaderStatus() {
    if (_commentsMode) {
      _headerStatusNotifier.value = '';
      return;
    }
    _headerStatusNotifier.value = _headerStatus();
  }

  int get _memberCount =>
      ChatMembersStore.instance.count(widget.chatId) ??
      chat?.participants.length ??
      0;

  bool get _isGroupChat =>
      widget.chatType == 'CHAT' || widget.chatType == 'CHANNEL';

  String _headerStatus() {
    final conn = connectionStatusLabel(api.state);
    if (conn != null) return conn;
    final activity = ChatActivityStore.instance.snapshot(widget.chatId);
    if (activity != null) {
      return chatActivityLabel(activity, withNames: _isGroupChat);
    }
    if (widget.chatType == 'CHAT') {
      final count = _memberCount;
      return '$count участников';
    }
    if (widget.chatType == 'CHANNEL') {
      final count = _memberCount;
      return '$count подписчиков';
    }
    if (_otherStatus == 1) return 'В сети';
    if (_otherStatus == 2 || _otherStatus == 3) return 'Был(-а) недавно';
    final s = _otherSeenTime;
    if (s != null && s > 0) return formatLastSeen(s);
    return '';
  }

  void _onTyping(Packet packet) {
    final payload = packet.payload;
    if (payload is! Map) return;
    if (payload['chatId'] != widget.chatId) return;
    final userId = payload['userId'];
    if (userId is! int || userId == _myId) return;
    ChatActivityStore.instance.mark(
      widget.chatId,
      userId,
      chatActivityFromType(payload['type']),
    );
    unawaited(_ensureTypingName(userId));
  }

  Future<void> _ensureTypingName(int userId) async {
    if (!_isGroupChat) return;
    if (ContactCache.get(userId) != null) return;
    final resolved = await messagesModule.ensureContactNames({userId});
    if (resolved && mounted) _recomputeHeaderStatus();
  }

  void _clearTyping(int userId) {
    ChatActivityStore.instance.clearUser(widget.chatId, userId);
  }

  Future<String?> _encryptOutgoing(String text) async {
    if (!_encryptionEnabled || _myId == 0) return text;
    final result = await ChatCryptoService.instance.encrypt(
      _myId,
      widget.chatId,
      text,
    );
    if (result.isOk) {
      if (result.text!.length > kMaxEncryptedMessageLength) {
        if (mounted) {
          showCustomNotification(
            context,
            'Слишком длинное сообщение. Разделите на несколько',
          );
        }
        return null;
      }
      return result.text;
    }
    if (mounted) {
      showCustomNotification(
        context,
        result.failure == CryptoFailure.noKey
            ? 'Не задан ключ шифрования'
            : 'Не удалось зашифровать сообщение',
      );
    }
    return null;
  }

  Future<void> _sendMessage() async {
    if (_forwardRequest == null) {
      await _sendComposerContent();
      return;
    }
    if (_forwardSending || _myId == 0) return;
    _forwardSending = true;
    try {
      final forwarded = await _sendForwardRequest();
      if (!forwarded || !mounted) return;
      await _sendComposerContent();
    } finally {
      _forwardSending = false;
    }
  }

  Future<void> _sendComposerContent() => _desktopAttachments.isEmpty
      ? _sendTextMessage()
      : _sendDesktopAttachments();

  Future<void> _sendTextMessage() async {
    final content = _draftController.buildContent();
    final rawText = content.text;
    final text = rawText.trim();
    if (text.isEmpty || _myId == 0) return;

    if (AppCommands.current.value && text.startsWith('/')) {
      final command = findSlashCommand(text);
      if (command == null) {
        _draftController.clear();
        _hasText.value = false;
        showCustomNotification(context, 'ТАКОЙ КОМАНДЫ НЕТУ🚨🚨🚨');
        return;
      }
      if (command.run != null) {
        final args = commandArgs(text);
        _draftController.clear();
        _hasText.value = false;
        unawaited(command.run!(_commandContext(args)));
        return;
      }
    }

    if (chat?.confirmBeforeSend ?? false) {
      final l10n = AppLocalizations.of(context)!;
      final confirmed = await showConfirmDialog(
        context,
        message: l10n.chatSendConfirmMessage,
        confirmLabel: l10n.chatSendConfirmAction,
      );
      if (!confirmed || !mounted) return;
    }

    final wireText = await _encryptOutgoing(text);
    if (wireText == null || !mounted) return;
    final encrypted = wireText != text;

    final tempId = _nextTempId();
    final now = DateTime.now().millisecondsSinceEpoch;
    final online = api.state == SessionState.online;

    final reply = _replyTo.value;
    final int? replyId = reply == null ? null : int.tryParse(reply.id);
    final int? replySourceChatId = replyId == null ? null : _replySourceChatId;
    Map<String, dynamic>? replyPayload;
    if (reply != null && replyId != null) {
      replyPayload = {
        'link': {
          'type': 'REPLY',
          'chatId': replySourceChatId ?? widget.chatId,
          'message': {
            'id': replyId,
            'sender': reply.senderId,
            'text': reply.text,
            'time': reply.time,
            'attaches': reply.payload?['attaches'] ?? const [],
          },
        },
      };
    }
    _replyTo.value = null;
    _replySourceChatId = null;

    final elements = encrypted
        ? const <Map<String, dynamic>>[]
        : trimFormatElements(content.elements, rawText, text);
    final Map<String, dynamic>? composedPayload =
        (replyPayload == null && elements.isEmpty)
        ? null
        : {...?replyPayload, if (elements.isNotEmpty) 'elements': elements};

    final composed = CachedMessage(
      id: tempId,
      accountId: _myId,
      chatId: widget.chatId,
      senderId: _myId,
      text: wireText,
      time: now,
      status: online ? 'sending' : 'pending',
      payload: composedPayload,
    );
    if (encrypted) MessageDecryptionCache.instance.seed(tempId, text);

    _hasText.value = false;
    _appendLiveMessage(composed);
    _draftController.clear();
    if (!_commentsMode &&
        DraftStore.instance.get(_myId, widget.chatId) != null) {
      unawaited(DraftStore.instance.clear(_myId, widget.chatId));
    }
    _bumpMessages();
    final saved = _commentsMode ? null : _persistOutgoing(composed);
    if (!_commentsMode) {
      unawaited(
        chats.applyOutgoing(
          _myId,
          widget.chatId,
          messageId: tempId,
          time: now,
          text: wireText,
          status: composed.status ?? 'sending',
          elements: elements,
        ),
      );
    }

    // Instant tactile "whoosh" the moment the message leaves the composer,
    // not after the network round-trip — feedback must feel immediate.
    Haptics.send();

    _scrollToBottom();
    _prank.checkTrigger(composed);

    if (!online) return;

    if (_commentsMode) {
      try {
        final id = await commentsModule.sendComment(
          _myId,
          widget.chatId,
          widget.commentPostId!,
          wireText,
          tempId: tempId,
          replyToMessageId: replyId,
          elements: elements,
        );
        if (id.isNotEmpty) {
          _settleOutgoing(tempId, composed.confirmedAs(id));
        }
      } catch (e) {
        _settleOutgoing(tempId, composed.copyWith(status: 'error'));
      }
      return;
    }

    await saved;
    await OutboxService.send(messagesModule, composed);
    if (mounted && chat == null) {
      unawaited(
        chats.refreshChats(api, [widget.chatId]).then((list) {
          if (!mounted || list.isEmpty) return;
          setState(() => chat = list.first);
          _bumpMessages();
          _syncOtherReadTime();
        }),
      );
    }
  }

  int? _resolveOtherId() {
    if (widget.chatType != 'DIALOG' || _myId == 0) return null;
    if (widget.chatId == 0) return null;
    final id = widget.chatId ^ _myId;
    return id > 0 ? id : null;
  }

  int _complaintTypeId(String type) {
    switch (type) {
      case 'CHANNEL':
        return 5;
      case 'CHAT':
        return 4;
      default:
        return 3;
    }
  }

  Future<List<({int id, String title})>> _loadReportReasons(int typeId) async {
    final reasons = await ComplaintsModule.reasonsFor(api, typeId);
    return reasons.map((r) => (id: r.reasonId, title: r.reasonTitle)).toList();
  }

  Future<bool> _reportMessage(
    CachedMessage message,
    int typeId,
    int reasonId,
  ) async {
    final messageIdNum = int.tryParse(message.id);
    if (messageIdNum == null) {
      if (mounted) {
        showCustomNotification(context, 'Не удалось отправить жалобу');
      }
      return false;
    }
    final ok = await ComplaintsModule.sendComplaint(
      api,
      reasonId: reasonId,
      typeId: typeId,
      ids: [messageIdNum],
      parentId: widget.chatId,
    );
    if (!mounted) return ok;
    showCustomNotification(
      context,
      ok ? 'Жалоба отправлена' : 'Не удалось отправить жалобу',
    );
    return ok;
  }

  CachedMessage _replaceMessage(
    int index, {
    String? id,
    String? text,
    String? status,
  }) {
    final old = _messages[index];
    final updated = CachedMessage(
      id: id ?? old.id,
      accountId: old.accountId,
      chatId: old.chatId,
      senderId: old.senderId,
      text: text ?? old.text,
      time: old.time,
      status: status ?? old.status,
      payload: old.payload,
      attachments: old.attachments,
      isControl: old.isControl,
      editHistory: old.editHistory,
    );
    _messages[index] = updated;
    _bumpMessages();
    return updated;
  }

  Future<String> _postCommandMessage(String text) async {
    if (!mounted || _myId == 0) return '';
    final tempId = _nextTempId();
    final now = DateTime.now().millisecondsSinceEpoch;
    final online = api.state == SessionState.online;
    final composed = CachedMessage(
      id: tempId,
      accountId: _myId,
      chatId: widget.chatId,
      senderId: _myId,
      text: text,
      time: now,
      status: online ? 'sending' : 'pending',
    );
    _appendLiveMessage(composed);
    _bumpMessages();
    _scrollToBottom();
    final saved = _persistOutgoing(composed);
    unawaited(
      chats.applyOutgoing(
        _myId,
        widget.chatId,
        messageId: tempId,
        time: now,
        text: text,
        status: composed.status ?? 'sending',
      ),
    );
    if (!online) return tempId;
    await saved;
    return OutboxService.send(messagesModule, composed);
  }

  Future<void> _updateCommandMessage(String id, String text) async {
    if (id.isEmpty) return;
    final i = _messages.indexWhere((m) => m.id == id);
    if (i != -1) {
      final edited = _replaceMessage(i, text: text, status: 'EDITED');
      unawaited(_persistOutgoing(edited));
    }
    if (!id.startsWith('temp_')) {
      await messagesModule.editMessage(widget.chatId, id, text: text);
    }
  }

  CommandContext _commandContext(String args) => CommandContext(
    accountId: _myId,
    chatId: widget.chatId,
    otherUserId: _resolveOtherId(),
    args: args,
    messages: messagesModule,
    isOnline: () => api.state == SessionState.online,
    isActive: () => mounted,
    notify: (message, {duration}) {
      if (mounted) showCustomNotification(context, message, duration: duration);
    },
    postMessage: _postCommandMessage,
    updateMessage: _updateCommandMessage,
    sendPhotos: _sendPhotos,
    sendVideoNote: _sendVideoNote,
  );

  Future<void> _scheduleMessage() async {
    if (_desktopAttachments.isNotEmpty) return;
    final content = _draftController.buildContent();
    final text = content.text.trim();
    if (text.isEmpty || _myId == 0) return;

    final when = await _pickScheduleTime();
    if (when == null || !mounted) return;

    try {
      await messagesModule.sendMessage(
        _myId,
        widget.chatId,
        text,
        scheduledTime: when.millisecondsSinceEpoch,
        elements: _encryptionEnabled
            ? const []
            : trimFormatElements(content.elements, content.text, text),
      );
      if (!mounted) return;
      _hasText.value = false;
      _draftController.clear();
      Haptics.send();
      _markHasScheduled();
      showCustomNotification(
        context,
        'Запланировано на ${formatDateTimeWords(when)}',
      );
    } catch (_) {
      if (!mounted) return;
      Haptics.error();
      showCustomNotification(context, 'Не удалось запланировать сообщение');
    }
  }

  Future<DateTime?> _pickScheduleTime() => showScheduleTimePicker(context);

  void _openScheduledMessages() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ScheduledMessagesScreen(
              chatId: widget.chatId,
              accountId: _myId,
              chatName: widget.name,
            ),
          ),
        )
        .then((_) {
          if (mounted) _refreshScheduledCount();
        });
  }

  Future<void> _persistOutgoing(CachedMessage msg, {String? removeId}) async {
    try {
      if (removeId != null && removeId != msg.id) {
        await AppDatabase.settleOutgoing(removeId, msg.toDbRow());
      } else {
        await AppDatabase.saveMessages([msg.toDbRow()]);
      }
    } catch (_) {}
  }

  Future<void> _loadGroupSenderNames() async {
    if (widget.chatType != 'CHAT' && widget.chatType != 'CHANNEL') return;

    final unknownIds = <int>{};
    for (final msg in _messages) {
      if (msg.isControl) continue;
      final id = msg.senderId;
      if (id == 0 || id == _myId) continue;
      if (ContactCache.get(id) == null) unknownIds.add(id);
    }
    if (unknownIds.isEmpty) return;

    final resolved = await messagesModule.ensureContactNames(unknownIds);
    if (resolved && mounted) _bumpMessages();
  }

  Future<void> _loadForwardedSenderNames() async {
    final forwardIds = <int>{};
    for (final msg in _messages) {
      if (msg.attachments != null) {
        for (final a in msg.attachments!) {
          if (a is ForwardedMessageAttachment) {
            if (a.originalSenderId != 0 &&
                a.originalSenderName == null &&
                ContactCache.get(a.originalSenderId) == null) {
              forwardIds.add(a.originalSenderId);
            }
          }
        }
      }
    }
    if (forwardIds.isEmpty) return;

    final resolved = <int, ({String name, String? avatar})>{};
    for (final id in forwardIds) {
      final name = await messagesModule.searchContactById(id);
      if (name != null) {
        resolved[id] = (name: name, avatar: ContactCache.getAvatar(id));
      }
    }
    if (resolved.isEmpty || !mounted) return;

    var anyChanged = false;
    for (var i = 0; i < _messages.length; i++) {
      final msg = _messages[i];
      final attaches = msg.attachments;
      if (attaches == null) continue;

      var msgChanged = false;
      final newAttaches = attaches.map((a) {
        if (a is ForwardedMessageAttachment &&
            a.originalSenderName == null &&
            resolved.containsKey(a.originalSenderId)) {
          final r = resolved[a.originalSenderId]!;
          msgChanged = true;
          return ForwardedMessageAttachment(
            originalSenderId: a.originalSenderId,
            originalSenderName: r.name,
            originalSenderAvatar: r.avatar,
            originalType: a.originalType,
            originalMessageId: a.originalMessageId,
            originalTime: a.originalTime,
            originalText: a.originalText,
            originalChatId: a.originalChatId,
            originalFormatRanges: a.originalFormatRanges,
            originalAttachments: a.originalAttachments,
            originalContact: a.originalContact,
          );
        }
        return a;
      }).toList();

      if (!msgChanged) continue;
      anyChanged = true;
      _messages[i] = msg.copyWith(attachments: newAttaches);
    }

    if (anyChanged) {
      _bumpMessages();
    }
  }

  Future<void> _scrollToBottom() async {
    if (_chatController.hasNewerHistory) {
      if (!await _chatController.restoreLatest() || !mounted) return;
      _syncReactionNotifiersFromMessages();
      _pruneReactionNotifiers();
      _bumpMessages();
    }
    _returnStack.clear();
    _newMessageCount.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final pos = _scrollController.position;
      final runway = pos.viewportDimension;
      final teleport = pos.pixels > runway * _scrollDownTeleportFactor;
      if (teleport) {
        _pinnedMessageId = null;
        _messageSliverKey = GlobalKey();
        _jumpCacheExtent.value = _jumpCacheExtentPx;
        _bumpMessages();
        _scrollController.jumpTo(runway);
      }
      unawaited(
        _scrollController
            .animateTo(
              pos.minScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            )
            .whenComplete(() {
              if (!teleport) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _jumpCacheExtent.value = null;
              });
            }),
      );
    });
  }

  void _updateScrollDownVisible() {
    if (!_scrollController.hasClients) {
      _setScrollDownVisible(_newMessageCount.value > 0);
      return;
    }
    final pos = _scrollController.position;
    final atBottom = _isNearBottom();
    if (_returnStack.isNotEmpty &&
        atBottom &&
        pos.userScrollDirection != ScrollDirection.idle) {
      _returnStack.clear();
    }
    if (atBottom && _newMessageCount.value > 0) _clearNewMessageCountSoon();
    final reveal = math.min(
      _scrollDownRevealExtent,
      pos.viewportDimension * _scrollDownRevealFactor,
    );
    _setScrollDownVisible(
      pos.pixels >= reveal ||
          _chatController.hasNewerHistory ||
          _returnStack.isNotEmpty ||
          _newMessageCount.value > 0,
    );
  }

  void _setScrollDownVisible(bool show) {
    if (show == _scrollDownVisible) return;
    _scrollDownVisible = show;
    if (show) {
      _scrollDownAnimController.forward();
    } else {
      _scrollDownAnimController.reverse();
    }
  }

  void _noteMissedMessage() {
    _newMessageCount.value++;
    _updateScrollDownVisible();
  }

  void _clearNewMessageCountSoon() {
    if (_clearCountScheduled) return;
    _clearCountScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _clearCountScheduled = false;
      if (!mounted || !_isNearBottom()) return;
      _newMessageCount.value = 0;
      _updateScrollDownVisible();
    });
  }

  _ChatReturnAnchor? _captureReturnAnchor(String messageId) {
    final message = _messages.where((m) => m.id == messageId).firstOrNull;
    if (message == null || !_scrollController.hasClients) return null;
    return (
      id: messageId,
      time: message.time,
      alignment: _messageAlignmentInList(messageId) ?? 0.5,
    );
  }

  void _onScrollDownTap() {
    if (_returningToAnchor || _navigatingToTarget || _scrollingToTarget) return;
    while (_returnStack.isNotEmpty) {
      final anchor = _returnStack.removeLast();
      final alignment = _messageAlignmentInList(anchor.id);
      if (alignment != null && (alignment - anchor.alignment).abs() < 0.01) {
        continue;
      }
      _returningToAnchor = true;
      unawaited(
        _runGoToMessage(
          anchor.id,
          anchor.time,
          alignment: anchor.alignment,
          highlight: false,
        ).whenComplete(() {
          _returningToAnchor = false;
          if (mounted) _updateScrollDownVisible();
        }),
      );
      return;
    }
    unawaited(_scrollToBottom());
  }

  bool _isNearBottom() {
    if (_chatController.hasNewerHistory) return false;
    if (!_scrollController.hasClients) return true;
    return _scrollController.position.pixels <= 120;
  }

  void _startReply(CachedMessage message) {
    _cancelForward();
    _replyTo.value = message;
    _replySourceChatId = null;
    _messageFocusNode.requestFocus();
  }

  void _cancelReply() {
    _replyTo.value = null;
    _replySourceChatId = null;
  }

  Future<void> _pickReplyChat() async {
    final reply = _replyTo.value;
    if (reply == null) return;
    if (reply.id.startsWith('temp_')) {
      showCustomNotification(context, 'Сообщение ещё не отправлено');
      return;
    }

    final sourceChatId = _replySourceChatId ?? widget.chatId;
    final target = await openForwardScreen(context: context);
    if (target == null || !mounted) return;

    if (target.chatId == widget.chatId) {
      _replySourceChatId = sourceChatId == widget.chatId ? null : sourceChatId;
      _messageFocusNode.requestFocus();
      return;
    }

    await chats.ensureChatCached(api, _myId, target.chatId);
    if (!mounted) return;
    pushSwipeable(
      context,
      (_) => ChatScreen(
        chatId: target.chatId,
        name: target.name,
        imageUrl: target.imageUrl,
        chatType: target.chatType,
        replyRequest: ReplyRequest(sourceChatId: sourceChatId, message: reply),
      ),
    );
  }

  void _openSenderProfile(int senderId) {
    if (senderId == 0 || senderId == _myId) return;
    unawaited(
      openContactDialogProfile(
        context,
        accountId: _myId == 0 ? null : _myId,
        contactId: senderId,
        name: ContactCache.get(senderId) ?? 'User #$senderId',
        avatarUrl: ContactCache.getAvatar(senderId),
      ),
    );
  }

  void _openForwardedSource(ForwardedMessageAttachment forwarded) {
    if (forwarded.isChannel) {
      unawaited(_openForwardedChannel(forwarded));
      return;
    }
    final senderId = forwarded.originalSenderId;
    if (senderId == 0 || senderId == _myId) return;
    unawaited(
      openContactDialogProfile(
        context,
        accountId: _myId == 0 ? null : _myId,
        contactId: senderId,
        name:
            forwarded.originalSenderName ??
            ContactCache.get(senderId) ??
            'User #$senderId',
        avatarUrl:
            forwarded.originalSenderAvatar ?? ContactCache.getAvatar(senderId),
      ),
    );
  }

  Future<void> _openForwardedChannel(
    ForwardedMessageAttachment forwarded,
  ) async {
    final sourceChatId = forwarded.originalChatId;
    if (sourceChatId == null) {
      showCustomNotification(context, 'Канал недоступен');
      return;
    }
    final sourceMessageId = forwarded.originalMessageId;
    if (sourceChatId == widget.chatId) {
      if (sourceMessageId == null) return;
      _beginTargetNavigation();
      await _runGoToMessage(sourceMessageId, forwarded.originalTime ?? 0);
      return;
    }

    await chats.ensureChatCached(api, _myId, sourceChatId);
    if (!mounted) return;
    final cached = await chats.getChat(_myId, sourceChatId);
    if (!mounted) return;
    final channel = cached.isEmpty ? null : cached.first;
    openChatSelection(
      Navigator.of(context),
      DesktopChatSelection(
        accountId: _myId,
        chatId: sourceChatId,
        name: channel?.title ?? forwarded.originalSenderName ?? 'Канал',
        imageUrl: channel?.iconUrl ?? forwarded.originalSenderAvatar ?? '',
        chatType: channel?.type ?? 'CHANNEL',
        initialMessageId: sourceMessageId,
        initialMessageTime: forwarded.originalTime,
      ),
    );
  }

  void _openStickerPack(StickerAttachment sticker) {
    final stickerId = int.tryParse(sticker.stickerId ?? '');
    if (stickerId == null) {
      showCustomNotification(context, 'Стикерпак недоступен');
      return;
    }
    showStickerPackSheet(
      context,
      stickerId: stickerId,
      knownSetId: int.tryParse(sticker.stickerPackId ?? ''),
    );
  }

  Future<void> _openReply(ReplyInfo reply, String fromId) async {
    if (_navigatingToTarget || _scrollingToTarget || _returningToAnchor) return;
    final l10n = AppLocalizations.of(context)!;
    final id = reply.messageId;
    if (reply.deleted || id == null || id.isEmpty || id == '0') {
      showCustomNotification(context, l10n.chatMessageNotFound);
      return;
    }
    final sourceChatId = reply.chatIdFor(
      widget.chatId,
      isDialog: (chat?.type ?? widget.chatType) == 'DIALOG',
      inCommentThread: _commentsMode,
    );
    final time = reply.time ?? messageIdToTime(int.tryParse(id) ?? 0);
    await _runGoToMessage(
      id,
      time,
      fromId: fromId,
      alignment: 0.4,
      replySourceChatId: sourceChatId == widget.chatId ? null : sourceChatId,
    );
  }

  Future<bool> _openReplySource(int sourceChatId, String id, int time) async {
    final sourceChat = await messagesModule.getReplySourceChat(
      _myId,
      sourceChatId,
    );
    if (!mounted || !_isRouteCurrent || sourceChat == null) return false;
    final l10n = AppLocalizations.of(context)!;
    unawaited(
      openChatSelection(
        Navigator.of(context),
        DesktopChatSelection(
          accountId: _myId,
          chatId: sourceChatId,
          name: sourceChat.title ?? l10n.contactProfileActionChat,
          imageUrl: sourceChat.iconUrl ?? '',
          chatType: sourceChat.type,
          initialMessageId: id,
          initialMessageTime: time,
        ),
      ),
    );
    return true;
  }

  final Map<String, GlobalKey> _messageKeys = {};

  GlobalKey _keyForMessage(String messageId) =>
      _messageKeys.putIfAbsent(messageId, () => GlobalKey());

  void _openSearch() {
    if (_search.searchMode.value || _selectionMode) return;
    _closeDesktopInsertPanel();
    _search.searchMode.value = true;
    _searchAnim.duration = AppVisualStyle.motion(280);
    _searchAnim.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _search.searchMode.value) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    if (!_search.searchMode.value) return;
    _searchFocusNode.unfocus();
    _searchAnim.reverse();
    _search.reset();
  }

  bool _dismissDesktopLayer() {
    final pane = DesktopDetailPane.maybeOf(context, DesktopDetailKind.chatInfo);
    if (pane?.dismiss() == true) {
      return true;
    } else if (_search.searchMode.value) {
      _closeSearch();
    } else if (_textSelection.value != null) {
      _exitTextSelection();
    } else if (_selectionMode) {
      _clearSelection();
    } else if (_showAttachmentPanel.value) {
      _showAttachmentPanel.value = false;
    } else if (_stickers.showPanel.value) {
      _stickers.hide();
    } else if (_messageEdit.isEditing || _editLookup != null) {
      _cancelMessageEdit();
    } else if (widget.onClose case final onClose?) {
      onClose();
    } else {
      final navigator = Navigator.of(context);
      if (!navigator.canPop()) return false;
      unawaited(navigator.maybePop());
    }
    return true;
  }

  Future<void> _navigateToInitialMessage() async {
    final id = widget.initialMessageId;
    if (id == null) {
      _finishTargetNavigation();
      return;
    }
    await _runGoToMessage(id, widget.initialMessageTime ?? 0);
  }

  Future<void> _runGoToMessage(
    String id,
    int targetTime, {
    String? fromId,
    double alignment = 0.32,
    bool highlight = true,
    int? replySourceChatId,
  }) async {
    if (_scrollingToTarget) return;
    _scrollingToTarget = true;
    final l10n = AppLocalizations.of(context)!;
    final returnAnchor = fromId == null ? null : _captureReturnAnchor(fromId);
    _historyAutoloadSuppressCount++;
    try {
      final loaded = _messages.where((message) => message.id == id).firstOrNull;
      if (loaded?.isRemoved == true) {
        showCustomNotification(context, l10n.chatMessageNotFound);
        return;
      }
      if (loaded == null) {
        if (!_navigatingToTarget) setState(_beginTargetNavigation);
        bool found;
        try {
          found = await _loadMessageWindow(id, targetTime);
        } catch (error) {
          if (replySourceChatId == null || error is SessionExpiredException) {
            rethrow;
          }
          logger.w('Could not look up the quote in the current chat: $error');
          found = false;
        }
        if (!mounted) return;
        if (!found) {
          if (replySourceChatId != null &&
              await _openReplySource(replySourceChatId, id, targetTime)) {
            return;
          }
          if (mounted) {
            showCustomNotification(context, l10n.chatMessageNotFound);
          }
          return;
        }
      }
      _pinnedMessageId = null;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await _scrollToMessagePrecise(id, alignment: alignment);
      if (!mounted) return;
      if (returnAnchor != null) _returnStack.add(returnAnchor);
      if (highlight) _highlightMessage(id);
    } catch (error) {
      logger.w('Could not jump to the message: $error');
      if (mounted) showCustomNotification(context, l10n.chatMessageLoadFailed);
    } finally {
      _scrollingToTarget = false;
      _historyAutoloadSuppressCount--;
      if (_navigatingToTarget) _finishTargetNavigation();
      if (mounted) {
        _updateScrollDownVisible();
        _scheduleReadMarker();
      }
    }
  }

  void _highlightMessage(String id) {
    _highlightTimer?.cancel();
    _highlightMessageId.value = id;
    _highlightTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) _highlightMessageId.value = null;
    });
  }

  ({int min, int max})? _laidOutMessageRange(List<Object> items) {
    int? lo;
    int? hi;
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      if (it is! _MessageItem) continue;
      final ro = _keyForMessage(
        it.message.id,
      ).currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        lo ??= i;
        hi = i;
      }
    }
    if (lo == null) return null;
    return (min: lo, max: hi!);
  }

  Future<void> _scrollToMessagePrecise(
    String id, {
    double alignment = 0.32,
  }) async {
    if (!mounted || !_scrollController.hasClients) return;
    if (_messages.indexWhere((m) => m.id == id) == -1) return;

    final epoch = _userGestureEpoch;
    _historyAutoloadSuppressCount++;
    try {
      var stable = 0;
      for (var iter = 0; iter < 120; iter++) {
        if (!mounted || !_scrollController.hasClients) return;
        if (_userGestureEpoch != epoch) return;
        final listObj = _listKey.currentContext?.findRenderObject();
        final boxObj = _keyForMessage(id).currentContext?.findRenderObject();
        final p = _scrollController.position;

        if (listObj is RenderBox && boxObj is RenderBox && boxObj.attached) {
          final viewportH = listObj.size.height;
          final actualTop = boxObj
              .localToGlobal(Offset.zero, ancestor: listObj)
              .dy;
          final desiredTop = alignment * viewportH;
          final delta = desiredTop - actualTop;
          final target = (p.pixels + delta).clamp(
            p.minScrollExtent,
            p.maxScrollExtent,
          );

          if (delta.abs() <= 2.0 || (target - p.pixels).abs() <= 1.0) {
            stable++;
            if (stable >= 4) return;
            await Future.delayed(const Duration(milliseconds: 60));
            continue;
          }
          stable = 0;
          _scrollController.jumpTo(target);
          await WidgetsBinding.instance.endOfFrame;
          continue;
        }

        stable = 0;
        final items = _buildCombinedItems();
        final pos = items.indexWhere(
          (it) => it is _MessageItem && it.message.id == id,
        );
        if (pos == -1) return;

        final viewportH = listObj is RenderBox ? listObj.size.height : 600.0;
        var stepMag = viewportH * 0.8;
        if (stepMag > 700) stepMag = 700;

        final range = _laidOutMessageRange(items);
        final step = (range != null && pos > range.max) ? -stepMag : stepMag;

        final target = (p.pixels + step).clamp(
          p.minScrollExtent,
          p.maxScrollExtent,
        );
        if ((target - p.pixels).abs() < 1.0) return;
        _scrollController.jumpTo(target);
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      _historyAutoloadSuppressCount--;
    }
  }

  Future<void> _openSearchResult(MessageSearchResult result) async {
    _closeSearch();
    if (_messages.any((m) => m.id == result.id)) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      _scrollToLoadedMessage(result.id);
      return;
    }
    setState(_beginTargetNavigation);
    await _runGoToMessage(result.id, result.time);
  }

  void _scrollToLoadedMessage(
    String messageId, {
    double alignment = 0.4,
    bool highlight = true,
    bool notifyIfMissing = true,
    VoidCallback? onSettled,
  }) {
    if (!_scrollController.hasClients) {
      onSettled?.call();
      return;
    }
    final items = _buildCombinedItems();
    final pos = items.indexWhere(
      (it) => it is _MessageItem && it.message.id == messageId,
    );
    if (pos == -1) {
      if (notifyIfMissing) {
        showCustomNotification(
          context,
          AppLocalizations.of(context)!.chatMessageNotLoaded,
        );
      }
      onSettled?.call();
      return;
    }

    final laidOut = _keyForMessage(
      messageId,
    ).currentContext?.findRenderObject();
    if (laidOut is! RenderBox || !laidOut.attached) {
      _jumpNearMessage(messageId);
    }

    if (highlight) _highlightMessage(messageId);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _alignLoadedMessage(messageId, alignment, 0, onSettled: onSettled),
    );
  }

  ({int oldest, int newest}) _visibleItemRange(
    List<Object> items,
    RenderBox listBox,
  ) {
    var oldest = -1;
    var newest = -1;
    final viewportBottom = listBox.size.height;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! _MessageItem) continue;
      final box = _messageKeys[item.message.id]?.currentContext
          ?.findRenderObject();
      if (box is! RenderBox || !box.attached) {
        if (oldest != -1) break;
        continue;
      }
      final top = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
      if (top + box.size.height <= 0 || top >= viewportBottom) {
        if (oldest != -1) break;
        continue;
      }
      if (oldest == -1) oldest = i;
      newest = i;
    }
    return (oldest: oldest, newest: newest);
  }

  double _jumpStepScreens(int index, ({int oldest, int newest}) visible) {
    if (visible.oldest == -1) return 1;
    final perScreen = visible.newest - visible.oldest + 1;
    if (perScreen <= 0) return 1;
    final away = index < visible.oldest
        ? visible.oldest - index
        : index - visible.newest;
    return (away / perScreen).clamp(1.0, _jumpStepMaxScreens);
  }

  bool _jumpNearMessage(String messageId) {
    if (!_scrollController.hasClients) return false;
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox || listBox.size.height <= 0) return false;
    final items = _buildCombinedItems();
    final index = items.indexWhere(
      (it) => it is _MessageItem && it.message.id == messageId,
    );
    if (index == -1) return false;

    final visible = _visibleItemRange(items, listBox);
    final position = _scrollController.position;
    final step = position.viewportDimension * _jumpStepScreens(index, visible);
    final double next;
    if (visible.oldest == -1 || index < visible.oldest) {
      next = position.pixels + step;
    } else if (index > visible.newest) {
      next = position.pixels - step;
    } else {
      return false;
    }
    final clamped = next.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((clamped - position.pixels).abs() < 0.5) return false;
    _scrollController.jumpTo(clamped);
    return true;
  }

  void _alignLoadedMessage(
    String messageId,
    double alignment,
    int attempt, {
    int frames = 0,
    int? epoch,
    VoidCallback? onSettled,
  }) {
    if (!mounted ||
        !_scrollController.hasClients ||
        (epoch != null && epoch != _userGestureEpoch)) {
      onSettled?.call();
      return;
    }
    final listBox = _listKey.currentContext?.findRenderObject();
    final box = _keyForMessage(messageId).currentContext?.findRenderObject();
    if (listBox is! RenderBox || box is! RenderBox || !box.attached) {
      if (attempt >= _jumpStallLimit || frames >= _jumpFrameLimit) {
        onSettled?.call();
        return;
      }
      final moved = _jumpNearMessage(messageId);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _alignLoadedMessage(
          messageId,
          alignment,
          moved ? 0 : attempt + 1,
          frames: frames + 1,
          epoch: epoch,
          onSettled: onSettled,
        ),
      );
      return;
    }

    final viewportHeight = listBox.size.height;
    final actualTop = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
    final desiredTop = alignment.clamp(0.0, 1.0) * viewportHeight;
    final delta = desiredTop - actualTop;
    final pos = _scrollController.position;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );

    if (viewportHeight <= 0 ||
        delta.abs() <= 0.5 ||
        (target - pos.pixels).abs() <= 0.5 ||
        attempt >= _jumpStallLimit ||
        frames >= _jumpFrameLimit) {
      onSettled?.call();
      return;
    }

    _scrollController.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _alignLoadedMessage(
        messageId,
        alignment,
        attempt + 1,
        frames: frames + 1,
        epoch: epoch,
        onSettled: onSettled,
      ),
    );
  }

  String _searchSenderName(int senderId) {
    if (senderId == _myId) return 'Вы';
    final cached = ContactCache.get(senderId);
    if (cached != null && cached.isNotEmpty) return cached;
    if (widget.chatType == 'DIALOG') return widget.name;
    return 'Пользователь';
  }

  String? _searchSenderAvatar(int senderId) {
    final cached = ContactCache.getAvatar(senderId);
    if (cached != null && cached.isNotEmpty) return cached;
    if (senderId != _myId &&
        widget.chatType == 'DIALOG' &&
        widget.imageUrl.isNotEmpty) {
      return widget.imageUrl;
    }
    return null;
  }

  int _firstUnreadIndex() {
    final anchor = _unreadAnchorTime;
    if (anchor == null) return -1;
    return _messages.indexWhere((m) => m.time > anchor);
  }

  List<Object> _buildCombinedItems() {
    final key = Object.hash(
      _messagesRev.value,
      _messages.length,
      _unreadAnchorTime,
    );
    final cached = _combinedItemsCache;
    if (cached != null && _combinedItemsKey == key) return cached;

    final unreadIndex = _firstUnreadIndex();

    final List<Object> items = [];
    DateTime? day;
    for (var i = 0; i < _messages.length; i++) {
      final msg = _messages[i];
      final local = DateTime.fromMillisecondsSinceEpoch(msg.time);
      if (!DateUtils.isSameDay(local, day)) {
        day = DateUtils.dateOnly(local);
        items.add(_DateSeparatorItem(day));
      }
      if (i == unreadIndex) items.add(const _UnreadSeparatorItem());
      items.add(_MessageItem(msg, i, day!));
    }

    if (_floatingDateTimer?.isActive == true) _scheduleDateUpdate();
    _combinedItemsCache = items;
    _combinedItemsKey = key;
    return items;
  }

  void _onScrollForDate() {
    if (!_scrollController.hasClients) return;

    _floatingDateTimer?.cancel();
    _floatingDateTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _floatingDateAnimController.reset();
      } else {
        _floatingDateAnimController.reverse();
      }
    });
    _scheduleDateUpdate();
  }

  void _scheduleDateUpdate() {
    if (_floatingDateScheduled) return;
    _floatingDateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _floatingDateScheduled = false;
      if (!mounted || _floatingDateTimer?.isActive != true) return;
      _updateFloatingDate();
    });
  }

  void _updateFloatingDate() {
    final items = _combinedItemsCache;
    final sliver = _messageSliverKey.currentContext?.findRenderObject();
    final viewport = _listKey.currentContext?.findRenderObject();
    if (items == null ||
        sliver is! RenderSliverList ||
        !sliver.attached ||
        viewport is! RenderBox ||
        !viewport.hasSize) {
      return;
    }
    final top = _floatingDateTop(_pinnedBannerHeight.value);
    for (
      var row = sliver.lastChild;
      row != null;
      row = sliver.childBefore(row)
    ) {
      final index = items.length - sliver.indexOf(row);
      if (index < 0 || index >= items.length) continue;
      final y = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (y + row.size.height <= top) continue;
      final item = items[index];
      if (item is _DateSeparatorItem) break;
      if (item is! _MessageItem) continue;
      _floatingDate.value = item.date;
      if (MediaQuery.disableAnimationsOf(context)) {
        _floatingDateAnimController.value = 1;
      } else if (!_floatingDateAnimController.isForwardOrCompleted) {
        _floatingDateAnimController.forward();
      }
      return;
    }
    _floatingDateAnimController.reset();
  }

  Widget _buildDateSeparatorWidget(
    BuildContext context,
    DateTime date, {
    bool floating = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      key: floating ? const ValueKey('floating-chat-date') : ValueKey(date),
      padding: EdgeInsets.symmetric(vertical: floating ? 2 : 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            formatChatDate(date, AppLocalizations.of(context)!),
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 12,
              fontStyle: floating ? FontStyle.normal : FontStyle.italic,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnreadSeparatorWidget(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = cs.primary;
    return Padding(
      key: _unreadSeparatorKey,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1.5,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'Непрочитанные сообщения',
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1.5,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = _prank.active
        ? _prank.pinkTheme(Theme.of(context))
        : Theme.of(context);
    final cs = theme.colorScheme;
    final underlap = _effectiveChrome != ChatChromeStyle.color;

    // TODO: Локализация
    // TODO: Cклонения
    final mq = MediaQuery.of(context);
    final bottomInset = _keyboardReserve > 0
        ? math.max(mq.viewInsets.bottom, _keyboardReserve)
        : mq.viewInsets.bottom;
    final screen = ListenableBuilder(
      listenable: Listenable.merge([
        _selectedIds,
        _search.searchMode,
        _textSelection,
      ]),
      builder: (context, child) => PopScope(
        canPop:
            _selectedIds.value.isEmpty &&
            !_search.searchMode.value &&
            _textSelection.value == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_search.searchMode.value) {
            _closeSearch();
          } else if (_textSelection.value != null) {
            _exitTextSelection();
          } else {
            _clearSelection();
          }
        },
        child: child!,
      ),
      child: MediaQuery(
        data: mq.copyWith(
          viewInsets: mq.viewInsets.copyWith(bottom: bottomInset),
        ),
        child: Theme(
          data: isDesktopPlatform ? chatFocusTheme(theme) : theme,
          child: ValueListenableBuilder<bool>(
            valueListenable: AppSwipeBackDesktop.current,
            builder: (context, desktopSwipe, child) => SwipeToPop(
              enabled: widget.embedded && desktopSwipe,
              onPop: widget.onClose,
              child: child!,
            ),
            child: AnimatedBuilder(
              animation: _searchAnim,
              child: LottieHoldScope(
                isHeld: _animojiHold,
                child: underlap ? _buildUnderlapBody() : _buildColorBody(),
              ),
              builder: (context, body) {
                final chat = Scaffold(
                  backgroundColor: cs.surface,
                  extendBodyBehindAppBar: underlap,
                  appBar: _buildAppBar(cs),
                  body: body,
                );
                if (!isDesktopPlatform) return chat;
                return DesktopFileDrop(
                  canDrop: () => _canStageDesktopAttachments &&
                      identical(ChatScreen._visibleDesktopChat, this),
                  onFiles: _stageDesktopFiles,
                  child: chat,
                );
              },
            ),
          ),
        ),
      ),
    );
    if (!isDesktopPlatform || !widget.embedded) {
      return RepaintBoundary(key: _prank.captureKey, child: screen);
    }
    return ChatPaneTransition(
      boundaryKey: _prank.captureKey,
      chatId: widget.chatId,
      child: screen,
    );
  }

  Widget _buildPinnedAndPill() {
    return ValueListenableBuilder<PlaybackKind?>(
      valueListenable: MediaPlayback.instance.primary,
      builder: (context, kind, _) {
        final merged = kind != null;
        final banner = _buildPinnedBanner(
          floating: true,
          borderRadius: merged
              ? const BorderRadius.vertical(top: Radius.circular(16))
              : null,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?banner,
            MediaPlaybackPill(
              borderRadius: banner == null
                  ? BorderRadius.circular(16)
                  : const BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
          ],
        );
      },
    );
  }

  Widget? _buildPinnedBanner({
    required bool floating,
    BorderRadius? borderRadius,
  }) {
    final pinned = chat;
    if (pinned == null || !pinned.hasPinnedMessage) return null;
    return _PinnedMessageBanner(
      text: pinned.pinnedMsgText,
      isPreview: pinned.pinnedMsgIsPreview,
      floating: floating,
      borderRadius: borderRadius,
      frosted: _effectiveChrome == ChatChromeStyle.transparent,
      liquid: _liquidChrome,
      backdropKey: _pillBackdrop,
      onTap: _jumpToPinnedMessage,
      onUnpin: pinned.canPinMessages(_myId)
          ? () => unawaited(_unpinCurrentMessage())
          : null,
    );
  }

  Widget _buildColorBody() {
    final cs = Theme.of(context).colorScheme;
    final banner = _buildPinnedBanner(floating: false);
    final frosted = _composerFrosted;
    final composer = _MeasureSize(
      onHeight: (value) => _composerHeight.value = value,
      child: _buildComposerArea(context),
    );
    return Column(
      children: [
        ?banner,
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (AppVisualStyle.isTelegram && (_wallpaper?.isImage ?? true))
                const DefaultChatWallpaper(),
              if (_wallpaper case final wallpaper?)
                ChatWallpaperView(wallpaper: wallpaper),
              Positioned.fill(child: _buildMessagesArea()),
              ValueListenableBuilder<double>(
                valueListenable: _composerHeight,
                builder: (context, height, _) => Positioned(
                  left: 0,
                  right: 0,
                  bottom: frosted ? height : 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MentionPanelView(mentionPanel: _mentionPanel),
                      CommandPanelView(commandPanel: _commandPanel),
                    ],
                  ),
                ),
              ),
              VideoNoteRecordingLayer(controller: _note),
              if (frosted)
                Positioned(left: 0, right: 0, bottom: 0, child: composer),
              SearchOverlay(
                cs: cs,
                searchAnim: _searchAnim,
                search: _search,
                onOpenResult: _openSearchResult,
                senderName: _searchSenderName,
                senderAvatar: _searchSenderAvatar,
              ),
            ],
          ),
        ),
        if (!frosted) composer,
      ],
    );
  }

  double _pinnedBannerTop() {
    final glossy = AppVisualStyle.current.value.glossyChrome;
    return MediaQuery.paddingOf(context).top +
        (glossy ? _glossyHeaderHeight : kToolbarHeight) -
        _pinnedBannerLift;
  }

  Widget _buildUnderlapBody() {
    final cs = Theme.of(context).colorScheme;
    final vignette = _chromeVignette;
    final bannerTop = _pinnedBannerTop();
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_wallpaper != null)
          Positioned.fill(child: ChatWallpaperView(wallpaper: _wallpaper!)),
        Positioned.fill(child: _buildMessagesArea()),
        SearchOverlay(
          cs: cs,
          searchAnim: _searchAnim,
          search: _search,
          onOpenResult: _openSearchResult,
          senderName: _searchSenderName,
          senderAvatar: _searchSenderAvatar,
        ),
        if (vignette) ...[
          if (AppVisualStyle.current.value.glossyChrome)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildEdgeVignette(cs, top: true),
            ),
          ValueListenableBuilder<double>(
            valueListenable: _composerHeight,
            builder: (context, height, _) => _composerPaintsSurface
                ? Positioned(
                    left: 0,
                    right: 0,
                    bottom: height,
                    child: _buildEdgeFade(cs),
                  )
                : Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _buildEdgeVignette(cs, top: false, height: height),
                  ),
          ),
        ],
        Positioned(
          top: bannerTop,
          left: 8,
          right: 8,
          child: _MeasureSize(
            onHeight: (value) => _pinnedBannerHeight.value = value,
            child: _buildPinnedAndPill(),
          ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _composerHeight,
          builder: (context, height, _) => Positioned(
            left: 0,
            right: 0,
            bottom: height,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MentionPanelView(mentionPanel: _mentionPanel),
                CommandPanelView(commandPanel: _commandPanel),
              ],
            ),
          ),
        ),
        VideoNoteRecordingLayer(controller: _note),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Builder(
            builder: (context) => MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: _MeasureSize(
                onHeight: (value) => _composerHeight.value = value,
                child: _buildComposerArea(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEdgeFade(ColorScheme cs) {
    return IgnorePointer(
      child: Container(
        height: _edgeFadeHeight,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [cs.surface, cs.surface.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }

  Widget _buildEdgeVignette(
    ColorScheme cs, {
    required bool top,
    double? height,
  }) {
    final double resolved;
    if (height != null) {
      resolved = height;
    } else {
      final glossy = AppVisualStyle.current.value.glossyChrome;
      resolved =
          MediaQuery.paddingOf(context).top +
          (glossy ? _glossyHeaderHeight : kToolbarHeight);
    }
    return IgnorePointer(
      child: Container(
        height: resolved,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [cs.surface, cs.surface.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }

  Widget _buildMessagesArea() {
    final showShimmer =
        _navigatingToTarget ||
        (_messages.isEmpty ? _isLoading : _awaitingPosition);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: showShimmer,
          child: Opacity(
            opacity: showShimmer ? 0.0 : 1.0,
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification &&
                    notification.dragDetails != null) {
                  _userGestureEpoch++;
                } else if (notification is ScrollEndNotification) {
                  _updateReadMarker();
                }
                return false;
              },
              child: _buildMessagesList(),
            ),
          ),
        ),
        if (showShimmer)
          Positioned.fill(child: ShimmerLoading(shimmer: _shimmerController)),
      ],
    );
  }

  Widget _buildMessagesList() =>
      _messageListWidget ??= _ChatMessageList(this, key: _messageListKey);

  EdgeInsets _messagesListPadding(BuildContext context) {
    if (AppAppearance.chatChrome == ChatChromeStyle.color) {
      return const EdgeInsets.symmetric(vertical: 8);
    }
    final topInset = MediaQuery.paddingOf(context).top;
    return EdgeInsets.only(top: topInset + 8, bottom: 8);
  }

  double _floatingDateTop(double pinnedHeight) {
    if (AppAppearance.chatChrome == ChatChromeStyle.color) {
      final glossy = AppVisualStyle.current.value.glossyChrome;
      return glossy ? 2 : 4;
    }
    if (chat?.hasPinnedMessage == true && pinnedHeight > 0) {
      return _pinnedBannerTop() + pinnedHeight + 2;
    }
    return _pinnedBannerTop() + 2;
  }

  Widget _buildLoadMoreIndicator() {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(child: SmallSpinner(size: 22, color: cs.onSurfaceVariant)),
    );
  }

  Widget _buildMessagesListContent() {
    if (_messages.isEmpty) {
      return Center(
        child: Text(
          'No messages yet',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final items = _buildCombinedItems();
    final rowIndices = {
      for (var index = 0; index < items.length; index++)
        if (items[index] case _MessageItem(:final message))
          'msg_${message.id}': items.length - index,
    };

    return Stack(
      key: _listKey,
      children: [
        ValueListenableBuilder<double>(
          valueListenable: AppCacheExtent.current,
          builder: (context, userCacheExtent, _) =>
              ValueListenableBuilder<double?>(
                valueListenable: _jumpCacheExtent,
                builder: (context, jumpExtent, _) {
                  final cacheExtent =
                      jumpExtent != null && jumpExtent < userCacheExtent
                      ? jumpExtent
                      : userCacheExtent;
                  return CustomScrollView(
                    key:
                        widget.embedded &&
                            widget.initialMessageId == null &&
                            !_commentsMode
                        ? PageStorageKey((
                            MessageSessionCache.generation,
                            _myId,
                            widget.chatId,
                          ))
                        : null,
                    controller: _scrollController,
                    reverse: true,
                    physics: _listPhysics,
                    cacheExtent: cacheExtent,
                    slivers: [
                      SliverPadding(
                        padding: _messagesListPadding(context),
                        sliver: SliverList(
                          key: _messageSliverKey,
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              if (index == 0) {
                                return ValueListenableBuilder<double>(
                                  valueListenable: _composerHeight,
                                  builder: (context, height, _) => SizedBox(
                                    height: _composerUnderlap ? height : 0,
                                  ),
                                );
                              }
                              if (index > items.length) {
                                return _buildLoadMoreIndicator();
                              }
                              final item = items[items.length - index];

                              if (item is _DateSeparatorItem) {
                                return _buildDateSeparatorWidget(
                                  context,
                                  item.date,
                                );
                              }

                              if (item is _UnreadSeparatorItem) {
                                return _buildUnreadSeparatorWidget(context);
                              }

                              final msgItem = item as _MessageItem;
                              final message = msgItem.message;
                              final msgIndex = msgItem.index;
                              final isMe = message.senderId == _myId;
                              final prevMessage = msgIndex > 0
                                  ? _messages[msgIndex - 1]
                                  : null;
                              final nextMessage =
                                  msgIndex < _messages.length - 1
                                  ? _messages[msgIndex + 1]
                                  : null;

                              final bool isChannelPost =
                                  !_commentsMode &&
                                  (chat?.type ?? widget.chatType) ==
                                      'CHANNEL' &&
                                  !message.isControl;
                              final bool isCommentedPost =
                                  _commentsMode &&
                                  message.id == widget.commentPostId;

                              final reactionSettings = _reactionSettingsFor(
                                message,
                              );
                              final onReact = reactionSettings.isActive
                                  ? (String emoji) =>
                                        _reactToMessage(message, emoji)
                                  : null;
                              final bubble = MessageBubble(
                                message: message,
                                isMe: isMe,
                                myId: _myId,
                                prevMessage: prevMessage,
                                nextMessage: nextMessage,
                                chatType: _commentsMode
                                    ? 'CHAT'
                                    : (chat?.type ?? widget.chatType),
                                chatId: widget.chatId,
                                photoActions: _photoActions,
                                overrideStatus: _effectiveStatus(message),
                                otherReadTime: _otherReadTime,
                                reactionsListenable: _reactionNotifierFor(
                                  message,
                                ),
                                reactionAnimation: _reactionAnimation,
                                uploadProgress: _photoProgressFor(message),
                                onReplyTap: (reply) =>
                                    unawaited(_openReply(reply, message.id)),
                                onAvatarTap: _openSenderProfile,
                                onForwardedSourceTap: _openForwardedSource,
                                onStickerTap: _openStickerPack,
                                onReactionTap: onReact,
                                peerName: widget.name,
                                peerAvatarUrl: widget.imageUrl,
                                senderNameOverride: isCommentedPost
                                    ? widget.name
                                    : null,
                                senderAvatarOverride: isCommentedPost
                                    ? widget.imageUrl
                                    : null,
                                textSelection: _textSelection,
                                textSelectionDrag: _textSelectionDrag,
                                textSelectionController:
                                    _textSelectionController,
                                onExitTextSelection: _exitTextSelectionRequest,
                                allowCopyText: !(chat?.copyDisabled ?? false),
                                commentsLabel: isChannelPost
                                    ? _commentsLabelFor(message.id)
                                    : null,
                                onCommentsTap: isChannelPost
                                    ? () => _openComments(message)
                                    : null,
                              );

                              final canReport = !isMe && !message.isControl;
                              final reportTypeId = _complaintTypeId(
                                chat?.type ?? widget.chatType,
                              );

                              final pressable = _SelectableMessageRow(
                                message: message,
                                sourceName: widget.name,
                                isMe: isMe,
                                selectedIds: _selectedIds,
                                textSelection: _textSelection,
                                selectionAnim: _selectionAnim,
                                isSelectionActive: () => _selectionMode,
                                onToggleSelection: () =>
                                    _toggleSelection(message),
                                onEnterSelection: () =>
                                    _enterSelection(message),
                                onStartTextSelection: (pos, granularity, area) =>
                                    _startTextSelection(
                                      message,
                                      pos,
                                      granularity,
                                      area,
                                    ),
                                onDragTextSelection: (drag) =>
                                    _updateTextSelection(message.id, drag),
                                onExitTextSelection: _exitTextSelection,
                                isDesktopTextSelectionActive: () =>
                                    _textSelection.value?.id == message.id &&
                                    _textSelection.value?.area != null,
                                textSelectionController:
                                    _textSelectionController,
                                onDelete: () =>
                                    _confirmDeleteMessage(message.id, isMe),
                                onEdit: _canEditMessage(message)
                                    ? () => _startEditMessage(message)
                                    : null,
                                onReply: message.isControl
                                    ? null
                                    : () => _startReply(message),
                                onForward:
                                    message.isControl ||
                                        (chat?.forwardDisabled ?? false)
                                    ? null
                                    : () => _forwardMessages([message]),
                                allowCopy: !(chat?.copyDisabled ?? false),
                                onMarkUnread: message.isControl
                                    ? null
                                    : () => _markMessageUnread(message),
                                onPin: _canPinMessage(message)
                                    ? () => _togglePinMessage(message)
                                    : null,
                                isPinned: () =>
                                    chat?.pinnedMsgId ==
                                    int.tryParse(message.id),
                                loadReadBy: _canShowReadBy(message)
                                    ? () => _loadReadBy(message)
                                    : null,
                                onReaderTap: _openSenderProfile,
                                loadReportReasons: canReport
                                    ? () => _loadReportReasons(reportTypeId)
                                    : null,
                                onReport: canReport
                                    ? (reasonId) => _reportMessage(
                                        message,
                                        reportTypeId,
                                        reasonId,
                                      )
                                    : null,
                                onReact: onReact,
                                reactionSettings: reactionSettings,
                                reactions: _reactionNotifierFor(message),
                                child: bubble,
                              );

                              final isChannel =
                                  (chat?.type ?? widget.chatType) == 'CHANNEL';
                              final swipeable = (message.isControl || isChannel)
                                  ? pressable
                                  : _SwipeToReply(
                                      isMe: isMe,
                                      onReply: () => _startReply(message),
                                      child: pressable,
                                    );

                              final Widget child;
                              if (_deletingIds.contains(message.id)) {
                                child = _DeletingMessageAnimation(
                                  key: ValueKey('del_${message.id}'),
                                  onComplete: () => _finalizeDelete(message.id),
                                  child: IgnorePointer(child: swipeable),
                                );
                              } else {
                                child = MessageEntrance(
                                  animate: _arrivals.contains(message.id),
                                  child: swipeable,
                                );
                              }

                              final highlightable =
                                  ValueListenableBuilder<String?>(
                                    valueListenable: _highlightMessageId,
                                    builder: (context, hl, c) =>
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 250,
                                          ),
                                          color: hl == message.id
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                                    .withValues(alpha: 0.12)
                                              : Colors.transparent,
                                          child: c,
                                        ),
                                    child: child,
                                  );

                              final builtItem = KeyedSubtree(
                                key: ValueKey('msg_${message.id}'),
                                child: KeyedSubtree(
                                  key: _keyForMessage(message.id),
                                  child: highlightable,
                                ),
                              );
                              return message.id == _prank.bubbleId
                                  ? KeyedSubtree(
                                      key: _prank.bubbleKey,
                                      child: builtItem,
                                    )
                                  : builtItem;
                            },
                            findChildIndexCallback: (key) =>
                                key is ValueKey<String>
                                    ? rowIndices[key.value]
                                    : null,
                            childCount:
                                items.length + 1 + (_isLoadingMore ? 1 : 0),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _pinnedBannerHeight,
          builder: (context, pinnedHeight, child) => Positioned(
            top: _floatingDateTop(pinnedHeight),
            left: 0,
            right: 0,
            child: child!,
          ),
          child: IgnorePointer(
            child: ValueListenableBuilder<DateTime?>(
              valueListenable: _floatingDate,
              builder: (context, date, _) {
                if (date == null) return const SizedBox.shrink();
                return AnimatedBuilder(
                  animation: _floatingDateCurved,
                  builder: (context, child) {
                    final t = _floatingDateCurved.value;
                    return Opacity(
                      opacity: t,
                      child: Transform.scale(
                        scale: 0.82 + 0.18 * t,
                        child: child,
                      ),
                    );
                  },
                  child: _buildDateSeparatorWidget(
                    context,
                    date,
                    floating: true,
                  ),
                );
              },
            ),
          ),
        ),
        _buildScrollDownButton(),
      ],
    );
  }

  Widget _buildScrollDownButton() {
    final cs = Theme.of(context).colorScheme;
    final frosted = _effectiveChrome == ChatChromeStyle.transparent;
    return ValueListenableBuilder<double>(
      valueListenable: _composerHeight,
      builder: (context, height, child) => Positioned(
        right: _materialComposer
            ? (_materialIconSlot - _scrollDownSize) / 2
            : 16,
        bottom: (_composerUnderlap ? height : 0) + 12,
        child: child!,
      ),
      child: AnimatedBuilder(
        animation: _scrollDownCurved,
        builder: (context, child) {
          final t = _scrollDownCurved.value;
          if (t == 0) return const SizedBox.shrink();
          final backdropVisible = t >= 1;
          return Opacity(
            opacity: t,
            child: Transform.scale(
              scale: 0.82 + 0.18 * t,
              child: SizedBox(
                width: _scrollDownSize,
                height: _scrollDownSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: GlossyPill(
                        color: frosted || _liquidChrome
                            ? AppFrost.glassTint(cs)
                            : null,
                        blurSigma: frosted && !_liquidChrome && backdropVisible
                            ? AppFrost.sigma
                            : null,
                        liquid: _liquidChrome,
                        backdropKey: _pillBackdrop,
                        elevated: true,
                        onTap: _onScrollDownTap,
                        child: child!,
                      ),
                    ),
                    Positioned(
                      top: -5,
                      right: -3,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _newMessageCount,
                        builder: (context, count, _) => count <= 0
                            ? const SizedBox.shrink()
                            : AnimatedValueSwap<int>(
                                value: count > 99 ? 100 : count,
                                alignment: Alignment.centerRight,
                                builder: (context, value) =>
                                    _unreadBadge(cs, value),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: Center(
          child: Icon(
            Symbols.keyboard_arrow_down,
            color: cs.onSurface,
            weight: 500,
            size: 26,
          ),
        ),
      ),
    );
  }

  Widget _unreadBadge(ColorScheme cs, int count) {
    return Container(
      constraints: const BoxConstraints(minWidth: 21),
      height: 21,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cs.primary,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: cs.onPrimary,
          fontSize: 12,
          height: 1,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Uint8List _buildWave(List<double> amps, {int bars = 80}) {
    final out = Uint8List(bars);
    if (amps.isEmpty) return out;
    for (var i = 0; i < bars; i++) {
      final start = (i * amps.length / bars).floor();
      final end = (((i + 1) * amps.length / bars).ceil()).clamp(
        start + 1,
        amps.length,
      );
      var peak = 0.0;
      for (var j = start; j < end; j++) {
        if (amps[j] > peak) peak = amps[j];
      }
      out[i] = (peak * 120).round().clamp(0, 120);
    }
    return out;
  }

  Future<void> _sendVoice(File file, int durationMs, List<double> amps) async {
    if (_myId == 0) {
      try {
        await file.delete();
      } catch (_) {}
      return;
    }
    final wave = _buildWave(amps);
    final placeholder = _addOptimisticMediaMessage(
      AudioAttachment(
        duration: durationMs,
        waveform: String.fromCharCodes(wave),
      ),
    );

    unawaited(
      UploadService.instance.sendVoice(
        accountId: _myId,
        chatId: widget.chatId,
        tempId: placeholder.id,
        file: file,
        durationMs: durationMs,
        wave: wave,
        placeholder: placeholder,
      ),
    );
  }

  Future<void> _sendVideoNote(File file, int durationMs) async {
    if (_myId == 0) {
      try {
        await file.delete();
      } catch (_) {}
      return;
    }
    final placeholder = _addOptimisticMediaMessage(
      VideoAttachment(duration: durationMs, videoType: 1, localPath: file.path),
    );

    unawaited(_loadLocalVideoNotePoster(placeholder.id, file, durationMs));
    unawaited(
      UploadService.instance.sendVideoNote(
        accountId: _myId,
        chatId: widget.chatId,
        tempId: placeholder.id,
        file: file,
        durationMs: durationMs,
        placeholder: placeholder,
      ),
    );
  }

  Future<void> _loadLocalVideoNotePoster(
    String tempId,
    File file,
    int durationMs,
  ) async {
    try {
      final frames = await VideoTranscoder.frames(file.path, const [0]);
      final frame = frames.firstOrNull;
      if (!mounted || frame == null) return;
      final index = _messages.indexWhere((message) => message.id == tempId);
      if (index < 0) return;
      _messages[index] = _messages[index].copyWith(
        attachments: [
          VideoAttachment(
            duration: durationMs,
            videoType: 1,
            localPath: file.path,
            previewData: 'data:image/jpeg;base64,${base64Encode(frame)}',
          ),
        ],
      );
      _bumpMessages();
    } catch (error) {
      logger.w('Could not prepare the local video note poster: $error');
    }
  }

  CachedMessage _addOptimisticMediaMessage(
    MessageAttachment attachment, {
    String? caption,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final tempId = _nextTempId();
    final msg = CachedMessage(
      id: tempId,
      accountId: _myId,
      chatId: widget.chatId,
      senderId: _myId,
      text: caption,
      time: now,
      status: 'sending',
      attachments: [attachment],
    );
    _appendLiveMessage(msg);
    _bumpMessages();
    Haptics.send();
    _scrollToBottom();
    return msg;
  }

  void _updateFileMessageStatus(
    String tempId,
    String status, {
    String? realId,
  }) {
    if (!mounted) return;
    final old = _messages.where((m) => m.id == tempId).firstOrNull;
    if (old == null) return;
    _settleOutgoing(
      tempId,
      realId == null ? old.copyWith(status: status) : old.confirmedAs(realId),
    );
  }

  Future<void> _sendHistoryFile(FileHistoryEntry entry) async {
    final tempId = _addOptimisticMediaMessage(
      FileAttachment(
        fileId: entry.fileId,
        fileToken: entry.token,
        name: entry.filename,
        size: entry.size,
      ),
    ).id;
    _showAttachmentPanel.value = false;
    try {
      final realId = await messagesModule.sendFileMessage(
        widget.chatId,
        entry.fileId,
        tempId: tempId,
        token: entry.token,
      );
      _updateFileMessageStatus(
        tempId,
        realId != null ? 'sent' : 'error',
        realId: realId,
      );
    } catch (_) {
      _updateFileMessageStatus(tempId, 'error');
    }
  }

  Future<bool> _sendFileById(int fileId) async {
    final tempId = _addOptimisticMediaMessage(
      FileAttachment(fileId: fileId),
    ).id;
    try {
      final realId = await messagesModule.sendFileMessage(
        widget.chatId,
        fileId,
        tempId: tempId,
      );
      final ok = realId != null;
      if (!mounted) return ok;
      if (ok) {
        FileHistoryCache.add(
          FileHistoryEntry(fileId: fileId, sentAt: DateTime.now()),
        );
        _updateFileMessageStatus(tempId, 'sent', realId: realId);
        _showAttachmentPanel.value = false;
      } else {
        _updateFileMessageStatus(tempId, 'error');
        showCustomNotification(context, 'Ошибка отправки');
      }
      return ok;
    } catch (e) {
      _updateFileMessageStatus(tempId, 'error');
      if (mounted) showCustomNotification(context, 'Ошибка: $e');
      return false;
    }
  }

  Future<void> _openAttachmentSheetScheduled() async {
    final when = await _pickScheduleTime();
    if (when == null || !mounted) return;
    await _openAttachmentSheet(scheduledTime: when.millisecondsSinceEpoch);
  }

  bool get _canComposeDesktopAttachments =>
      isDesktopPlatform &&
      _myId != 0 &&
      !_commentsMode &&
      !_previewChat &&
      widget.chatType != 'CHANNEL' &&
      !_selectionMode &&
      !_search.searchMode.value &&
      !_voiceRec.isRecording.value &&
      !_note.isRecording.value;

  bool get _canStageDesktopAttachments =>
      _canComposeDesktopAttachments &&
      !_messageEdit.isEditing &&
      !_preparingDesktopAttachments;

  bool _desktopAttachmentAllowed(DesktopAttachment attachment) =>
      !_encryptionEnabled || attachment.kind == DesktopAttachmentKind.photo;

  Future<void> _stageDesktopFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    final knownPaths = _desktopAttachments
        .map((item) => item.file?.path)
        .toSet();
    final freshPaths = paths.toSet().difference(
      knownPaths.whereType<String>().toSet(),
    );
    if (freshPaths.isEmpty) return;
    final candidates = await DesktopAttachment.fromPaths(
      freshPaths,
      maxItems: DesktopAttachment.limit + 1,
    );
    if (!mounted ||
        !_canStageDesktopAttachments ||
        !identical(ChatScreen._visibleDesktopChat, this)) {
      return;
    }
    final currentPaths = _desktopAttachments
        .map((item) => item.file?.path)
        .toSet();
    final allowed = candidates.where(_desktopAttachmentAllowed).toList();
    final added = allowed
        .where((item) => !currentPaths.contains(item.file?.path))
        .take(DesktopAttachment.limit - _desktopAttachments.length)
        .toList();
    if (added.isNotEmpty) {
      setState(() => _desktopAttachments.addAll(added));
      _messageFocusNode.requestFocus();
    }

    final l10n = AppLocalizations.of(context)!;
    if (candidates.length != allowed.length) {
      showCustomNotification(context, l10n.chatDesktopAttachmentEncrypted);
    } else if (_desktopAttachments.length == DesktopAttachment.limit &&
        allowed.length > added.length) {
      showCustomNotification(
        context,
        l10n.chatDesktopAttachmentLimit(DesktopAttachment.limit),
      );
    } else if (freshPaths.length != candidates.length) {
      showCustomNotification(context, l10n.chatDesktopAttachmentReadFailed);
    }
  }

  void _stageDesktopClipboardImage(Uint8List bytes) {
    if (!_canStageDesktopAttachments ||
        !identical(ChatScreen._visibleDesktopChat, this)) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    if (_desktopAttachments.length >= DesktopAttachment.limit) {
      showCustomNotification(
        context,
        l10n.chatDesktopAttachmentLimit(DesktopAttachment.limit),
      );
      return;
    }
    setState(
      () => _desktopAttachments.add(
        DesktopAttachment.clipboardImage(
          l10n.chatDesktopAttachmentScreenshot,
          bytes,
        ),
      ),
    );
  }

  void _showDesktopClipboardError(PlatformException error) {
    final l10n = AppLocalizations.of(context)!;
    showCustomNotification(
      context,
      error.code == 'image_too_large'
          ? l10n.chatDesktopAttachmentImageTooLarge
          : l10n.chatDesktopAttachmentReadFailed,
    );
  }

  Future<void> _sendDesktopAttachments() async {
    if (!_canStageDesktopAttachments) return;
    _preparingDesktopAttachments = true;
    final selected = List.of(_desktopAttachments);
    final l10n = AppLocalizations.of(context)!;
    Directory? temporary;
    try {
      if (chat?.confirmBeforeSend ?? false) {
        final confirmed = await showConfirmDialog(
          context,
          message: l10n.chatSendConfirmMessage,
          confirmLabel: l10n.chatSendConfirmAction,
        );
        if (!confirmed) return;
      }
      if (!mounted || !_isRouteCurrent) return;
      if (!selected.every(_desktopAttachmentAllowed)) {
        showCustomNotification(context, l10n.chatDesktopAttachmentEncrypted);
        return;
      }

      final prepared =
          <({DesktopAttachment attachment, File file, int size})>[];
      for (final attachment in selected) {
        var file = attachment.file;
        if (file == null) {
          temporary ??= await (await getTemporaryDirectory()).createTemp(
            'komet-clipboard-',
          );
          file = File('${temporary.path}/${prepared.length}.png');
          await file.writeAsBytes(attachment.image!);
        } else if (!await attachment.canRead()) {
          if (mounted) {
            showCustomNotification(
              context,
              l10n.chatDesktopAttachmentReadFailed,
            );
          }
          return;
        }
        prepared.add((
          attachment: attachment,
          file: file,
          size: await file.length(),
        ));
      }
      if (!mounted ||
          !_isRouteCurrent ||
          !_canComposeDesktopAttachments ||
          !listEquals(selected, _desktopAttachments)) {
        return;
      }
      if (!selected.every(_desktopAttachmentAllowed)) {
        showCustomNotification(context, l10n.chatDesktopAttachmentEncrypted);
        return;
      }

      final caption = _draftController.buildContent().text.trim();
      setState(_desktopAttachments.clear);
      _draftController.clear();
      if (DraftStore.instance.get(_myId, widget.chatId) != null) {
        unawaited(DraftStore.instance.clear(_myId, widget.chatId));
      }

      final files = prepared.where(
        (item) => item.attachment.kind == DesktopAttachmentKind.file,
      );
      final media = prepared.where(
        (item) => item.attachment.kind != DesktopAttachmentKind.file,
      );
      final captionOnFile = selected.first.kind == DesktopAttachmentKind.file;
      final uploads = <Future<void>>[
        if (media.isNotEmpty)
          _sendPhotos(
            media
                .map(
                  (item) => PickedPhoto(item: GalleryItem.fromFile(item.file)),
                )
                .toList(),
            captionOnFile ? '' : caption,
            waitForUpload: true,
          ),
        for (final item in files)
          _uploadAsFile(
            source: item.file,
            filename: item.attachment.name,
            size: item.size,
            caption:
                captionOnFile &&
                    identical(item.attachment, selected.first) &&
                    caption.isNotEmpty
                ? caption
                : null,
          ),
      ];
      unawaited(_finishDesktopAttachmentUploads(uploads, temporary));
      temporary = null;
    } on Exception {
      if (mounted) {
        showCustomNotification(context, l10n.chatDesktopAttachmentReadFailed);
      }
    } finally {
      _preparingDesktopAttachments = false;
      await _deleteDesktopTemporaryFiles(temporary);
    }
  }

  Future<void> _finishDesktopAttachmentUploads(
    List<Future<void>> uploads,
    Directory? temporary,
  ) async {
    try {
      await Future.wait(uploads);
    } catch (error, stack) {
      logger.w(
        'Desktop attachment upload failed',
        error: error,
        stackTrace: stack,
      );
      if (mounted) {
        showCustomNotification(
          context,
          AppLocalizations.of(context)!.chatDesktopAttachmentSendFailed,
        );
      }
    } finally {
      await _deleteDesktopTemporaryFiles(temporary);
    }
  }

  Future<void> _deleteDesktopTemporaryFiles(Directory? directory) async {
    if (directory == null) return;
    try {
      await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      logger.w('Desktop attachment cleanup failed', error: error);
    }
  }

  Future<void> _openAttachmentSheet({int? scheduledTime}) async {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final hadKeyboard = keyboard > 0;
    if (hadKeyboard) {
      setState(() => _keyboardReserve = keyboard);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await showAttachmentSheet(
      context,
      title: widget.name,
      onSend: scheduledTime == null
          ? _sendPhotos
          : (picked, caption) =>
                _sendScheduledPhotos(picked, caption, scheduledTime),
      onPickFile: _encryptionEnabled
          ? () => _refuseUnencrypted('Файлы')
          : (scheduledTime == null
                ? _pickAndUploadFile
                : () => _pickAndUploadFile(scheduledTime: scheduledTime)),
      onShareLocation: _encryptionEnabled
          ? () => _refuseUnencrypted('Геолокацию')
          : _shareLocation,
      onCreatePoll: _encryptionEnabled
          ? () => _refuseUnencrypted('Опросы')
          : _createPoll,
      onSendContact: _encryptionEnabled
          ? (_) => _refuseUnencrypted('Контакты')
          : _sendContact,
    );
    if (!mounted || !hadKeyboard) return;
    _messageFocusNode.requestFocus();
    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted) setState(() => _keyboardReserve = 0);
  }

  Future<void> _sendPhotos(
    List<PickedPhoto> picked,
    String caption, {
    bool waitForUpload = false,
  }) async {
    if (_myId == 0) return;
    if (_encryptionEnabled) return _sendEncryptedPhotos(picked, caption);
    final videos = picked.where((ph) => ph.item.isVideo).toList();
    final photos = picked.where((ph) => !ph.item.isVideo).toList();
    if (photos.isEmpty && videos.isEmpty) return;

    for (var i = 0; i < videos.length; i++) {
      final cap = (photos.isEmpty && i == 0) ? caption : '';
      await _sendVideo(videos[i], cap);
    }
    if (photos.isEmpty) return;

    final jobs = <({File file, GalleryItem? item})>[];
    final attachments = <PhotoAttachment>[];
    for (final photo in photos) {
      final edited = photo.editedFile;
      final file =
          edited ?? photo.item.localFile ?? await photo.item.originFile();
      if (file == null) continue;
      final dim = edited != null
          ? await imageFileDimensions(edited)
          : await photo.item.dimensions();
      jobs.add((file: file, item: edited == null ? photo.item : null));
      attachments.add(
        PhotoAttachment(localPath: file.path, width: dim?.$1, height: dim?.$2),
      );
    }
    if (jobs.isEmpty || !mounted) return;

    final tempId = _nextTempId();
    final placeholder = CachedMessage(
      id: tempId,
      accountId: _myId,
      chatId: widget.chatId,
      senderId: _myId,
      text: caption.isEmpty ? null : caption,
      time: DateTime.now().millisecondsSinceEpoch,
      status: 'sending',
      attachments: attachments,
    );

    _appendLiveMessage(placeholder);
    _bumpMessages();
    Haptics.send();
    _scrollToBottom();

    final uploading = UploadService.instance.sendPhotos(
      accountId: _myId,
      chatId: widget.chatId,
      tempId: tempId,
      jobs: jobs,
      caption: caption,
      placeholder: placeholder,
    );
    if (waitForUpload) {
      await uploading;
    } else {
      unawaited(uploading);
    }
  }

  Future<void> _sendVideo(
    PickedPhoto video,
    String caption, {
    int? scheduledTime,
  }) async {
    if (_myId == 0) return;
    final file =
        video.editedFile ??
        video.item.localFile ??
        await video.item.originFile();
    if (file == null || !mounted) return;

    final edited = video.editedFile;
    var durationMs = video.item.duration?.inMilliseconds;
    var dims = await video.item.dimensions();
    Uint8List? thumbBytes;
    if (edited != null) {
      final info = await VideoTranscoder.probe(edited.path);
      if (info != null) {
        if (info.durationMs > 0) durationMs = info.durationMs;
        if (info.width > 0 && info.height > 0) dims = (info.width, info.height);
      }
      final frames = await VideoTranscoder.frames(edited.path, const [
        0,
      ], size: 512);
      if (frames.isNotEmpty) thumbBytes = frames.first;
    }
    if (durationMs == null && DesktopVideoProbe.supported) {
      durationMs = (await DesktopVideoProbe.duration(
        file.path,
      ))?.inMilliseconds;
    }
    if (thumbBytes == null) {
      try {
        thumbBytes = await video.item.thumbnail(512);
      } catch (_) {}
    }
    if (!mounted) return;
    final thumbData = thumbBytes == null || thumbBytes.isEmpty
        ? null
        : 'data:image/jpeg;base64,${base64Encode(thumbBytes)}';

    final tempId = _nextTempId();
    CachedMessage? placeholder;

    if (scheduledTime != null) {
      showCustomNotification(context, 'Загрузка…');
    } else {
      placeholder = CachedMessage(
        id: tempId,
        accountId: _myId,
        chatId: widget.chatId,
        senderId: _myId,
        text: caption.isEmpty ? null : caption,
        time: DateTime.now().millisecondsSinceEpoch,
        status: 'sending',
        attachments: [
          VideoAttachment(
            duration: durationMs,
            localPath: file.path,
            previewData: thumbData,
            width: dims?.$1,
            height: dims?.$2,
          ),
        ],
      );
      _appendLiveMessage(placeholder);
      _bumpMessages();
      Haptics.send();
      _scrollToBottom();
    }

    unawaited(
      UploadService.instance.sendVideo(
        accountId: _myId,
        chatId: widget.chatId,
        tempId: tempId,
        file: file,
        caption: caption,
        placeholder: placeholder,
        scheduledTime: scheduledTime,
      ),
    );
  }

  void _onUploadEvent(UploadJobEvent event) {
    if (!mounted || event.chatId != widget.chatId) return;
    _syncUploadStatus();
    if (event is UploadJobDone) {
      if (event.scheduled) {
        Haptics.send();
        _markHasScheduled();
        final at = event.scheduledTime;
        showCustomNotification(
          context,
          at == null
              ? 'Запланировано'
              : 'Запланировано на '
                    '${formatDateTimeWords(DateTime.fromMillisecondsSinceEpoch(at))}',
        );
        return;
      }
      final real = event.message;
      if (real == null) return;
      _settleOutgoing(event.tempId, real);
    } else if (event is UploadJobFailed) {
      if (event.scheduled) {
        Haptics.error();
        showCustomNotification(context, 'Не удалось запланировать');
        return;
      }
      if (_chatController.resolveOutgoingId(event.tempId) != event.tempId) {
        return;
      }
      _failPhotoMessage(event.tempId);
      final text = _uploadFailureText(event.kind, event.reason);
      if (text != null) showCustomNotification(context, text);
    }
  }

  String? _uploadFailureText(UploadKind kind, String reason) {
    final detail = switch (reason) {
      'no_upload_url' => 'сервер не выдал ссылку',
      'upload_failed' => 'загрузка отклонена',
      'send_failed' => 'сервер не принял сообщение',
      _ => reason,
    };
    return switch (kind) {
      UploadKind.file => 'Ошибка: $reason',
      UploadKind.videoNote => 'Кружок не отправлен: $detail',
      UploadKind.voice => 'Голосовое не отправлено: $detail',
      UploadKind.photo || UploadKind.video => null,
    };
  }

  void _syncUploadStatus() {
    final job = UploadService.instance.activeFileJob(widget.chatId);
    if (job?.id == _uploadStatusJobId) return;
    _detachUploadStatus();
    if (job == null) {
      _uploadStatus.value = const UploadStatus();
      return;
    }
    _uploadStatusJobId = job.id;
    _uploadStatusBytes = job.bytes;
    job.bytes.addListener(_onUploadBytes);
    _onUploadBytes();
  }

  void _onUploadBytes() {
    final bytes = _uploadStatusBytes?.value;
    if (bytes == null) return;
    _uploadStatus.value = UploadStatus(
      active: true,
      sent: bytes.sent,
      total: bytes.total,
    );
  }

  void _detachUploadStatus() {
    _uploadStatusBytes?.removeListener(_onUploadBytes);
    _uploadStatusBytes = null;
    _uploadStatusJobId = null;
  }

  void _mergePendingMedia() {
    _syncUploadStatus();
    final service = UploadService.instance;
    var changed = false;

    for (var i = _messages.length - 1; i >= 0; i--) {
      final msg = _messages[i];
      if (!isSendingStatus(msg.status)) continue;
      final done = service.completedFor(msg.id);
      if (done != null) {
        if (done.id != msg.id && _messages.any((m) => m.id == done.id)) {
          _messages.removeAt(i);
        } else {
          _messages[i] = done;
        }
        changed = true;
        continue;
      }
      if (service.didFail(msg.id)) {
        _messages[i] = msg.copyWith(status: 'error');
        changed = true;
      }
    }

    for (final msg in service.pendingFor(widget.chatId)) {
      if (_messages.any(
        (m) => m.id == msg.id || m.acknowledgedTempId == msg.id,
      )) {
        continue;
      }
      _messages.add(msg);
      changed = true;
    }

    if (changed) _bumpMessages();
  }

  Future<void> _sendScheduledPhotos(
    List<PickedPhoto> picked,
    String caption,
    int scheduledTime,
  ) async {
    if (_myId == 0) return;
    final videos = picked.where((ph) => ph.item.isVideo).toList();
    final photos = picked.where((ph) => !ph.item.isVideo).toList();
    if (photos.isEmpty && videos.isEmpty) return;

    for (var i = 0; i < videos.length; i++) {
      final cap = (photos.isEmpty && i == 0) ? caption : '';
      await _sendVideo(videos[i], cap, scheduledTime: scheduledTime);
    }
    if (photos.isEmpty) return;

    final jobs = <({File file, GalleryItem? item})>[];
    for (final photo in photos) {
      final edited = photo.editedFile;
      final file =
          edited ?? photo.item.localFile ?? await photo.item.originFile();
      if (file != null) {
        jobs.add((file: file, item: edited == null ? photo.item : null));
      }
    }
    if (jobs.isEmpty || !mounted) return;

    showCustomNotification(context, 'Загрузка…');
    unawaited(
      UploadService.instance.sendPhotos(
        accountId: _myId,
        chatId: widget.chatId,
        tempId: _nextTempId(),
        jobs: jobs,
        caption: caption,
        scheduledTime: scheduledTime,
      ),
    );
  }

  Future<void> _sendAttachMessage(
    List<MessageAttachment> optimistic,
    Future<Map<String, dynamic>?> Function(String tempId) send,
  ) async {
    if (_myId == 0) return;
    final tempId = _nextTempId();
    final now = DateTime.now().millisecondsSinceEpoch;

    final tempMessage = CachedMessage(
      id: tempId,
      accountId: _myId,
      chatId: widget.chatId,
      senderId: _myId,
      time: now,
      status: 'sending',
      attachments: optimistic,
    );
    _appendLiveMessage(tempMessage);
    _bumpMessages();
    Haptics.send();
    _scrollToBottom();

    try {
      final serverMsg = await send(tempId);
      if (!mounted) return;
      final idx = _messages.indexWhere((m) => m.id == tempId);
      if (idx == -1) return;
      if (serverMsg == null) {
        _updateFileMessageStatus(tempId, 'error');
        showCustomNotification(context, 'Ошибка отправки');
        return;
      }
      final real = CachedMessage.fromPushPayload(_myId, widget.chatId, {
        'sender': _myId,
        'cid': OutgoingId.cid(tempId),
        ...serverMsg,
      });
      _settleOutgoing(tempId, real);
      unawaited(_persistOutgoing(real));
    } catch (e) {
      if (!mounted || !_messages.any((m) => m.id == tempId)) return;
      _updateFileMessageStatus(tempId, 'error');
      showCustomNotification(context, 'Ошибка: $e');
    }
  }

  void _closeDesktopInsertPanel() {
    final panel = DesktopChatPanel.of(context);
    if (panel?.current == ChatPanelKind.insert) panel!.pane.close();
  }

  void _toggleStickerPanel() {
    final panel = DesktopChatPanel.of(context);
    if (panel != null) {
      _stickers.hide();
      panel.toggle(
        _myId,
        ChatPanelKind.insert,
        (_) => DesktopInsertPanel(
          onEmojiTap: (emoji) {
            _insertAnimoji(emoji);
            _messageFocusNode.requestFocus();
          },
          onStickerTap: _sendSticker,
        ),
      );
      return;
    }
    if (_stickers.showPanel.value) {
      _stickers.hide();
      if (_keyboardBeforeStickers) _messageFocusNode.requestFocus();
      return;
    }
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    _keyboardBeforeStickers = keyboard > 120 || _messageFocusNode.hasFocus;
    if (keyboard > 120) _stickers.setBaseHeight(keyboard);
    FocusManager.instance.primaryFocus?.unfocus();
    _stickers.showPanel.value = true;
  }

  Future<void> _sendSticker(StickerItem sticker) async {
    await _sendAttachMessage(
      [
        StickerAttachment(
          stickerId: sticker.id.toString(),
          baseUrl: sticker.url,
          lottieUrl: sticker.lottieUrl,
          width: sticker.width,
          height: sticker.height,
        ),
      ],
      (tempId) => messagesModule.sendStickerMessage(
        widget.chatId,
        sticker.id,
        tempId: tempId,
      ),
    );
  }

  void _insertAnimoji(Animoji animoji) {
    _messageController.insertAnimoji(animoji);
    unawaited(animojiModule.noteUsed(animoji));
    Haptics.selection();
  }

  Future<void> _shareLocation() async {
    final position = await _resolveCurrentPosition();
    if (position == null || !mounted) return;
    final lat = position.latitude;
    final lon = position.longitude;
    await _sendAttachMessage(
      [LocationAttachment(latitude: lat, longitude: lon, zoom: 15)],
      (tempId) => messagesModule.sendLocationMessage(
        widget.chatId,
        lat,
        lon,
        tempId: tempId,
      ),
    );
  }

  Future<Position?> _resolveCurrentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) showCustomNotification(context, 'Включите геолокацию');
        return null;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted)
          showCustomNotification(context, 'Нет доступа к геолокации');
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
    } catch (e) {
      if (mounted)
        showCustomNotification(context, 'Не удалось получить геопозицию');
      return null;
    }
  }

  Future<void> _sendContact(CachedContact contact) async {
    final last = contact.lastName;
    final fullName = (last != null && last.isNotEmpty)
        ? '${contact.firstName} $last'
        : contact.firstName;
    await _sendAttachMessage(
      [
        ContactAttachment(
          contactId: contact.id,
          firstName: contact.firstName,
          lastName: last,
          name: fullName,
          photoUrl: contact.baseUrl,
        ),
      ],
      (tempId) => messagesModule.sendContactMessage(
        widget.chatId,
        contact.id,
        tempId: tempId,
      ),
    );
  }

  Future<void> _createPoll() async {
    final draft = await showCreatePollSheet(context);
    if (draft == null || !mounted) return;
    await _sendAttachMessage(
      [PollAttachment(pollId: 0, title: draft.title)],
      (tempId) => messagesModule.sendPollMessage(
        widget.chatId,
        draft.title,
        draft.answers,
        tempId: tempId,
        multiple: draft.multiple,
        anonymous: draft.anonymous,
      ),
    );
  }

  void _failPhotoMessage(String tempId) {
    final idx = _messages.indexWhere((m) => m.id == tempId);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(status: 'error');
      _bumpMessages();
    }
    Haptics.error();
  }

  void _refuseUnencrypted(String what) {
    if (!mounted) return;
    _showAttachmentPanel.value = false;
    showCustomNotification(context, '$what пока нельзя зашифровать');
  }

  Future<void> _sendEncryptedPhotos(
    List<PickedPhoto> picked,
    String caption,
  ) async {
    final photos = picked.where((ph) => !ph.item.isVideo).toList();
    if (photos.length != picked.length && mounted) {
      showCustomNotification(context, 'Видео пока нельзя зашифровать');
    }
    if (photos.isEmpty) return;

    for (final photo in photos) {
      final source =
          photo.editedFile ??
          photo.item.localFile ??
          await photo.item.originFile();
      if (source == null || !mounted) continue;

      _showAttachmentPanel.value = false;
      _uploadStatus.value = const UploadStatus(active: true);
      final stamp = DateTime.now().microsecondsSinceEpoch.toString();
      final prepared = await prepareEncryptedPhoto(
        accountId: _myId,
        chatId: widget.chatId,
        source: source,
        stamp: stamp,
      );
      if (!mounted) return;
      if (!prepared.isOk) {
        _uploadStatus.value = const UploadStatus();
        showCustomNotification(
          context,
          prepared.failure == CryptoFailure.noKey
              ? 'Не задан ключ шифрования'
              : 'Не удалось зашифровать фото',
        );
        return;
      }

      final encrypted = prepared.file!;
      await _uploadAsFile(
        source: encrypted,
        filename: 'photo_$stamp$kEncryptedPhotoExtension',
        size: await encrypted.length(),
      );
      if (!mounted) return;
    }

    if (caption.isNotEmpty) {
      final wire = await _encryptOutgoing(caption);
      if (wire != null && mounted) {
        await messagesModule.sendMessage(_myId, widget.chatId, wire);
      }
    }
  }

  Future<void> _pickAndUploadFile({int? scheduledTime}) async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    if (picked.path == null) return;
    await _uploadAsFile(
      source: File(picked.path!),
      filename: picked.name,
      size: picked.size,
      scheduledTime: scheduledTime,
    );
  }

  Future<void> _uploadAsFile({
    required File source,
    required String filename,
    required int size,
    String? caption,
    int? scheduledTime,
  }) async {
    if (_myId == 0) return;

    _showAttachmentPanel.value = false;

    final placeholder = scheduledTime != null
        ? null
        : _addOptimisticMediaMessage(
            FileAttachment(name: filename, size: size),
            caption: caption,
          );

    final sending = UploadService.instance.sendFile(
      accountId: _myId,
      chatId: widget.chatId,
      tempId: placeholder?.id ?? _nextTempId(),
      source: source,
      filename: filename,
      size: size,
      caption: caption,
      placeholder: placeholder,
      scheduledTime: scheduledTime,
    );
    _syncUploadStatus();
    await sending;
  }
}

class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final bool isMe;
  final VoidCallback onReply;

  const _SwipeToReply({
    required this.child,
    required this.isMe,
    required this.onReply,
  });

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const double _maxDrag = 72.0;
  static const double _triggerThreshold = 56.0;

  late final AnimationController _springBack;
  double _dragX = 0.0;
  double _springFrom = 0.0;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _springBack =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          final t = Curves.easeOut.transform(_springBack.value);
          setState(() => _dragX = _springFrom * (1 - t));
        });
  }

  @override
  void dispose() {
    _springBack.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (_springBack.isAnimating) _springBack.stop();
    var next = _dragX + d.delta.dx;
    if (next > 0) next = 0;
    if (next < -_maxDrag) next = -_maxDrag;
    final wasTriggered = _triggered;
    _triggered = next <= -_triggerThreshold;
    if (_triggered && !wasTriggered) Haptics.medium();
    setState(() => _dragX = next);
  }

  void _onDragEnd(DragEndDetails d) {
    if (_triggered) widget.onReply();
    _settle();
  }

  void _onDragCancel() => _settle();

  void _settle() {
    _triggered = false;
    _springFrom = _dragX;
    _springBack.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final progress = (-_dragX / _triggerThreshold).clamp(0.0, 1.0);
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        LeftwardDragRecognizer:
            GestureRecognizerFactoryWithHandlers<LeftwardDragRecognizer>(
              () => LeftwardDragRecognizer(debugOwner: this),
              (instance) {
                instance
                  ..acceptPointer = allowsMessageSwipe
                  ..onUpdate = _onDragUpdate
                  ..onEnd = _onDragEnd
                  ..onCancel = _onDragCancel;
              },
            ),
      },
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Positioned(
            right: 16,
            child: Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: 0.6 + 0.4 * progress,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Symbols.reply, size: 20, color: cs.primary),
                ),
              ),
            ),
          ),
          Transform.translate(offset: Offset(_dragX, 0), child: widget.child),
        ],
      ),
    );
  }
}

class _PinnedMessageBanner extends StatelessWidget {
  final String? text;
  final bool isPreview;
  final VoidCallback onTap;
  final VoidCallback? onUnpin;
  final bool floating;
  final bool frosted;
  final bool liquid;
  final BorderRadius? borderRadius;
  final BackdropKey? backdropKey;

  const _PinnedMessageBanner({
    required this.text,
    required this.isPreview,
    required this.onTap,
    this.onUnpin,
    this.floating = false,
    this.borderRadius,
    this.frosted = false,
    this.liquid = false,
    this.backdropKey,
  });

  BorderRadius get _radius => borderRadius ?? BorderRadius.circular(16);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = Material(
      color: frosted
          ? AppFrost.glassTint(cs)
          : floating
          ? cs.surfaceContainerHigh.withValues(alpha: 0.92)
          : cs.surfaceContainerHigh,
      borderRadius: floating ? _radius : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 34,
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.pinnedMessageTitle,
                      style: TextStyle(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _PinnedMessageText(
                      text: text,
                      isPreview: isPreview,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              if (onUnpin != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(Symbols.close, color: cs.onSurfaceVariant),
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  onPressed: onUnpin,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final bottomBorder = Border(bottom: AppFrost.hairline(cs));

    if (frosted) {
      return GlassSurface(
        liquid: liquid,
        borderRadius: floating ? BorderRadius.circular(16) : BorderRadius.zero,
        frostTint: Colors.transparent,
        border: floating ? null : bottomBorder,
        backdropKey: backdropKey,
        child: content,
      );
    }

    if (!floating) {
      return DecoratedBox(
        decoration: BoxDecoration(border: bottomBorder),
        child: content,
      );
    }
    return content;
  }
}

class _PinnedMessageText extends StatefulWidget {
  final String? text;
  final bool isPreview;
  final Color color;

  const _PinnedMessageText({
    required this.text,
    required this.isPreview,
    required this.color,
  });

  @override
  State<_PinnedMessageText> createState() => _PinnedMessageTextState();
}

class _PinnedMessageTextState extends State<_PinnedMessageText> {
  late String? _primaryText;
  late bool _primaryIsPreview;
  late String? _secondaryText;
  late bool _secondaryIsPreview;
  bool _showSecondary = false;

  @override
  void initState() {
    super.initState();
    _primaryText = widget.text;
    _primaryIsPreview = widget.isPreview;
    _secondaryText = widget.text;
    _secondaryIsPreview = widget.isPreview;
  }

  @override
  void didUpdateWidget(covariant _PinnedMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text &&
        widget.isPreview == oldWidget.isPreview) {
      return;
    }
    if (_showSecondary) {
      _primaryText = widget.text;
      _primaryIsPreview = widget.isPreview;
    } else {
      _secondaryText = widget.text;
      _secondaryIsPreview = widget.isPreview;
    }
    _showSecondary = !_showSecondary;
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedTextSwap(
        showAlternate: _showSecondary,
        alternate: _buildText(context, _secondaryText, _secondaryIsPreview),
        child: _buildText(context, _primaryText, _primaryIsPreview),
      ),
    );
  }

  Widget _buildText(BuildContext context, String? text, bool isPreview) {
    final label = text == null || text.isEmpty
        ? AppLocalizations.of(context)!.msgActionsNoText
        : text;
    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: widget.color,
        fontSize: 14,
        fontStyle: isPreview ? FontStyle.italic : null,
      ),
    );
  }
}

class _SelectableMessageRow extends StatefulWidget {
  final Widget child;
  final CachedMessage message;
  final bool isMe;
  final ValueListenable<Set<String>> selectedIds;
  final ValueListenable<MessageTextSelectionRequest?> textSelection;
  final Animation<double> selectionAnim;
  final bool Function() isSelectionActive;
  final VoidCallback onToggleSelection;
  final VoidCallback onEnterSelection;
  final void Function(
    Offset globalPosition,
    MessageTextSelectionGranularity granularity,
    RenderSelectableTextHitArea? area,
  )
  onStartTextSelection;
  final ValueChanged<MessageTextSelectionDrag> onDragTextSelection;
  final VoidCallback onExitTextSelection;
  final bool Function() isDesktopTextSelectionActive;
  final MessageTextSelectionController textSelectionController;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final bool allowCopy;
  final VoidCallback? onMarkUnread;
  final VoidCallback? onPin;
  final bool Function() isPinned;
  final Future<List<MessageReader>> Function()? loadReadBy;
  final void Function(int userId)? onReaderTap;
  final Future<List<({int id, String title})>> Function()? loadReportReasons;
  final Future<bool> Function(int reasonId)? onReport;
  final void Function(String emoji)? onReact;
  final ChatReactionSettings reactionSettings;
  final ValueListenable<Map<String, dynamic>?>? reactions;
  final String sourceName;

  const _SelectableMessageRow({
    required this.sourceName,
    required this.child,
    required this.message,
    required this.isMe,
    required this.selectedIds,
    required this.textSelection,
    required this.selectionAnim,
    required this.isSelectionActive,
    required this.onToggleSelection,
    required this.onEnterSelection,
    required this.onStartTextSelection,
    required this.onDragTextSelection,
    required this.onExitTextSelection,
    required this.isDesktopTextSelectionActive,
    required this.textSelectionController,
    required this.onDelete,
    this.onEdit,
    this.onReply,
    this.onForward,
    this.allowCopy = true,
    this.onMarkUnread,
    this.onPin,
    required this.isPinned,
    this.loadReadBy,
    this.onReaderTap,
    this.loadReportReasons,
    this.onReport,
    this.onReact,
    required this.reactionSettings,
    this.reactions,
  });

  @override
  State<_SelectableMessageRow> createState() => _SelectableMessageRowState();
}

class _SelectableMessageRowState extends State<_SelectableMessageRow> {
  static const double _gutterWidth = 40;

  final GlobalKey _boundaryKey = GlobalKey();
  Offset? _lastTapDown;
  bool _tapOnDesktopText = false;
  Timer? _openTimer;

  bool _isPinnedNow() => widget.isPinned();

  @override
  void dispose() {
    _openTimer?.cancel();
    super.dispose();
  }

  void _openMenu({
    required MessageActionsInteraction interaction,
    Offset? tapPoint,
  }) {
    final ctx = _boundaryKey.currentContext;
    if (ctx == null) return;
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) return;

    final rect = globalBoxRect(renderObject);
    final isClick = interaction == MessageActionsInteraction.click;
    final textSelection = isClick && widget.isDesktopTextSelectionActive()
        ? widget.textSelectionController
        : null;
    if (isClick && textSelection == null) widget.onExitTextSelection();
    final selectedText = textSelection?.selectedText;

    ui.Image? snapshot;
    if (interaction == MessageActionsInteraction.tap) {
      final dpr = math.min(MediaQuery.devicePixelRatioOf(ctx), 2.0);
      try {
        snapshot = renderObject.toImageSync(pixelRatio: dpr);
      } catch (_) {}
      Haptics.tap();
    }

    final controller = MessageActionsController();
    final settings = widget.reactionSettings;
    final onReact = widget.onReact;
    final selectedReaction = widget.reactions?.value?['yourReaction']
        ?.toString();
    final available = onReact == null
        ? const <ReactionEmoji>[]
        : _reactionEmojis(settings, selectedReaction);
    final message = widget.message;
    final attachments =
        message.forwardedAttachment?.originalAttachments ?? message.attachments;
    final file = isDesktopPlatform && widget.allowCopy
        ? attachments?.whereType<FileAttachment>().firstOrNull
        : null;
    showMessageActions(
      context: ctx,
      onFileAction: file == null || file.fileId == null
          ? null
          : (action) {
              if (!mounted) return;
              final actions = MessageFileActions(message, file, widget.sourceName);
              actions.run(context, action);
            },
      snapshot: snapshot,
      originRect: rect,
      tapPoint: tapPoint ?? rect.center,
      isMe: widget.isMe,
      messageText: widget.message.text,
      copyText: selectedText ?? widget.message.selectableText,
      controller: controller,
      style: AppMessageActionsStyle.current.value,
      interaction: interaction,
      editHistory: widget.message.editHistory,
      loadReadBy: widget.loadReadBy,
      onReaderTap: widget.onReaderTap,
      loadReportReasons: widget.loadReportReasons,
      onReport: widget.onReport,
      onDelete: widget.onDelete,
      onEdit: widget.onEdit,
      onReply: widget.onReply,
      onForward: widget.onForward,
      allowCopy: widget.allowCopy,
      onSelectAllText: selectedText == null ? null : textSelection?.selectAll,
      onSelectMessage: isClick ? null : widget.onEnterSelection,
      tapRegionGroup: textSelection,
      onMarkUnread: widget.onMarkUnread,
      onPin: widget.onPin,
      isPinned: _isPinnedNow(),
      onReact: onReact,
      selectedReaction: selectedReaction,
      quickReactions: _quickReactionEmojis(available, selectedReaction),
      reactionEmojis: available,
      loadReactionEmojis: onReact == null
          ? null
          : () async {
              await animojiModule.ensureLoaded();
              return _reactionEmojis(settings, selectedReaction);
            },
      onDispose: controller.dispose,
    );
  }

  List<ReactionEmoji> _quickReactionEmojis(
    List<ReactionEmoji> available,
    String? selected,
  ) {
    const limit = 6;
    if (available.length <= limit) return available;
    final quick = available.sublist(0, limit);
    if (selected == null) return quick;
    final normalized = EmojiKeywordIndex.normalize(selected);
    final index = available.indexWhere(
      (reaction) => EmojiKeywordIndex.normalize(reaction.emoji) == normalized,
    );
    if (index >= limit) quick[limit - 1] = available[index];
    return quick;
  }

  List<ReactionEmoji> _reactionEmojis(
    ChatReactionSettings settings,
    String? selected,
  ) => ReactionEmoji.available(
    animojis: animojiModule.animojis,
    fallback: [...AnimojiModule.fallbackReactions, ?selected],
    settings: settings,
  );

  void _onSecondaryTapDown(TapDownDetails details) =>
      _openDesktopMenu(details.globalPosition);

  void _openDesktopMenu(Offset position) {
    _openTimer?.cancel();
    _openMenu(tapPoint: position, interaction: MessageActionsInteraction.click);
  }

  void _handleTap() {
    if (_tapOnDesktopText) {
      _tapOnDesktopText = false;
      return;
    }
    if (widget.isSelectionActive()) {
      widget.onToggleSelection();
      return;
    }
    final react = widget.onReact;
    if (react != null &&
        widget.reactionSettings.allows('❤️') &&
        (_openTimer?.isActive ?? false)) {
      _openTimer?.cancel();
      _openTimer = null;
      Haptics.tap();
      react('❤️');
      return;
    }
    _openTimer?.cancel();
    _openTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted && !widget.isSelectionActive()) {
        _openMenu(
          interaction: MessageActionsInteraction.tap,
          tapPoint: _lastTapDown,
        );
      }
    });
  }

  bool _textSelectionPress = false;

  void _handleLongPressMove(Offset globalPosition) {
    if (!_textSelectionPress) return;
    widget.onDragTextSelection((position: globalPosition, active: true));
  }

  void _handleLongPressEnd() {
    if (!_textSelectionPress) return;
    _textSelectionPress = false;
    widget.onDragTextSelection((position: null, active: false));
  }

  void _handleLongPressStart(Offset globalPosition) {
    _textSelectionPress = false;
    if (!widget.isSelectionActive()) {
      _openTimer?.cancel();
      _openMenu(
        interaction: MessageActionsInteraction.tap,
        tapPoint: globalPosition,
      );
      return;
    }
    final selected = widget.selectedIds.value.contains(widget.message.id);
    final hasText = widget.message.selectableText != null;
    if (selected && hasText && !widget.message.isControl) {
      _textSelectionPress = true;
      widget.onStartTextSelection(
        globalPosition,
        MessageTextSelectionGranularity.word,
        null,
      );
    } else {
      widget.onToggleSelection();
    }
  }

  Widget _buildCheckCircle(bool selected, ColorScheme cs) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? cs.primary : Colors.transparent,
        border: Border.all(
          color: selected ? cs.primary : cs.mutedText,
          width: 2,
        ),
      ),
      child: selected
          ? Icon(Symbols.check, size: 16, weight: 700, color: cs.onPrimary)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.message.isControl) return widget.child;
    final cs = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: widget.selectionAnim,
      builder: (context, _) {
        final t = Curves.easeOut.transform(
          widget.selectionAnim.value.clamp(0.0, 1.0),
        );
        return ValueListenableBuilder<Set<String>>(
          valueListenable: widget.selectedIds,
          builder: (context, selected, _) {
            final isSelected = selected.contains(widget.message.id);
            final active = selected.isNotEmpty;

            final pressable = GestureDetector(
              behavior: HitTestBehavior.opaque,
              supportedDevices: const {
                ui.PointerDeviceKind.touch,
                ui.PointerDeviceKind.stylus,
                ui.PointerDeviceKind.invertedStylus,
              },
              onLongPressStart: (d) => _handleLongPressStart(d.globalPosition),
              onLongPressMoveUpdate: (d) =>
                  _handleLongPressMove(d.globalPosition),
              onLongPressEnd: (_) => _handleLongPressEnd(),
              onLongPressCancel: _handleLongPressEnd,
              child: ColoredBox(
                color: isSelected
                    ? cs.primary.withValues(alpha: 0.10)
                    : Colors.transparent,
                child: Stack(
                  children: [
                    RepaintBoundary(
                      key: _boundaryKey,
                      child: IgnorePointer(
                        ignoring: active,
                        child: Padding(
                          padding: EdgeInsets.only(left: _gutterWidth * t),
                          child: isDesktopPlatform
                              ? MessageActionScope(
                                  selection: widget.textSelection,
                                  onReply: widget.onReply,
                                  onReact:
                                      widget.onReact != null &&
                                          widget.reactionSettings.allows('❤️')
                                      ? () => widget.onReact!('❤️')
                                      : null,
                                  onMenu: _openDesktopMenu,
                                  child: widget.child,
                                )
                              : widget.child,
                        ),
                      ),
                    ),
                    if (t > 0)
                      Positioned(
                        left: 8,
                        bottom: 10,
                        child: Opacity(
                          opacity: t,
                          child: _buildCheckCircle(isSelected, cs),
                        ),
                      ),
                  ],
                ),
              ),
            );
            return DesktopMessageTextGesture(
              enabled: () => !widget.isSelectionActive(),
              onStart: (event, area, granularity) {
                _openTimer?.cancel();
                _openTimer = null;
                widget.onStartTextSelection(event.position, granularity, area);
              },
              onUpdate: widget.onDragTextSelection,
              onTextTap: widget.onExitTextSelection,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  _lastTapDown = details.globalPosition;
                  _tapOnDesktopText =
                      isDesktopMessagePointer(details.kind) &&
                      selectableMessageTextAt(
                        details.globalPosition,
                        View.of(context).viewId,
                      ) != null;
                  if (_tapOnDesktopText) {
                    _openTimer?.cancel();
                    _openTimer = null;
                  }
                },
                onTap: _handleTap,
                onTapCancel: () => _tapOnDesktopText = false,
                onSecondaryTapDown: active ? null : _onSecondaryTapDown,
                child: pressable,
              ),
            );
          },
        );
      },
    );
  }
}

class _DeletingMessageAnimation extends StatefulWidget {
  final Widget child;
  final VoidCallback onComplete;

  const _DeletingMessageAnimation({
    super.key,
    required this.child,
    required this.onComplete,
  });

  @override
  State<_DeletingMessageAnimation> createState() =>
      _DeletingMessageAnimationState();
}

class _DeletingMessageAnimationState extends State<_DeletingMessageAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<double> _collapse;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _opacity = Tween<double>(
      begin: 1,
      end: 0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.6)));
    _scale = Tween<double>(
      begin: 1,
      end: 0.82,
    ).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.6)));
    _collapse = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.35, 1.0, curve: Curves.easeInOut),
      ),
    );
    _ctrl.forward().whenComplete(() {
      if (_fired) return;
      _fired = true;
      widget.onComplete();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _collapse,
      axisAlignment: 0.0,
      child: FadeTransition(
        opacity: _opacity,
        child: ScaleTransition(
          scale: _scale,
          alignment: Alignment.center,
          child: widget.child,
        ),
      ),
    );
  }
}

class _ChatMessageList extends StatefulWidget {
  final _ChatScreenState host;
  const _ChatMessageList(this.host, {super.key});

  @override
  State<_ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<_ChatMessageList> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: widget.host._messagesRev,
      builder: (context, _, _) => widget.host._buildMessagesListContent(),
    );
  }
}
