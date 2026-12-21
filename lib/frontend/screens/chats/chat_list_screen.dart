import 'dart:async';
import 'package:flutter/material.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'chat_screen.dart';
import 'chat_navigation.dart';
import 'chat/chat_list_order.dart';
import 'search_screen.dart';
import 'create_channel_flow.dart';
import 'create_group_flow.dart';
import 'folder_action_sheet.dart';
import 'desktop_folder_rail.dart';
import '../../widgets/confirm_dialog.dart';
import '../../../core/config/desktop_folders.dart';
import 'folder_edit_sheet.dart';
import '../contacts/add_contact_sheet.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/adaptive_panes.dart';
import '../../widgets/chat_menu_overlay.dart';
import '../../../core/crypto/message_decryption_cache.dart';
import '../../widgets/decrypted_text.dart';
import '../../widgets/desktop_app_tabs.dart';
import '../../widgets/desktop_settings_pane.dart';
import '../../widgets/desktop_shortcuts.dart';
import '../../widgets/desktop_zoom.dart';
import '../../widgets/encryption_lock_badge.dart';
import '../../widgets/online_dot.dart';
import '../../widgets/custom_notification.dart';
import '../../widgets/glossy_pill.dart';
import '../../widgets/sheet_helpers.dart';
import '../../widgets/swipe_route.dart';
import '../../widgets/sliding_pill_nav.dart';
import '../../widgets/springy_tap.dart';
import '../../widgets/informer_banner_tile.dart';
import '../../../backend/modules/share_sender.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/format.dart';
import '../../../models/shared_payload.dart';
import '../../widgets/rich_message_controller.dart';
import 'share_composer_bar.dart';
import '../../../core/utils/download_history.dart';
import '../../../core/utils/link_opener.dart';
import '../../../core/utils/text_format.dart';
import '../../../core/utils/update_checker.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/chat_preview_media.dart';
import '../../../models/informer_banner.dart';

import '../calls/calls_tab.dart';
import '../contacts/contacts_tab.dart';
import '../profile/settings_tab.dart';
import '../auth/login_screen.dart';
import '../digital_id/digital_id_web_screen.dart';
import '../../widgets/account_switcher_overlay.dart';
import 'chat/view/chat_list_shimmer.dart';
import 'chat/view/chat_list_tile.dart';
import 'chat/view/chat_preview_line.dart';
import '../../widgets/connection_status.dart';
import '../../../backend/api.dart';
import '../../../core/protocol/opcode_map.dart';
import '../../../core/protocol/packet.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/config/app_animations.dart';
import '../../../core/config/app_appearance.dart';
import '../../../core/config/app_frost.dart';
import '../../../core/config/app_spectrum_background.dart';
import '../../../core/config/app_nav_pill_style.dart';
import '../../../core/cache/info_cache.dart';
import '../../../core/config/app_visual_style.dart';
import '../../../core/config/telegram_typography.dart';
import '../../../core/config/app_stories.dart';
import '../../../core/config/app_colors.dart';
import '../../../core/config/komet_settings.dart';
import '../../../core/cache/message_session_cache.dart';
import '../../../backend/models/chat_folder.dart';
import '../../../backend/modules/account.dart';
import '../../../backend/modules/chats.dart';
import '../../../backend/modules/cloud_storage.dart';
import '../../../backend/modules/contacts.dart';
import '../../../backend/modules/folders.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/draft_store.dart';
import '../../../core/storage/archived_chats_store.dart';
import '../../../core/storage/chat_encryption_store.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/storage/chat_activity_store.dart';
import '../../../main.dart'
    show
        accountModule,
        animojiModule,
        api,
        appRouteObserver,
        bannersModule,
        messagesModule,
        storiesModule;
import '../../widgets/attachment/attachment_sheet.dart';
import '../../widgets/spectrum_background.dart';
import '../../widgets/spectrum_tint.dart';
import '../../widgets/update_dialog.dart';
import '../stories/story_composer_screen.dart';
import '../stories/story_owner_info.dart';
import '../../../backend/modules/webapp.dart';
import '../../../models/story.dart';
import '../webapp/open_mini_app.dart';
import '../stories/story_ring.dart';
import '../../widgets/attachment/bubbles/bubble_context.dart';
import '../../widgets/sending_clock_icon.dart';
import '../stories/story_viewer_screen.dart';
import '../downloads_screen.dart';
import '../../widgets/komet_avatar.dart';
import '../../widgets/media_playback_pill.dart';
import '../../../core/config/app_fonts.dart';

const String _savedWelcomeKey = 'welcome.saved.dialog.message';

class _StoriesScrollPhysics extends BouncingScrollPhysics {
  final bool Function() blockPositive;
  final bool Function() allowPullOverscrollTop;

  const _StoriesScrollPhysics({
    required this.blockPositive,
    required this.allowPullOverscrollTop,
    super.parent,
  });

  @override
  _StoriesScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _StoriesScrollPhysics(
      blockPositive: blockPositive,
      allowPullOverscrollTop: allowPullOverscrollTop,
      parent: buildParent(ancestor),
    );
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (blockPositive() && value > 0.0) {
      return value - max(0.0, position.pixels);
    }
    if (!allowPullOverscrollTop() &&
        value < position.minScrollExtent &&
        position.pixels <= position.minScrollExtent) {
      return value - position.minScrollExtent;
    }
    return super.applyBoundaryConditions(position, value);
  }
}

class ForwardTarget {
  final int chatId;
  final String name;
  final String imageUrl;
  final String chatType;

  const ForwardTarget({
    required this.chatId,
    required this.name,
    required this.imageUrl,
    required this.chatType,
  });
}

Future<ForwardTarget?> openForwardScreen({
  required BuildContext context,
  int messageCount = 1,
}) {
  return pushSwipeable<ForwardTarget>(
    context,
    (_) => ChatListScreen(forwardMode: true, forwardMessageCount: messageCount),
  );
}

class ChatListScreen extends StatefulWidget {
  final int? activeChatId;
  final VoidCallback? onCloseChat;
  final ValueChanged<DesktopChatSelection>? onChatSelected;
  final ValueChanged<bool>? onSettingsTabChanged;
  final bool forwardMode;
  final int forwardMessageCount;
  final bool archiveMode;
  final SharedPayload? sharePayload;

  const ChatListScreen({
    super.key,
    this.activeChatId,
    this.onCloseChat,
    this.onChatSelected,
    this.onSettingsTabChanged,
    this.forwardMode = false,
    this.forwardMessageCount = 1,
    this.archiveMode = false,
    this.sharePayload,
  });

  static _ChatListScreenState? _root;
  static _ChatListScreenState? _desktopArchive;

  static bool selectTab(int index) {
    final root = _root;
    if (root == null || !root.mounted) return false;
    root._onNavTabSelected(index);
    return true;
  }

  static bool selectFolder(String folderId) {
    final root = _root;
    if (root == null || !root.mounted) return false;
    root._onNavTabSelected(0);
    return root._selectFolder(folderId);
  }

  static bool openSavedMessages() {
    final root = _root;
    if (root == null || !root.mounted) return false;
    root._openSavedMessages();
    return true;
  }

  static bool openSearch() {
    final root = _root;
    if (root == null || !root.mounted) return false;
    root._openSearch();
    return true;
  }

  static bool closeSearch() {
    final root = _root;
    if (root == null ||
        !root.mounted ||
        !root._searchActive ||
        root._currentNavIndex != 0 ||
        ModalRoute.isCurrentOf(root.context) != true) {
      return false;
    }
    root._closeSearch();
    return true;
  }

  static _ChatListScreenState? get _desktopList {
    final root = _root;
    if (root == null ||
        !root._wide ||
        !root._isActiveDesktopList ||
        root.widget.onChatSelected == null ||
        root._isSelectionMode) {
      return null;
    }
    return root;
  }

  static bool moveChat(int direction) =>
      _desktopList?._moveChat(direction, open: false) ?? false;

  static bool switchChat(int direction) =>
      _desktopList?._moveChat(direction, open: true) ?? false;

  static bool openHighlightedChat() {
    final root = _desktopList;
    if (root == null ||
        root._currentNavIndex != 0 ||
        root._searchActive ||
        root._keyboardChatId == null) {
      return false;
    }
    final chats = root._chatsForPageIndex(root._selectedFolderIndex);
    final selected = chats
        .where((chat) => chat.id == root._keyboardChatId)
        .firstOrNull;
    if (selected == null) return false;
    root._openChat(root._chatSelection(selected));
    return true;
  }

  static bool selectFolderNumber(int number) {
    final root = _desktopList;
    if (root == null || number < 1 || number > root._folders.length) {
      return false;
    }
    return selectFolder(root._folders[number - 1].id);
  }

  static bool closeDesktopChat() {
    final root = _desktopList;
    if (root == null ||
        root.widget.activeChatId == null ||
        root.widget.onCloseChat == null ||
        root._currentNavIndex == 3) {
      return false;
    }
    root.widget.onCloseChat!();
    return true;
  }

  static bool closeSettingsTab() {
    final root = _root;
    if (root == null ||
        !root.mounted ||
        root._currentNavIndex != 3 ||
        ModalRoute.isCurrentOf(root.context) != true) {
      return false;
    }
    root._onNavTabSelected(0);
    return true;
  }

  static bool openSettingsShortcut() {
    if (_desktopList == null) return false;
    openDesktopSettings();
    return true;
  }

  static bool openNextUnreadChat() {
    final archive = _desktopArchive;
    if (archive != null && archive._isActiveDesktopList) {
      return archive._openNextUnreadChat();
    }
    final root = _root;
    return root != null &&
        root._isActiveDesktopList &&
        root._openNextUnreadChat();
  }

  static void openDesktopSettings() {
    final root = _root;
    if (root == null || !root.mounted) return;
    unawaited(root._showDesktopSettings());
  }

  static bool get hasActiveSplitView {
    final root = _root;
    return root != null &&
        root.mounted &&
        root._wide &&
        root.widget.onChatSelected != null &&
        ModalRoute.isCurrentOf(root.context) == true;
  }

  static void revealSplitView(NavigatorState navigator) {
    final root = _root;
    if (root == null ||
        !root.mounted ||
        !root._wide ||
        root.widget.onChatSelected == null) {
      return;
    }
    final route = ModalRoute.of(root.context);
    if (route == null || route.navigator != navigator || !route.isActive) return;
    navigator.popUntil((candidate) => candidate == route);
  }

  static bool selectDesktopChat(DesktopChatSelection selection) {
    final root = _root;
    if (root == null ||
        !root.mounted ||
        ModalRoute.isCurrentOf(root.context) != true) {
      return false;
    }
    final select = root.widget.onChatSelected;
    if (select == null) return false;
    root._onNavTabSelected(0);
    select(selection);
    return true;
  }

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

enum _DeleteKind { personalLike, ownerGroup, blocked }

class _ChatListScreenState extends State<ChatListScreen>
    with TickerProviderStateMixin, RouteAware, SpectrumSurface {
  String? _selectedFolderId;
  int? _keyboardChatId;
  bool _disableAnimations = false;
  bool get _wideDesktop => isDesktopPlatform && _inlineSearch;
  bool get _showRail => _wideDesktop && DesktopFolders.setting.current.value;

  void _onRailChanged() {
    _syncShimmer();
    setState(() {});
  }

  List<ChatFolder> _folders = [];
  Set<int> _contactIds = <int>{};

  int _currentNavIndex = 0;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _wide = false;
  bool _searchActive = false;
  bool get _inlineSearch =>
      _wide &&
      widget.onChatSelected != null &&
      !widget.forwardMode &&
      !_shareMode &&
      !widget.archiveMode;
  bool _searchRouteOpen = false;
  bool _settingsRouteOpen = false;
  SwipeRoute<void>? _desktopChatRoute;

  bool get _isActiveDesktopList =>
      mounted &&
      (ModalRoute.isCurrentOf(context) == true ||
          _desktopChatRoute?.isCurrent == true);

  static const List<PillNavItem> _chatsNavItems = [
    PillNavItem(icon: Symbols.chat_bubble, label: 'Чаты'),
    PillNavItem(icon: Symbols.call, label: 'Звонки'),
    PillNavItem(icon: Symbols.person_pin, label: 'Контакты'),
    PillNavItem(
      icon: Symbols.settings,
      label: 'Настройки',
      longPressable: true,
      animationAsset: AppAnimations.settings,
    ),
  ];

  double _navPageAnimStart = 0;
  double _navPageAnimEnd = 0;
  final ValueNotifier<double> _navDragDx = ValueNotifier(0);
  double _navDragBaseLeft = 0;
  double _revealAnimBegin = 0.0;
  double _closeAnimBegin = 0.0;
  static const double _kStoriesPullTriggerPx = 16.0;

  final _StoriesUi _storiesUi = _StoriesUi();
  double get _pullRatio => _storiesUi.pullRatio;
  set _pullRatio(double v) => _storiesUi.pullRatio = v;
  bool get _storiesDockedOpen => _storiesUi.dockedOpen;
  set _storiesDockedOpen(bool v) => _storiesUi.dockedOpen = v;
  bool get _storiesOverscrollRevealArmed => _storiesUi.overscrollRevealArmed;
  set _storiesOverscrollRevealArmed(bool v) =>
      _storiesUi.overscrollRevealArmed = v;
  bool get _shouldCollapseSearch => _storiesUi.shouldCollapseSearch;
  set _shouldCollapseSearch(bool v) => _storiesUi.shouldCollapseSearch = v;

  bool _navDragging = false;
  bool _isFabOpen = false;
  bool _storiesAnimClosing = false;
  Timer? _contactRebuildTimer;
  bool _deferReloads = false;
  bool _reloadQueued = false;
  bool _reloadInFlight = false;
  Timer? _settleTimer;
  bool get _shareMode => widget.sharePayload != null;
  bool get _isSelectionMode => !_shareMode && _selectedChats.isNotEmpty;
  bool? _foldersListKnown;

  late AnimationController _navPageAnimController;
  late AnimationController _fabController;
  final BackdropKey _frostBackdrop = BackdropKey();
  late PageController _folderPageController;
  late AnimationController _storiesRevealController;

  final List<ScrollController> _folderChatScrollControllers = [];
  final List<VoidCallback> _folderChatScrollListenerFns = [];
  final Set<String> _selectedChats = {};
  final Set<int> _inflightContactIds = {};
  final Map<String, String> _selectedChatNames = {};
  RichMessageController? _shareCaption;
  PreparedShare? _preparedShare;
  bool _shareSending = false;

  DateTime _storiesRevealLayoutSettleUntil =
      DateTime.fromMillisecondsSinceEpoch(0);
  ProfileData? _profile;

  List<CachedChat> _chats = [];
  static const int _chatDetailsPageSize = 40;
  static const int _chatDetailsPageCapacity = 8;
  final _chatDetailsPages =
      <(int, int), ({Set<int> ids, Future<Map<int, CachedChat>> details})>{};
  int _archivedCount = 0;
  int _archivedUnread = 0;
  bool _archiveHadChats = false;

  int _chatListRevision = 0;
  final Set<String> _knownChatIds = {};
  bool _didInitialChatLoad = false;
  Set<String> _enteringChatIds = {};

  SessionState _sessionState = SessionState.disconnected;

  StreamSubscription? _stateSub;
  StreamSubscription<LoginStatus>? _loginSub;
  StreamSubscription<Packet>? _typingSub;
  StreamSubscription<MessageEvent>? _typingMsgSub;
  String? _presentedInformerId;

  Widget? _cachedChatsBody;
  Object? _chatsBodyCacheKey;

  Widget _getChatsBody() {
    final key = Object.hashAll([
      _inlineSearch,
      _showRail,
      _keyboardChatId,
      Localizations.localeOf(context),
      _searchActive,
      AppVisualStyle.isTelegram,
      if (AppVisualStyle.isTelegram) ...[
        widget.activeChatId,
        Theme.of(context).colorScheme,
      ],
      identityHashCode(_chats),
      identityHashCode(_folders),
      _selectedFolderId,
      _isInitialLoading,
      _foldersListKnown,
      _isSelectionMode,
      _shouldCollapseSearch,
      _selectedChats.length,
      _storiesDockedOpen,
      _storiesAnimClosing,
      _storiesOverscrollRevealArmed,
      storiesModule.storiesChanged.value,
      _sessionState,
      identityHashCode(_profile),
    ]);
    if (_cachedChatsBody == null || _chatsBodyCacheKey != key) {
      _chatsBodyCacheKey = key;
      _cachedChatsBody = _buildChatsTabBody();
    }
    return _cachedChatsBody!;
  }

  void _toggleSelection(String chatId) {
    Haptics.selection();
    setState(() {
      if (_selectedChats.contains(chatId)) {
        _selectedChats.remove(chatId);
      } else {
        _selectedChats.add(chatId);
      }

      _shouldCollapseSearch = _isSelectionMode;
    });
  }

  void _initShare() {
    final payload = widget.sharePayload;
    if (payload == null) return;
    _shareCaption = RichMessageController(
      text: payload.isTextOnly ? (payload.text ?? '') : '',
    );
    unawaited(
      PreparedShare.prepare(payload).then((prepared) {
        if (mounted) setState(() => _preparedShare = prepared);
      }),
    );
  }

  void _toggleShareTarget(String chatId, String name) {
    Haptics.selection();
    setState(() {
      if (_selectedChats.remove(chatId)) {
        _selectedChatNames.remove(chatId);
      } else {
        _selectedChats.add(chatId);
        _selectedChatNames[chatId] = name;
      }
    });
  }

  List<String> get _shareRecipientNames => [
    for (final id in _selectedChats) _selectedChatNames[id] ?? 'Чат',
  ];

  Future<void> _sendShare(String caption) async {
    final prepared = _preparedShare;
    final myId = _profile?.id ?? 0;
    if (prepared == null || myId == 0 || _selectedChats.isEmpty) return;
    if (_shareSending) return;

    final targets = <int>[];
    for (final raw in _selectedChats) {
      final id = int.tryParse(raw);
      if (id != null) targets.add(id);
    }
    if (targets.isEmpty) return;

    setState(() => _shareSending = true);
    Haptics.send();

    ShareSendResult? result;
    try {
      result = await ShareSender.send(
        accountId: myId,
        chatIds: targets,
        share: prepared,
        caption: caption,
      );
    } catch (e) {
      logger.w('Поделиться: отправка не удалась: $e');
    }

    if (!mounted) return;
    setState(() => _shareSending = false);

    if (result == null) {
      Haptics.error();
      showCustomNotification(context, 'Не удалось отправить');
      return;
    }

    final navigator = Navigator.of(context);
    if (targets.length == 1) {
      final chatId = targets.first;
      final chat = _chats.where((c) => c.id == chatId).firstOrNull;
      navigator.pop();
      unawaited(
        pushSwipeable(
          navigator.context,
          (_) => ChatScreen(
            chatId: chatId,
            name: _selectedChatNames[chatId.toString()] ?? chat?.title ?? 'Чат',
            imageUrl: chat?.iconUrl ?? '',
            chatType: chat?.type ?? 'DIALOG',
          ),
        ),
      );
      return;
    }
    navigator.pop();
  }

  Widget _buildShareComposer(ColorScheme cs) {
    final prepared = _preparedShare;
    final controller = _shareCaption;
    if (prepared == null || controller == null) return const SizedBox.shrink();
    if (_selectedChats.isEmpty) return const SizedBox.shrink();
    return ShareComposerBar(
      share: prepared,
      controller: controller,
      recipientNames: _shareRecipientNames,
      sending: _shareSending,
      onSend: _sendShare,
    );
  }

  void _clearSelection() {
    setState(() {
      _selectedChats.clear();
      _shouldCollapseSearch = false;
    });
  }

  List<CachedChat> _selectedChatObjects() {
    if (_selectedChats.isEmpty) return const [];
    final ids = <int>{};
    for (final s in _selectedChats) {
      final v = int.tryParse(s);
      if (v != null) ids.add(v);
    }
    return _chats.where((c) => ids.contains(c.id)).toList();
  }

  _DeleteKind _categorizeChat(CachedChat c, int myId) {
    if (c.type == 'DIALOG') return _DeleteKind.personalLike;
    if (c.iAmAdmin(myId)) return _DeleteKind.ownerGroup;
    return _DeleteKind.blocked;
  }

  _DeleteKind? _selectionDeleteCategoryFor(List<CachedChat> selected) {
    if (_sessionState != SessionState.online) return null;
    final myId = _profile?.id;
    if (myId == null) return null;
    if (selected.isEmpty) return null;
    final cats = selected.map((c) => _categorizeChat(c, myId)).toSet();
    if (cats.contains(_DeleteKind.blocked)) return null;
    if (cats.length > 1) return null;
    return cats.single;
  }

  Future<void> _onPinTap() async {
    final selected = _selectedChatObjects();
    if (selected.isEmpty) return;
    final anyPinned = selected.any((c) => (c.favIndex ?? 0) > 0);
    await _setPinned(selected, pin: !anyPinned);
    if (mounted) _clearSelection();
  }

  Future<void> _setPinned(
    List<CachedChat> selected, {
    required bool pin,
  }) async {
    final err = await chats.togglePin(
      api,
      chatIds: selected.map((c) => c.id).toList(),
      pin: pin,
    );
    if (mounted && err != null) showCustomNotification(context, err);
  }

  Future<void> _onMuteTap() async {
    final selected = _selectedChatObjects();
    if (selected.isEmpty) return;
    final anyMuted = selected.any((c) => c.isMuted);
    await _setMuted(selected, mute: !anyMuted);
    if (mounted) _clearSelection();
  }

  Future<void> _setMuted(
    List<CachedChat> selected, {
    required bool mute,
    Duration? duration,
  }) async {
    final targetDDU = !mute
        ? ChatsModule.muteOff
        : duration == null
        ? ChatsModule.muteForever
        : DateTime.now().add(duration).millisecondsSinceEpoch;

    final errors = <String>[];
    for (final c in selected) {
      final err = await chats.setChatMute(
        api,
        chatId: c.id,
        dontDisturbUntil: targetDDU,
      );
      if (err != null) errors.add(err);
    }
    if (!mounted) return;
    if (errors.isNotEmpty) {
      showCustomNotification(
        context,
        errors.length == 1
            ? errors.first
            : 'Не удалось изменить ${errors.length} чат(ов): ${errors.first}',
      );
    }
  }

  Future<void> _onArchiveTap() async {
    final selected = _selectedChatObjects();
    if (selected.isEmpty) return;
    if (_profile == null) return;
    await _setArchived(selected, archive: !widget.archiveMode);
    if (mounted) _clearSelection();
  }

  Future<void> _setArchived(
    List<CachedChat> selected, {
    required bool archive,
  }) async {
    final p = _profile;
    if (p == null) return;
    for (final c in selected) {
      await ArchivedChatsStore.instance.setArchived(p.id, c.id, archive);
    }
    if (!mounted) return;
    final count = selected.length;
    final l10n = AppLocalizations.of(context)!;
    showCustomNotification(
      context,
      archive
          ? (count == 1
                ? l10n.desktopArchived
                : l10n.desktopArchivedMany(count))
          : (count == 1
                ? l10n.desktopUnarchived
                : l10n.desktopUnarchivedMany(count)),
    );
  }

  void _showChatRowMenu(CachedChat chat, Offset position) {
    final l10n = AppLocalizations.of(context)!;
    final pinned = (chat.favIndex ?? 0) > 0;
    final archived = widget.archiveMode;
    final unread = chat.unreadCount > 0;
    final accountId = _profile?.id;
    final messageId = chat.lastMsgId;
    final mark = chat.lastMsgTime;
    showChatMenu(
      context: context,
      anchorRect: position & Size.zero,
      compact: true,
      items: [
        ChatMenuItem(
          icon: pinned ? Symbols.keep_off : Symbols.keep,
          label: pinned ? l10n.msgActionsUnpin : l10n.msgActionsPin,
          onTap: () => unawaited(_setPinned([chat], pin: !pinned)),
        ),
        if (accountId != null)
          ChatMenuItem(
            icon: archived ? Symbols.unarchive : Symbols.archive,
            label: archived ? l10n.desktopUnarchive : l10n.desktopArchive,
            onTap: () => unawaited(_setArchived([chat], archive: !archived)),
          ),
        ChatMenuItem(
          icon: chat.isMuted ? Symbols.volume_up : Symbols.volume_off,
          label: chat.isMuted ? l10n.desktopUnmute : l10n.desktopMute,
          showChevron: !chat.isMuted,
          onTap: () {
            if (!mounted) return;
            if (chat.isMuted) {
              unawaited(_setMuted([chat], mute: false));
            } else {
              _showMuteDurations(chat, position);
            }
          },
        ),
        if (accountId != null &&
            chat.id != 0 &&
            messageId != null &&
            mark != null &&
            mark > 0)
          if (unread)
            ChatMenuItem(
              icon: Symbols.mark_chat_read,
              label: l10n.desktopMarkRead,
              onTap: () => unawaited(
                chats.markRead(
                  api,
                  accountId,
                  chat.id,
                  messageId.toString(),
                  mark,
                ),
              ),
            )
          else
            ChatMenuItem(
              icon: Symbols.mark_chat_unread,
              label: l10n.msgActionsMarkUnread,
              onTap: () => unawaited(_markChatUnread(accountId, chat.id, mark)),
            ),
        if (accountId != null) ...[
          ChatMenuItem(
            icon: Symbols.mop,
            label: l10n.chatInfoMenuClearHistory,
            destructive: true,
            onTap: () => _confirmChatAction(chat, clear: true),
          ),
          if (chat.id != 0)
            ChatMenuItem(
              icon: chat.type == 'DIALOG' ? Symbols.delete : Symbols.logout,
              label: switch (chat.type) {
                'CHANNEL' => l10n.chatInfoLeaveChannelTitle,
                'CHAT' || 'GROUP' => l10n.chatInfoLeaveGroupTitle,
                _ => l10n.chatInfoMenuDeleteChat,
              },
              destructive: true,
              onTap: () => _confirmChatAction(chat, clear: false),
            ),
        ],
      ],
    );
  }

  void _showMuteDurations(CachedChat chat, Offset position) {
    final l10n = AppLocalizations.of(context)!;
    showChatMenu(
      context: context,
      anchorRect: position & Size.zero,
      compact: true,
      items: [
        for (final (label, duration) in [
          (l10n.desktopMuteHour, const Duration(hours: 1)),
          (l10n.desktopMuteDay, const Duration(days: 1)),
          (l10n.desktopMuteForever, null),
        ])
          ChatMenuItem(
            icon: duration == null ? Symbols.all_inclusive : Symbols.schedule,
            label: label,
            onTap: () => _setMuted([chat], mute: true, duration: duration),
          ),
      ],
    );
  }

  Future<void> _confirmChatAction(
    CachedChat chat, {
    required bool clear,
  }) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final leave =
        chat.type == 'CHAT' || chat.type == 'GROUP' || chat.type == 'CHANNEL';
    final channel = chat.type == 'CHANNEL';
    final (title, message, confirm) = clear
        ? (
            l10n.chatInfoClearHistoryTitle,
            l10n.chatInfoClearHistoryMessage,
            l10n.chatInfoClearHistoryConfirm,
          )
        : leave
        ? (
            channel
                ? l10n.chatInfoLeaveChannelTitle
                : l10n.chatInfoLeaveGroupTitle,
            channel
                ? l10n.chatInfoLeaveChannelMessage
                : l10n.chatInfoLeaveGroupMessage,
            l10n.chatInfoLeaveConfirm,
          )
        : (
            l10n.chatInfoDeleteChatTitle,
            l10n.chatInfoDeleteChatMessage,
            l10n.chatInfoDeleteChatConfirm,
          );
    final confirmed = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: confirm,
      cancelLabel: l10n.chatInfoActionCancel,
      destructive: true,
    );
    if (!confirmed || !mounted || chat.accountId != _profile?.id) return;
    final String? error;
    if (clear) {
      error = await chats.clearHistory(
        api,
        chatId: chat.id,
        lastEventTime: chat.lastEventTime,
      );
    } else if (leave) {
      final left = await chats.leaveChat(api, chatId: chat.id);
      error = left ? null : l10n.chatInfoLeaveFailed;
    } else {
      error = await chats.deleteChat(
        api,
        chatId: chat.id,
        lastEventTime: chat.lastEventTime,
        forAll: false,
      );
    }
    if (!mounted) return;
    if (error != null) {
      showCustomNotification(context, error);
      return;
    }
    if (clear) showCustomNotification(context, l10n.chatInfoClearHistoryDone);
    if (widget.activeChatId == chat.id) widget.onCloseChat?.call();
  }

  Future<void> _markChatUnread(int accountId, int id, int mark) async {
    final unread = await chats.markUnread(api, accountId, id, mark);
    if (mounted && unread == null) {
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.desktopMarkUnreadFailed,
      );
    }
  }

  Future<void> _onDeleteTap() async {
    final selectedBefore = _selectedChatObjects();
    if (selectedBefore.isEmpty) return;
    final myId = _profile?.id;
    if (myId == null) return;

    await chats.refreshChats(api, selectedBefore.map((c) => c.id).toList());
    if (!mounted) return;

    final selectedAfter = _selectedChatObjects();
    if (selectedAfter.isEmpty) return;
    final cats = selectedAfter.map((c) => _categorizeChat(c, myId)).toSet();
    if (cats.contains(_DeleteKind.blocked) || cats.length > 1) {
      showCustomNotification(
        context,
        'Статус чатов изменился, попробуйте ещё раз',
      );
      return;
    }
    final kind = cats.single;

    final confirmed = await _showDeleteConfirmDialog(selectedAfter, kind);
    if (!mounted || confirmed != true) return;

    final errors = <String>[];
    for (final c in selectedAfter) {
      final forAll = kind == _DeleteKind.ownerGroup;
      final err = await chats.deleteChat(
        api,
        chatId: c.id,
        lastEventTime: c.lastEventTime,
        forAll: forAll,
      );
      if (err != null) errors.add(err);
    }
    if (!mounted) return;
    if (errors.isNotEmpty) {
      final msg = errors.length == 1
          ? errors.first
          : 'Не удалось удалить ${errors.length} чат(ов): ${errors.first}';
      showCustomNotification(context, msg);
    }
    _clearSelection();
  }

  Future<bool?> _showDeleteConfirmDialog(
    List<CachedChat> selected,
    _DeleteKind kind,
  ) {
    final cs = Theme.of(context).colorScheme;
    final count = selected.length;
    final single = count == 1 ? selected.first : null;

    String title;
    String body;
    String primaryLabel;
    switch (kind) {
      case _DeleteKind.personalLike:
        title = single != null
            ? 'Удалить чат с ${single.title ?? ''}?'
            : 'Удалить $count чатов?';
        body = 'Восстановить переписку не получится';
        primaryLabel = count == 1 ? 'Удалить чат' : 'Удалить';
      case _DeleteKind.ownerGroup:
        title = single != null
            ? 'Хотите удалить чат «${single.title ?? ''}»?'
            : 'Удалить $count групп у всех?';
        body = single != null
            ? 'Передайте права владельца, чтобы остальные участники могли продолжить общение'
            : 'Действие нельзя отменить';
        primaryLabel = count == 1 ? 'Удалить чат у всех' : 'Удалить у всех';
      case _DeleteKind.blocked:
        return Future.value(false);
    }

    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: cs.surfaceContainerHigh,
      shape: kSheetShape,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  body,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14),
                ),
                const SizedBox(height: 20),
                if (kind == _DeleteKind.ownerGroup && single != null) ...[
                  Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Text(
                      'Передать права и выйти',
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.4),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, true),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.error,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Text(
                      primaryLabel,
                      style: TextStyle(
                        color: cs.onError,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isInitialLoading = true;
  DateTime _storiesLockdownUntil = DateTime.fromMillisecondsSinceEpoch(0);

  bool _shouldBlockPositiveScroll() {
    if (_pullRatio > 0 ||
        _storiesDockedOpen ||
        _storiesRevealController.isAnimating) {
      return true;
    }
    if (DateTime.now().isBefore(_storiesLockdownUntil)) {
      return true;
    }
    return false;
  }

  bool _allowStoriesPullOverscrollTop() {
    if (!AppStories.current.value) return false;
    if (_storiesDockedOpen ||
        _storiesRevealController.isAnimating ||
        _pullRatio > 0) {
      return true;
    }
    return _storiesOverscrollRevealArmed;
  }

  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    if (!widget.forwardMode && !widget.archiveMode && !_shareMode) {
      ChatListScreen._root = this;
    }
    if (isDesktopPlatform && widget.archiveMode) {
      ChatListScreen._desktopArchive = this;
    }
    _searchFocus.addListener(_onSearchFocus);
    _initShare();
    _fabController = AnimationController(
      vsync: this,
      duration: AppVisualStyle.motion(350),
    );
    _navPageAnimController = AnimationController(
      vsync: this,
      duration: AppVisualStyle.motion(350),
      value: 1.0,
    );
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    DesktopFolders.standard.current.addListener(_onRailChanged);
    DesktopFolders.telegram.current.addListener(_onRailChanged);
    AppVisualStyle.current.addListener(_onRailChanged);

    _storiesRevealController =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 400),
          )
          ..addListener(_onStoriesRevealTick)
          ..addStatusListener(_onStoriesRevealStatus);

    _folderPageController = PageController();
    _syncFolderChatScrollControllers();

    _sessionState = api.state;
    _stateSub = api.stateStream.listen((state) {
      if (mounted) {
        setState(() {
          _sessionState = state;
        });
        _syncShimmer();
        if (state == SessionState.online) {
          _requestReload();
          _maybeLoadStories();
        }
      }
    });

    _loginSub = accountModule.loginStatusStream.listen((status) {
      if (status == LoginStatus.success) {
        _requestReload();
        _maybeLoadStories();
      }
    });
    chats.chatsChanged.addListener(_onChatsChanged);
    ArchivedChatsStore.instance.revision.addListener(_onArchivedChanged);
    ChatEncryptionStore.instance.revision.addListener(_onEncryptionChanged);
    DraftStore.instance.revision.addListener(_onDraftsChanged);
    AppStories.current.addListener(_onStoriesEnabledChanged);
    storiesModule.storiesChanged.addListener(_onStoriesDataChanged);
    KometSettings.hideAllChatsFolder.addListener(_requestReload);
    KometSettings.showHiddenChats.addListener(_requestReload);
    ContactsModule.revision.addListener(_requestReload);
    FoldersModule.revision.addListener(_requestReload);
    bannersModule.activeBanner.addListener(_onActiveInformerChanged);
    _maybeLoadStories();
    _typingSub = api.pushStream
        .where((p) => p.opcode == Opcode.notifTyping)
        .listen(_onTypingPush);
    _typingMsgSub = chats.messageEvents.listen(_onTypingMessageEvent);
    unawaited(_runReload());
  }

  void _onTypingPush(Packet packet) {
    final payload = packet.payload;
    if (payload is! Map) return;
    final chatId = payload['chatId'];
    final userId = payload['userId'];
    if (chatId is! int || userId is! int) return;
    if (userId == (_profile?.id ?? 0)) return;
    ChatActivityStore.instance.mark(
      chatId,
      userId,
      chatActivityFromType(payload['type']),
    );
  }

  void _onTypingMessageEvent(MessageEvent event) {
    if (event is MessageAddedEvent) {
      ChatActivityStore.instance.clearUser(
        event.chatId,
        event.message.senderId,
      );
    }
  }

  void _onDraftsChanged() {
    scheduleMicrotask(() {
      if (!mounted) return;
      setState(() {
        _pageChatsCache.clear();
        _cachedChatsBody = null;
      });
    });
  }

  void _onArchivedChanged() {
    if (mounted) _requestReload();
  }

  void _onEncryptionChanged() {
    if (mounted) setState(() {});
  }

  void _onStoriesEnabledChanged() {
    if (!mounted) return;
    if (!AppStories.current.value) {
      _storiesRevealController.stop();
      _pullRatio = 0;
      _storiesDockedOpen = false;
      _storiesAnimClosing = false;
      _storiesOverscrollRevealArmed = false;
    } else {
      _maybeLoadStories();
    }
    setState(() {});
  }

  void _onStoriesDataChanged() {
    if (mounted) setState(() {});
  }

  void _maybeLoadStories() {
    if (!AppStories.current.value) return;
    if (api.state != SessionState.online) return;
    unawaited(storiesModule.loadFeed());
  }

  StoryOwnerInfo? _selfOwnerInfo() {
    final p = _profile;
    if (p == null) return null;
    final name = [p.firstName, p.lastName]
        .where((s) => s != null && s.trim().isNotEmpty)
        .map((s) => s!.trim())
        .join(' ');
    return StoryOwnerInfo(
      name: name.isEmpty ? 'Вы' : name,
      avatarUrl: p.baseUrl,
    );
  }

  Map<int, StoryOwnerInfo> _storyOwnerOverrides() {
    final me = _profile?.id;
    final self = _selfOwnerInfo();
    if (me == null || self == null) return const {};
    return {
      me: StoryOwnerInfo(name: 'Ваша история', avatarUrl: self.avatarUrl),
    };
  }

  StoryPreview? _storyPreviewFor(int ownerId) {
    if (!AppStories.current.value || ownerId == 0) return null;
    final preview = storiesModule.previewFor(ownerId);
    return (preview == null || preview.isEmpty) ? null : preview;
  }

  void _openStoriesForOwner(int ownerId, [Offset? origin]) {
    final index = storiesModule.previews.indexWhere(
      (p) => p.owner.ownerId == ownerId,
    );
    if (index < 0) return;
    Haptics.tap();
    _openStories(index, origin);
  }

  void _openStories(int index, [Offset? origin]) {
    final previews = storiesModule.previews;
    if (previews.isEmpty) return;
    openStoryViewer(
      context,
      previews: previews,
      initialIndex: index.clamp(0, previews.length - 1),
      ownerOverrides: _storyOwnerOverrides(),
      origin: origin,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    final wasWide = _wideDesktop;
    _wide =
        (DesktopZoom.windowWidthOf(context) ??
            MediaQuery.sizeOf(context).width) >=
        AdaptivePanes.desktopBreakpoint;
    _syncShimmer();
    if (wasWide != _wideDesktop) {
      _keyboardChatId = null;
      if (_didInitialChatLoad) _requestReload();
    }
    if (!_wide && _searchActive) {
      _searchActive = false;
      _searchFocus.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_searchActive) _searchController.clear();
      });
    }
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    _deferReloads = true;
  }

  @override
  void didPopNext() {
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      _deferReloads = false;
      if (_reloadQueued) {
        _reloadQueued = false;
        unawaited(_runReload());
      }
    });
    _scheduleInformerPresentation();
  }

  void _requestReload() {
    if (!mounted) return;
    if (_deferReloads || _reloadInFlight) {
      _reloadQueued = true;
      return;
    }
    unawaited(_runReload());
  }

  Future<void> _runReload() async {
    _reloadInFlight = true;
    try {
      await _reloadChatsAndFolders();
    } finally {
      _reloadInFlight = false;
      if (_reloadQueued && mounted && !_deferReloads) {
        _reloadQueued = false;
        unawaited(_runReload());
      }
    }
  }

  void _onChatsChanged() {
    _requestReload();
  }

  Future<void> _reloadChatsAndFolders() async {
    final p = await AppDatabase.loadActiveProfile();
    if (p == null) {
      _syncFolderChatScrollControllersForCount(1);
      if (mounted) {
        setState(() {
          _profile = null;
          _chats = [];
          _chatDetailsPages.clear();
          _archivedCount = 0;
          _archivedUnread = 0;
          _folders = [];
          _selectedFolderId = null;
          _foldersListKnown = null;
          _isInitialLoading = false;
        });
        _syncShimmer();
      }
      return;
    }

    try {
      final loadedChats = await chats.getChats(
        p.id,
        includeHidden:
            widget.archiveMode || KometSettings.showHiddenChats.value,
        listIndexOnly: true,
      );
      final archivedIds = ArchivedChatsStore.instance.archivedChatIds(p.id);
      var archivedCount = 0;
      var archivedUnread = 0;
      for (final c in loadedChats) {
        if (!archivedIds.contains(c.id)) continue;
        if (CloudStorageModule.isCloudStorageGroup(c)) continue;
        archivedCount++;
        archivedUnread += c.unreadCount;
      }
      var folders = await FoldersModule.loadFolders(p.id);
      final foldersKnown = await FoldersModule.hasReceivedFoldersList(p.id);
      final contactIds = (await AppDatabase.loadContactIds(p.id)).toSet();

      if (!mounted) return;
      final allChatsFolder = ChatFolder(
        id: FoldersModule.allChatsFolderId,
        title: AppLocalizations.of(context)!.desktopAllChats,
      );

      if (widget.archiveMode) {
        folders = const [];
      } else if (_wideDesktop) {
        final all = folders.where(FoldersModule.isAllChatsFolder).firstOrNull;
        folders = [
          all ?? allChatsFolder,
          ...folders.where((folder) => !FoldersModule.isAllChatsFolder(folder)),
        ];
      } else {
        final hasRealFolders = folders.any(
          (f) => !FoldersModule.isAllChatsFolder(f),
        );
        if (KometSettings.hideAllChatsFolder.value && hasRealFolders) {
          folders = folders
              .where((f) => !FoldersModule.isAllChatsFolder(f))
              .toList();
        } else if (!folders.any((f) => FoldersModule.isAllChatsFolder(f))) {
          folders = [allChatsFolder, ...folders];
        }
      }

      final pageCount = folders.isEmpty ? 1 : folders.length;
      _syncFolderChatScrollControllersForCount(pageCount);

      final filteredChats = loadedChats
          .where((c) => !CloudStorageModule.isCloudStorageGroup(c))
          .where(
            (c) => widget.archiveMode
                ? archivedIds.contains(c.id)
                : !archivedIds.contains(c.id),
          )
          .toList();

      final newIds = filteredChats.map((c) => c.id.toString()).toSet();
      final entering = _didInitialChatLoad
          ? newIds.difference(_knownChatIds)
          : <String>{};
      _knownChatIds
        ..clear()
        ..addAll(newIds);
      _didInitialChatLoad = true;

      if (mounted) {
        setState(() {
          _profile = p;
          _chats = filteredChats;
          _chatDetailsPages.clear();
          _archivedCount = archivedCount;
          _archivedUnread = archivedUnread;
          _contactIds = contactIds;
          _enteringChatIds = entering;
          _chatListRevision++;
          _folders = folders;
          _foldersListKnown = foldersKnown;
          if (_selectedFolderId != null &&
              !_folders.any((f) => f.id == _selectedFolderId)) {
            _selectedFolderId = null;
          }
          if (_folders.isNotEmpty) {
            final preferred = FoldersModule.preferredInitialFolderId(_folders);
            if (_selectedFolderId == null ||
                !_folders.any((f) => f.id == _selectedFolderId)) {
              _selectedFolderId = preferred;
            }
          } else {
            _selectedFolderId = null;
          }
          _isInitialLoading = false;
        });
        _syncShimmer();
        if (widget.archiveMode) {
          if (filteredChats.isNotEmpty) {
            _archiveHadChats = true;
          } else if (_archiveHadChats) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) Navigator.of(context).maybePop();
            });
          }
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _jumpFolderPageToSelection();
          if (_enteringChatIds.isNotEmpty) _enteringChatIds = <String>{};
        });
      }
    } catch (_) {
      _syncFolderChatScrollControllersForCount(1);
      if (mounted) {
        setState(() {
          _folders = [];
          _selectedFolderId = null;
          _foldersListKnown = null;
          _isInitialLoading = false;
        });
        _syncShimmer();
      }
    } finally {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _jumpFolderPageToSelection();
        });
      }
    }
  }

  bool get _showFoldersShimmer {
    if (_profile == null) return false;
    if (_foldersListKnown != false) return false;
    return _sessionState != SessionState.disconnected;
  }

  void _syncShimmer() {
    if (_disableAnimations) {
      _shimmerController.value = 0.25;
      return;
    }
    final needed = _isInitialLoading || (_showFoldersShimmer && !_showRail);
    if (needed == _shimmerController.isAnimating) return;
    if (needed) {
      _shimmerController.repeat();
    } else {
      _shimmerController.stop();
    }
  }

  int get _folderPageCount => _folders.isEmpty ? 1 : _folders.length;

  int get _selectedFolderIndex {
    if (_folders.isEmpty) return 0;
    final i = _folders.indexWhere((f) => f.id == _selectedFolderId);
    if (i >= 0) return i;
    return 0;
  }

  int _folderIndexForId(String? id) {
    if (_folders.isEmpty) return 0;
    if (id == null) return 0;
    final i = _folders.indexWhere((f) => f.id == id);
    if (i >= 0) return i;
    final pref = FoldersModule.preferredInitialFolderId(_folders);
    if (pref != null) {
      final j = _folders.indexWhere((f) => f.id == pref);
      if (j >= 0) return j;
    }
    return 0;
  }

  final Set<int> _inflightPresenceIds = {};

  Set<int> _dialogPeerIds(List<CachedChat> chats) {
    final myId = _profile?.id;
    final ids = <int>{};
    for (final chat in chats) {
      if (chat.type != 'DIALOG' || chat.id == 0) continue;
      for (final entry in chat.participants.entries) {
        if (entry.key != myId) {
          ids.add(entry.key);
          break;
        }
      }
    }
    return ids;
  }

  Future<void> _prefetchPresenceForChats(List<CachedChat> chats) async {
    if (_sessionState != SessionState.online) return;
    final ids = _dialogPeerIds(chats)..removeAll(_inflightPresenceIds);
    if (ids.isEmpty) return;
    _inflightPresenceIds.addAll(ids);
    try {
      await PresenceFetch.ensureFor(ids);
    } finally {
      _inflightPresenceIds.removeAll(ids);
    }
  }

  Future<void> _prefetchContactsForChats(List<CachedChat> chats) async {
    final myId = _profile?.id;
    final ids = _dialogPeerIds(chats);
    for (final chat in chats) {
      final senderId = chat.lastMsgSenderId;
      if (senderId != null && senderId != myId) ids.add(senderId);
    }
    ids.removeWhere((id) => ContactCache.get(id) != null);
    ids.removeAll(_inflightContactIds);
    if (ids.isEmpty) return;
    _inflightContactIds.addAll(ids);
    try {
      await messagesModule.ensureContactNames(ids);
    } finally {
      _inflightContactIds.removeAll(ids);
      _scheduleContactRebuild();
    }
  }

  void _scheduleContactRebuild() {
    if (!mounted) return;
    _contactRebuildTimer?.cancel();
    _contactRebuildTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      _cachedChatsBody = null;
      setState(() {});
    });
  }

  int? _pageChatsBaseKey;
  final Map<int, List<CachedChat>> _pageChatsCache = {};
  final _pageIndices = Expando<ChatListIndex>();
  final Map<int, int> _folderUnread = {};

  int _unreadForFolder(int index) {
    final entries = _chatsForPageIndex(index);
    return _folderUnread.putIfAbsent(
      index,
      () => entries.fold<int>(0, (count, chat) => count + chat.unreadCount),
    );
  }

  List<CachedChat> _chatsForPageIndex(int pageIndex) {
    final baseKey = Object.hash(
      identityHashCode(_chats),
      identityHashCode(_folders),
      identityHashCode(_contactIds),
    );
    if (_pageChatsBaseKey != baseKey) {
      _pageChatsBaseKey = baseKey;
      _folderUnread.clear();
      _pageChatsCache.clear();
    }
    final cached = _pageChatsCache[pageIndex];
    if (cached != null) return cached;

    List<CachedChat> base;
    if (_folders.isEmpty) {
      base = _chats;
    } else if (pageIndex < 0 || pageIndex >= _folders.length) {
      base = _chats;
    } else {
      final folder = _folders[pageIndex];
      final myId = _profile?.id ?? 0;
      base = FoldersModule.isAllChatsFolder(folder)
          ? _chats
          : _chats
                .where(
                  (c) => FoldersModule.chatMatchesFolder(
                    c,
                    folder,
                    myId: myId,
                    contactIds: _contactIds,
                  ),
                )
                .toList();
    }
    final result = orderChatList(base, archive: widget.archiveMode);
    _pageChatsCache[pageIndex] = result;
    return result;
  }

  Future<void> _warmSelection(CachedChat chat) async {
    final revision = _chatListRevision;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    bool selected() =>
        mounted &&
        _keyboardChatId == chat.id &&
        _profile?.id == chat.accountId &&
        _chatListRevision == revision;
    if (!selected()) return;
    await MessageSessionCache.warm(chat.accountId, chat.id, () async {
      final rows = await AppDatabase.loadMessages(
        chat.accountId,
        chat.id,
        limit: 12,
        onlyVisible: true,
      );
      if (!selected()) return [];
      return rows.reversed.map(CachedMessage.fromDbRow).toList();
    });
  }

  bool _moveChat(int direction, {required bool open}) {
    if (_currentNavIndex != 0 || _searchActive || _isFabOpen) return false;
    final page = _selectedFolderIndex;
    final entries = _chatsForPageIndex(page);
    if (entries.isEmpty) return false;
    final current = (open ? null : _keyboardChatId) ?? widget.activeChatId;
    final index = entries.indexWhere((entry) => entry.id == current);
    final next = index < 0
        ? (direction > 0 ? 0 : entries.length - 1)
        : open
        ? (index + direction) % entries.length
        : (index + direction).clamp(0, entries.length - 1);
    final chat = entries[next];
    if (open) {
      _openChat(_chatSelection(chat));
    } else {
      setState(() => _keyboardChatId = chat.id);
      if (const bool.fromEnvironment('KOMET_PREFETCH_SELECTED_CHAT')) {
        _warmSelection(chat).ignore();
      }
    }
    final scroll = _folderChatScrollControllers[page];
    if (scroll.hasClients) {
      final height = AppVisualStyle.isTelegram ? 64.0 : 60.0;
      final top = 8 + (_shouldShowArchiveEntry(page) ? 60 : 0) + next * height;
      final bottom = top + height + 96;
      if (top < scroll.offset ||
          bottom > scroll.offset + scroll.position.viewportDimension) {
        final target = top < scroll.offset
            ? top
            : bottom - scroll.position.viewportDimension;
        scroll.jumpTo(target.clamp(0.0, scroll.position.maxScrollExtent));
      }
    }
    return true;
  }

  bool _openNextUnreadChat() {
    if (_isSelectionMode) return false;
    final displayedChats = _chatsForPageIndex(_selectedFolderIndex);
    final activeId = ChatScreen.visibleDesktopChatId;
    final activeIndex = displayedChats.indexWhere(
      (chat) => chat.id == activeId,
    );
    for (var offset = 1; offset <= displayedChats.length; offset++) {
      final chat =
          displayedChats[(activeIndex + offset) % displayedChats.length];
      if (chat.id == activeId || chat.unreadCount <= 0) continue;
      if (_currentNavIndex != 0) _onNavTabSelected(0);
      _openChat(_chatSelection(chat));
      return true;
    }
    return false;
  }

  int _dialogPeerId(CachedChat chat) {
    final ownId = _profile?.id;
    return chat.participants.keys.firstWhere(
      (id) => id != ownId,
      orElse: () => ownId ?? 0,
    );
  }

  DesktopChatSelection _chatSelection(CachedChat chat) {
    final int? peerId = chat.type == 'DIALOG' && chat.id != 0
        ? _dialogPeerId(chat)
        : null;
    return DesktopChatSelection(
      accountId: chat.accountId,
      chatId: chat.id,
      name: switch (peerId) {
        final id? => ContactCache.get(id) ?? chat.title ?? 'Пользователь',
        null => chat.id == 0
            ? AppLocalizations.of(context)!.desktopSavedMessages
            : chat.title ?? 'Чат',
      },
      imageUrl:
          (peerId == null ? null : ContactCache.getAvatar(peerId)) ??
          chat.iconUrl ??
          '',
      chatType: chat.type,
    );
  }

  void _openChat(DesktopChatSelection selection) {
    if (_keyboardChatId != null) setState(() => _keyboardChatId = null);
    if (selection.imageUrl.isNotEmpty) {
      unawaited(
        precacheImage(
          chatAvatarProvider(context, selection.imageUrl),
          context,
        ),
      );
    }
    final onChatSelected = widget.onChatSelected;
    if (onChatSelected != null) {
      onChatSelected(selection);
      return;
    }

    final navigator = Navigator.of(context);
    final route = SwipeRoute<void>(
      builder: (_) => ChatScreen(
        accountId: selection.accountId,
        chatId: selection.chatId,
        name: selection.name,
        imageUrl: selection.imageUrl,
        chatType: selection.chatType,
      ),
    );
    final replace = _desktopChatRoute?.isCurrent == true;
    if (isDesktopPlatform) _desktopChatRoute = route;
    if (replace) {
      unawaited(navigator.pushReplacement<void, void>(route));
    } else {
      unawaited(navigator.push<void>(route));
    }
  }

  void _syncFolderChatScrollControllers() {
    _syncFolderChatScrollControllersForCount(_folderPageCount);
  }

  void _syncFolderChatScrollControllersForCount(int n) {
    while (_folderChatScrollControllers.length < n) {
      final i = _folderChatScrollControllers.length;
      void fn() => _onFolderChatScrollAt(i);
      final c = ScrollController();
      c.addListener(fn);
      _folderChatScrollControllers.add(c);
      _folderChatScrollListenerFns.add(fn);
    }
    while (_folderChatScrollControllers.length > n) {
      final c = _folderChatScrollControllers.removeLast();
      final fn = _folderChatScrollListenerFns.removeLast();
      c.removeListener(fn);
      c.dispose();
    }
  }

  bool _isChatScrollControllerActive(int index) {
    if (_folderPageCount <= 1) return index == 0;
    if (!_folderPageController.hasClients) {
      return index == _selectedFolderIndex;
    }
    final p = _folderPageController.page;
    if (p == null) return index == _selectedFolderIndex;
    final r = p.round().clamp(0, _folderPageCount - 1);
    return r == index;
  }

  void _onFolderChatScrollAt(int index) {
    if (!_isChatScrollControllerActive(index)) return;
    if (index < 0 || index >= _folderChatScrollControllers.length) return;
    final c = _folderChatScrollControllers[index];
    _applyChatScrollOffset(c);
  }

  void _applyChatScrollOffset(ScrollController c) {
    if (!c.hasClients) return;
    final double offset = c.offset;
    if (_isSelectionMode && !_shouldCollapseSearch && offset < 132) {
      _shouldCollapseSearch = true;
      _storiesUi.notify();
    }

    if (offset < 0) {
      if (!_allowStoriesPullOverscrollTop()) {
        return;
      }
      final dragRatio = (offset.abs() / 80.0).clamp(0.0, 1.0);
      if (_storiesRevealController.isAnimating) {
        return;
      }
      if (!_storiesDockedOpen && offset.abs() >= _kStoriesPullTriggerPx) {
        _startStoriesAutoReveal(dragRatio);
      } else if (!_storiesDockedOpen) {
        if (dragRatio != _pullRatio) {
          _pullRatio = dragRatio;
          _storiesUi.notify();
        }
      }
    } else {
      if (_storiesDockedOpen &&
          offset > 12 &&
          DateTime.now().isAfter(_storiesRevealLayoutSettleUntil)) {
        _startStoriesAutoClose();
      }
      if (_storiesDockedOpen || _storiesRevealController.isAnimating) {
        return;
      }
      final disarm = offset > 3 && _storiesOverscrollRevealArmed;
      final clearPull = _pullRatio > 0;
      if (disarm || clearPull) {
        if (disarm) _storiesOverscrollRevealArmed = false;
        if (clearPull) _pullRatio = 0.0;
        _storiesUi.notify();
      }
    }
  }

  ScrollController? _activeChatScrollController() {
    if (_folderChatScrollControllers.isEmpty) return null;
    if (!_folderPageController.hasClients) {
      return _folderChatScrollControllers.first;
    }
    final p = _folderPageController.page;
    final i = (p != null ? p.round() : _selectedFolderIndex).clamp(
      0,
      _folderChatScrollControllers.length - 1,
    );
    return _folderChatScrollControllers[i];
  }

  void _jumpFolderPageToSelection() {
    if (!_folderPageController.hasClients) return;
    final target = _folderIndexForId(_selectedFolderId);
    final current = _folderPageController.page?.round();
    if (current != target) {
      _folderPageController.jumpToPage(target);
    }
  }

  String _formatTime(int? timestamp) {
    if (timestamp == null || timestamp == 0) return '';
    return formatClock(DateTime.fromMillisecondsSinceEpoch(timestamp));
  }

  void _onStoriesRevealTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_storiesRevealController.value);
    if (_storiesAnimClosing) {
      _pullRatio = _closeAnimBegin * (1.0 - t);
    } else {
      _pullRatio = _revealAnimBegin + (1.0 - _revealAnimBegin) * t;
    }
    _storiesUi.notify();
  }

  void _onStoriesRevealStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed) {
      if (_storiesAnimClosing) {
        _pullRatio = 0.0;
        _storiesDockedOpen = false;
        _storiesAnimClosing = false;
        _storiesOverscrollRevealArmed = true;
      } else {
        _pullRatio = 1.0;
        _storiesDockedOpen = true;
        _storiesRevealLayoutSettleUntil = DateTime.now().add(
          const Duration(milliseconds: 520),
        );
      }
      _storiesUi.notify();
    }
  }

  void _startStoriesAutoReveal(double suggestedFrom) {
    if (_storiesRevealController.isAnimating && !_storiesAnimClosing) return;
    if (_storiesDockedOpen) return;
    _storiesRevealController.stop();
    _storiesAnimClosing = false;
    final from = max(_pullRatio, suggestedFrom.clamp(0.0, 1.0));
    if (from >= 1.0) {
      _pullRatio = 1.0;
      _storiesDockedOpen = true;
      _storiesUi.notify();
      _storiesRevealLayoutSettleUntil = DateTime.now().add(
        const Duration(milliseconds: 520),
      );
      return;
    }
    _revealAnimBegin = from;
    _storiesRevealController.duration = Duration(
      milliseconds: (260 + 240 * (1.0 - from)).round(),
    );
    _storiesRevealController.reset();
    _storiesRevealController.forward(from: 0);
  }

  void _startStoriesAutoClose() {
    if (_pullRatio <= 0 &&
        !_storiesDockedOpen &&
        !_storiesRevealController.isAnimating) {
      return;
    }
    if (_storiesAnimClosing && _storiesRevealController.isAnimating) return;
    _storiesLockdownUntil = DateTime.now().add(
      const Duration(milliseconds: 800),
    );
    _storiesRevealController.stop();
    _storiesAnimClosing = true;
    final from = _pullRatio.clamp(0.0, 1.0);
    if (from <= 0) {
      _pullRatio = 0.0;
      _storiesDockedOpen = false;
      _storiesAnimClosing = false;
      _storiesOverscrollRevealArmed = true;
      _storiesUi.notify();
      return;
    }
    _closeAnimBegin = from;
    _storiesRevealController.duration = Duration(
      milliseconds: (260 + 240 * from).round(),
    );
    _storiesRevealController.reset();
    _storiesRevealController.forward(from: 0);
  }

  bool _handleStoriesScrollNotification(ScrollNotification n) {
    if (_currentNavIndex != 0) return false;

    if (n is ScrollEndNotification) {
      if (n.metrics.pixels <= 0.5) {
        _storiesOverscrollRevealArmed = true;
        _storiesUi.notify();
      }
      return false;
    }

    if (n is OverscrollNotification && n.overscroll > 0) {
      if ((_storiesDockedOpen ||
              _storiesRevealController.isAnimating ||
              _pullRatio > 0) &&
          !_storiesAnimClosing &&
          DateTime.now().isAfter(_storiesRevealLayoutSettleUntil)) {
        _startStoriesAutoClose();
      }
      return false;
    }

    if (n is! ScrollUpdateNotification) return false;
    if (!_storiesDockedOpen || _storiesRevealController.isAnimating) {
      return false;
    }
    if (!DateTime.now().isAfter(_storiesRevealLayoutSettleUntil)) {
      return false;
    }
    if (n.dragDetails == null) {
      return false;
    }
    final m = n.metrics;
    if (m.axis != Axis.vertical) return false;
    if (m.pixels > m.minScrollExtent + 1.0) return false;
    final d = n.scrollDelta;
    if (d == null || d <= 0) return false;
    _startStoriesAutoClose();
    return false;
  }

  @override
  void dispose() {
    if (ChatListScreen._root == this) ChatListScreen._root = null;
    if (ChatListScreen._desktopArchive == this) {
      ChatListScreen._desktopArchive = null;
    }
    DesktopFolders.standard.current.removeListener(_onRailChanged);
    DesktopFolders.telegram.current.removeListener(_onRailChanged);
    AppVisualStyle.current.removeListener(_onRailChanged);
    _searchFocus.dispose();
    _searchController.dispose();
    _shareCaption?.dispose();
    appRouteObserver.unsubscribe(this);
    _settleTimer?.cancel();
    chats.chatsChanged.removeListener(_onChatsChanged);
    ArchivedChatsStore.instance.revision.removeListener(_onArchivedChanged);
    ChatEncryptionStore.instance.revision.removeListener(_onEncryptionChanged);
    DraftStore.instance.revision.removeListener(_onDraftsChanged);
    AppStories.current.removeListener(_onStoriesEnabledChanged);
    storiesModule.storiesChanged.removeListener(_onStoriesDataChanged);
    KometSettings.hideAllChatsFolder.removeListener(_requestReload);
    KometSettings.showHiddenChats.removeListener(_requestReload);
    ContactsModule.revision.removeListener(_requestReload);
    FoldersModule.revision.removeListener(_requestReload);
    bannersModule.activeBanner.removeListener(_onActiveInformerChanged);
    _loginSub?.cancel();
    _stateSub?.cancel();
    _typingSub?.cancel();
    _typingMsgSub?.cancel();
    _fabController.dispose();
    _navPageAnimController.dispose();
    _storiesRevealController
      ..removeListener(_onStoriesRevealTick)
      ..removeStatusListener(_onStoriesRevealStatus)
      ..dispose();
    _shimmerController.dispose();
    _folderPageController.dispose();
    while (_folderChatScrollControllers.isNotEmpty) {
      final c = _folderChatScrollControllers.removeLast();
      final fn = _folderChatScrollListenerFns.removeLast();
      c.removeListener(fn);
      c.dispose();
    }
    _contactRebuildTimer?.cancel();
    _storiesUi.dispose();
    _navDragDx.dispose();
    super.dispose();
  }

  double _effectivePageNavRowT({
    required double inactiveWidth,
    required double Function(int index) bubbleLeftForIndex,
  }) {
    if (_navDragging) {
      final left = (_navDragBaseLeft + _navDragDx.value).clamp(
        bubbleLeftForIndex(0),
        bubbleLeftForIndex(3),
      );
      return ((left - 4) / inactiveWidth).clamp(0.0, 3.0);
    }
    if (_navPageAnimController.isAnimating) {
      final t = Curves.easeOutCubic.transform(_navPageAnimController.value);
      return ui.lerpDouble(_navPageAnimStart, _navPageAnimEnd, t)!;
    }
    return _currentNavIndex.toDouble();
  }

  void _onNavTabSelected(int index) {
    if (index == _currentNavIndex && !_navPageAnimController.isAnimating) {
      return;
    }
    Haptics.selection();
    double fromT;
    if (_navPageAnimController.isAnimating) {
      final t = Curves.easeOutCubic.transform(_navPageAnimController.value);
      fromT = ui.lerpDouble(_navPageAnimStart, _navPageAnimEnd, t)!;
    } else {
      fromT = _currentNavIndex.toDouble();
    }
    _navPageAnimStart = fromT;
    _navPageAnimEnd = index.toDouble();
    setState(() => _currentNavIndex = index);
    widget.onSettingsTabChanged?.call(index == _chatsNavItems.length - 1);
    _navPageAnimController.duration = AppVisualStyle.motion(350);
    _navPageAnimController.forward(from: 0);
    if (index == 0) _scheduleInformerPresentation();
  }

  void _toggleFab() {
    Haptics.tap();
    setState(() {
      _fabController.duration = AppVisualStyle.motion(350);
      _isFabOpen = !_isFabOpen;
      if (_isFabOpen) {
        _fabController.forward();
      } else {
        _fabController.reverse();
      }
    });
  }

  void _markInformerPresented(InformerBanner banner) {
    if (widget.forwardMode || widget.archiveMode || _currentNavIndex != 0) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (_presentedInformerId == banner.id) return;
    if (bannersModule.activeBanner.value?.id != banner.id) return;
    _presentedInformerId = banner.id;
    unawaited(_persistInformerPresentation(banner));
  }

  Future<void> _persistInformerPresentation(InformerBanner banner) async {
    try {
      await bannersModule.markShown(banner);
    } catch (_) {}
  }

  void _onActiveInformerChanged() {
    if (bannersModule.activeBanner.value == null) {
      _presentedInformerId = null;
      return;
    }
    _scheduleInformerPresentation();
  }

  void _scheduleInformerPresentation() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final banner = bannersModule.activeBanner.value;
      if (banner != null) _markInformerPresented(banner);
    });
  }

  Future<void> _closeInformer(InformerBanner banner) async {
    Haptics.tap();
    try {
      await bannersModule.close(banner);
    } catch (_) {
      bannersModule.refresh();
    }
  }

  Future<void> _openInformer(InformerBanner banner) async {
    Haptics.tap();
    try {
      await bannersModule.markClicked(banner);
    } catch (_) {
      bannersModule.refresh();
    }
    if (!mounted) return;

    final url = banner.url?.trim();
    if (url != null && url.isNotEmpty) {
      await openExternalUrl(context, url);
      return;
    }
    if (!banner.isUpdate) return;

    final result = await UpdateChecker.checkNow();
    if (!mounted) return;
    switch (result.status) {
      case UpdateCheckStatus.updateAvailable:
        await showUpdateDialog(context, result.update!);
        return;
      case UpdateCheckStatus.upToDate:
        showCustomNotification(
          context,
          AppLocalizations.of(context)!.updateUpToDate,
        );
        return;
      case UpdateCheckStatus.failed:
        showCustomNotification(
          context,
          AppLocalizations.of(context)!.updateCheckFailed,
        );
        return;
    }
  }

  Widget _buildInformerBanner() {
    return ValueListenableBuilder<InformerBanner?>(
      valueListenable: bannersModule.activeBanner,
      builder: (context, banner, _) {
        return ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: banner == null
                ? const SizedBox(width: double.infinity)
                : InformerBannerTile(
                    key: ValueKey(banner.id),
                    banner: banner,
                    animojiLoader: animojiModule.fetchById,
                    onPresented: _markInformerPresented,
                    onTap: banner.isClickable
                        ? () => unawaited(_openInformer(banner))
                        : null,
                    onClose: banner.hidesCloseButton
                        ? null
                        : () => unawaited(_closeInformer(banner)),
                  ),
          ),
        );
      },
    );
  }

  Widget _chatMenu(ColorScheme cs, {required bool compact}) =>
      PopupMenuButton<int>(
        icon: Icon(
          compact ? Symbols.menu : Symbols.more_vert,
          color: cs.outline,
          weight: 400,
        ),
        offset: const Offset(0, 48),
        elevation: 4,
        color: cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onSelected: _onOverflowMenuSelected,
        itemBuilder: (context) => [
          _buildPopupMenuItem(
            1,
            AppLocalizations.of(context)!.desktopSavedMessages,
            Symbols.bookmark,
          ),
          _buildPopupMenuItem(
            2,
            AppLocalizations.of(context)!.desktopReadAll,
            Symbols.done_all,
          ),
        ],
      );

  String _searchHint(bool compact) {
    if (!compact) return widget.forwardMode ? 'Пересылка...' : 'Поиск';
    return connectionStatusLabel(_sessionState) ??
        AppLocalizations.of(context)!.chatInfoMembersSearchHint;
  }

  Widget _chatSearch(ColorScheme cs, {required bool compact}) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: (widget.forwardMode || _shareMode) ? null : _openSearch,
        child: GlossyPill(
          color: compact ? cs.surfaceContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(50),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          depth: 6,
          child: SizedBox(
            height: compact ? 36 : 44,
            child: Row(
              children: [
                Icon(Symbols.search, color: cs.outline, size: 20, weight: 400),
                const SizedBox(width: 10),
                if (_inlineSearch)
                  Expanded(
                    child: InlineSearchField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      onClose: _searchActive ? _closeSearch : null,
                      hint: _searchHint(compact),
                    ),
                  )
                else
                  Flexible(
                    child: Text(
                      _searchHint(compact),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.outline, fontSize: 15),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _buildPinnedChatsHeader(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final compact =
        AppVisualStyle.isTelegram && !widget.forwardMode && !_shareMode;
    return ColoredBox(
      color: cs.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: _storiesUi,
            builder: (context, _) => ClipRect(
              clipBehavior: Clip.hardEdge,
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _shouldCollapseSearch
                    ? const SizedBox(width: double.infinity, height: 52)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (compact)
                            SizedBox(
                              height: 56,
                              child: Row(
                                children: [
                                  _chatMenu(cs, compact: true),
                                  Expanded(
                                    child: _chatSearch(cs, compact: true),
                                  ),
                                  IconButton(
                                    key: const ValueKey('downloads-button'),
                                    tooltip: AppLocalizations.of(
                                      context,
                                    )!.downloadsTooltip,
                                    icon: Icon(
                                      Symbols.download_for_offline,
                                      color: cs.outline,
                                    ),
                                    onPressed: () =>
                                        unawaited(_openDownloads()),
                                  ),
                                ],
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 6, 20, 3),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        if (_shareMode)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 4,
                                            ),
                                            child: IconButton(
                                              key: const ValueKey('share-back'),
                                              visualDensity:
                                                  VisualDensity.compact,
                                              icon: Icon(
                                                Symbols.arrow_back,
                                                color: cs.onSurface,
                                                weight: 500,
                                              ),
                                              onPressed: () => Navigator.of(
                                                context,
                                              ).maybePop(),
                                            ),
                                          ),
                                        if (AppStories.current.value &&
                                            !_shareMode &&
                                            _pullRatio < 0.8 &&
                                            storiesModule.hasAny)
                                          Opacity(
                                            opacity: 1.0 - _pullRatio,
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => _openStories(0),
                                              child: SizedBox(
                                                width:
                                                    (FoldedStoryStack.widthFor(
                                                          storiesModule
                                                              .previews
                                                              .length,
                                                        ) +
                                                        8) *
                                                    (1.0 - _pullRatio),
                                                height:
                                                    FoldedStoryStack.outerSize,
                                                child: OverflowBox(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  maxWidth:
                                                      FoldedStoryStack.widthFor(
                                                        storiesModule
                                                            .previews
                                                            .length,
                                                      ),
                                                  child: FoldedStoryStack(
                                                    previews:
                                                        storiesModule.previews,
                                                    opacity: 1.0 - _pullRatio,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        Flexible(
                                          child: Text(
                                            _shareMode &&
                                                    _selectedChats.isNotEmpty
                                                ? '${_selectedChats.length} '
                                                      '${pluralRu(_selectedChats.length, 'получатель', 'получателя', 'получателей')}'
                                                : connectionStatusLabel(
                                                        _sessionState,
                                                      ) ??
                                                      (_profile?.firstName ??
                                                          'Чат'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: cs.onSurface,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w600,
                                              fontFamily: displayFontOf(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!widget.forwardMode &&
                                          !widget.archiveMode &&
                                          !_shareMode)
                                        IconButton(
                                          key: const ValueKey(
                                            'downloads-button',
                                          ),
                                          tooltip: AppLocalizations.of(
                                            context,
                                          )!.downloadsTooltip,
                                          icon: Icon(
                                            Symbols.download_for_offline,
                                            color: cs.outline,
                                            weight: 400,
                                          ),
                                          onPressed: () =>
                                              unawaited(_openDownloads()),
                                        ),
                                      _chatMenu(cs, compact: false),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          if (AppStories.current.value)
                            SizedBox(
                              height: 96 * _pullRatio,
                              child: Opacity(
                                opacity: _pullRatio,
                                child: _buildStoriesRow(),
                              ),
                            ),
                          if (!compact)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 3, 20, 8),
                              child: _chatSearch(cs, compact: false),
                            ),
                        ],
                      ),
              ),
            ),
          ),
          if (!_showRail && _folders.length > 1)
            AnimatedContainer(
              duration: AppVisualStyle.motion(300),
              curve: Curves.easeOutCubic,
              height: 34,
              color: cs.surface,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ui.PointerDeviceKind.touch,
                    ui.PointerDeviceKind.mouse,
                    ui.PointerDeviceKind.trackpad,
                  },
                ),
                child: _showFoldersShimmer
                    ? FolderStripShimmer(shimmer: _shimmerController)
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final availableWidth = constraints.maxWidth - 40;
                          final folderCount = _folders.length;
                          final minWidthPerFolder = 80.0;
                          final totalMinWidth =
                              folderCount * minWidthPerFolder +
                              (folderCount - 1) * 8;
                          final needsScroll = totalMinWidth > availableWidth;

                          if (needsScroll) {
                            return ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 2,
                              ),
                              physics: const BouncingScrollPhysics(),
                              children: [
                                for (var i = 0; i < _folders.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  _buildFolderChip(_folders[i]),
                                ],
                              ],
                            );
                          } else {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  for (var i = 0; i < _folders.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: _buildFolderChip(_folders[i]),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }
                        },
                      ),
              ),
            ),
          if (!widget.forwardMode)
            const MediaPlaybackPill(margin: EdgeInsets.fromLTRB(20, 6, 20, 2)),
          if (!widget.forwardMode) _buildInformerBanner(),
        ],
      ),
    );
  }

  Future<Map<int, CachedChat>> _loadChatDetailsPage(
    int folderIndex,
    int index,
    List<CachedChat> entries,
  ) {
    final page = index ~/ _chatDetailsPageSize;
    final key = (folderIndex, page);
    final cached = _chatDetailsPages.remove(key);
    if (cached != null && cached.ids.contains(entries[index].id)) {
      _chatDetailsPages[key] = cached;
      return cached.details;
    }

    final start = page * _chatDetailsPageSize;
    final ids = entries
        .skip(start)
        .take(_chatDetailsPageSize)
        .map((chat) => chat.id)
        .toSet();
    final accountId = entries[index].accountId;
    final revision = _chatListRevision;
    final future = chats.getChatListDetails(accountId, ids.toList()).then((
      details,
    ) {
      if (mounted &&
          _profile?.id == accountId &&
          _chatListRevision == revision) {
        final rows = details.values.toList();
        unawaited(_prefetchContactsForChats(rows));
        unawaited(_prefetchPresenceForChats(rows));
      }
      return details;
    });
    _chatDetailsPages[key] = (ids: ids, details: future);
    if (_chatDetailsPages.length > _chatDetailsPageCapacity) {
      _chatDetailsPages.remove(_chatDetailsPages.keys.first);
    }
    return future;
  }

  Widget _emptyFolder(int pageIndex, ColorScheme cs) {
    final l10n = AppLocalizations.of(context)!;
    if (!isDesktopPlatform || !_wide) {
      return Center(
        child: Text(
          l10n.desktopEmptyList,
          style: TextStyle(
            color: cs.onSurface.withValues(alpha: 0.6),
            fontSize: 16,
          ),
        ),
      );
    }
    final folder =
        _folders.isNotEmpty &&
        !FoldersModule.isAllChatsFolder(_folders[pageIndex]);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            widget.archiveMode
                ? Symbols.archive
                : folder
                ? Symbols.folder_open
                : Symbols.forum,
            size: 44,
            color: cs.outline,
            weight: 300,
          ),
          const SizedBox(height: 12),
          Text(
            widget.archiveMode
                ? l10n.desktopArchiveEmpty
                : folder
                ? l10n.desktopFolderEmpty
                : l10n.desktopChatsEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildFolderChatPage(int pageIndex) {
    final chats = _chatsForPageIndex(pageIndex);
    final sc = _folderChatScrollControllers[pageIndex];
    final cs = Theme.of(context).colorScheme;
    final indices = _pageIndices[chats] ??= ChatListIndex(chats);
    final pinnedCount = _isInitialLoading ? 0 : indices.pinnedCount;
    final hasSeparator = pinnedCount > 0 && pinnedCount < chats.length;
    final totalItems = _isInitialLoading
        ? 10
        : chats.length + (hasSeparator ? 1 : 0);
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        if (_currentNavIndex != 0) return false;
        if (!_folderPageController.hasClients) {
          if (pageIndex != _selectedFolderIndex) return false;
        } else {
          final p = _folderPageController.page;
          if (p == null) {
            if (pageIndex != _selectedFolderIndex) return false;
          } else {
            final r = p.round().clamp(0, _folderPageCount - 1);
            if (r != pageIndex) return false;
          }
        }
        return _handleStoriesScrollNotification(n);
      },
      child: CustomScrollView(
        controller: sc,
        physics: _StoriesScrollPhysics(
          blockPositive: _shouldBlockPositiveScroll,
          allowPullOverscrollTop: _allowStoriesPullOverscrollTop,
          parent: const AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (_shouldShowArchiveEntry(pageIndex))
            SliverToBoxAdapter(child: _buildArchiveEntry(cs)),
          if (chats.isEmpty && !_isInitialLoading)
            SliverFillRemaining(
              hasScrollBody: !isDesktopPlatform || !_wide,
              child: _emptyFolder(pageIndex, cs),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (_isInitialLoading) {
                    return ChatShimmerTile(shimmer: _shimmerController);
                  }

                  if (hasSeparator && index == pinnedCount) {
                    return Padding(
                      key: const ValueKey('pinned_divider'),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Divider(
                        height: 1,
                        thickness: 0.5,
                        color: cs.outlineVariant.withValues(alpha: 0.5),
                      ),
                    );
                  }

                  final chatIndex = hasSeparator && index > pinnedCount
                      ? index - 1
                      : index;
                  final entry = chats[chatIndex];
                  return FutureBuilder<Map<int, CachedChat>>(
                    key: ValueKey('chat_${entry.id}'),
                    future: _loadChatDetailsPage(pageIndex, chatIndex, chats),
                    builder: (context, snapshot) {
                      final detailed = snapshot.data?[entry.id];
                      return _buildChatListTile(
                        detailed != null && detailed.accountId == entry.accountId
                            ? detailed
                            : entry,
                      );
                    },
                  );
                },
                childCount: totalItems,
                findChildIndexCallback: (Key key) {
                  if (key is! ValueKey<String>) return null;
                  return indices.indexOf(key.value);
                },
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatListTile(CachedChat chat) {
    final isPinned = (chat.favIndex ?? 0) > 0;
    final selection = _chatSelection(chat);

    if (chat.type == 'DIALOG' && chat.id != 0) {
      final secondId = _dialogPeerId(chat);
      final isVerified =
          ContactCache.isOfficial(secondId) || chat.isOfficial;

      final isPlaceholder = chat.isLastMsgDeleted;
      final previewText = isPlaceholder
          ? 'зайдите в чат для подгрузки'
          : (chat.lastMsgTextOneLine ?? '');
      return _animateChatTile(
        chat.id.toString(),
        _buildChatItem(
          chat,
          selection,
          previewText,
          _formatTime(chat.lastMsgTime),
          presenceUserId: secondId,
          unreadCount: chat.unreadCount,
          hasMention: chat.hasUnreadMention,
          isMuted: chat.isMuted,
          isVerified: isVerified,
          isPinned: isPinned,
          messageItalic: isPlaceholder,
          draft: _draftFor(chat.id),
          ownStatus: _ownStatusFor(chat, isPlaceholder),
          ownRead: chat.lastMsgReadByOthers,
          messageRanges: isPlaceholder
              ? const []
              : chat.lastMsgFormatRanges,
          previewMessageId: isPlaceholder ? null : chat.lastMsgId,
          previewCipherText: isPlaceholder
              ? null
              : chat.lastMsgTextOneLine,
          previewMedia: isPlaceholder ? null : chat.lastMsgMedia,
          titleIcon: chatKindIcon(
            'DIALOG',
            isBot: _isBotDialog(secondId, chat),
          ),
          hasMiniApp: _hasMiniApp(secondId, chat),
        ),
      );
    } else {
      final isPlaceholder = chat.isLastMsgDeleted;
      final isSavedWelcome =
          chat.id == 0 && chat.lastMsgText == _savedWelcomeKey;
      final sender = chat.lastMsgSenderId != null
          ? ContactCache.get(chat.lastMsgSenderId!)
          : null;

      final senderPrefix =
          !isPlaceholder &&
              sender?.isNotEmpty == true &&
              chat.id != 0
          ? "$sender: "
          : "";
      final body = isPlaceholder
          ? 'зайдите в чат для подгрузки'
          : isSavedWelcome
          ? AppLocalizations.of(
              context,
            )!.savedMessagesEmptyPreview
          : (chat.lastMsgTextOneLine ?? '');

      return _animateChatTile(
        chat.id.toString(),
        _buildChatItem(
          chat,
          selection,
          body,
          _formatTime(chat.lastMsgTime),
          unreadCount: chat.unreadCount,
          hasMention: chat.hasUnreadMention,
          isMuted: chat.isMuted,
          isVerified: chat.isOfficial,
          isPinned: isPinned,
          messageItalic: isPlaceholder || isSavedWelcome,
          draft: chat.id == 0 ? null : _draftFor(chat.id),
          ownStatus: _ownStatusFor(chat, isPlaceholder),
          ownRead: chat.lastMsgReadByOthers,
          messageRanges: isPlaceholder || isSavedWelcome
              ? const []
              : chat.lastMsgFormatRanges,
          previewMessageId: isPlaceholder ? null : chat.lastMsgId,
          previewPrefix: senderPrefix,
          previewCipherText: isPlaceholder || isSavedWelcome
              ? null
              : chat.lastMsgText,
          previewMedia: isPlaceholder ? null : chat.lastMsgMedia,
          titleIcon: chat.id == 0
              ? null
              : chatKindIcon(chat.type, isBot: false),
        ),
      );
    }
  }

  Widget _buildChatsTabBody() {
    final list = Listener(
      onPointerDown: (_) {
        _storiesLockdownUntil = DateTime.fromMillisecondsSinceEpoch(0);
      },
      onPointerSignal: (pointerSignal) {
        if (_searchActive) return;
        if (pointerSignal is PointerScrollEvent) {
          if (_shouldBlockPositiveScroll() &&
              pointerSignal.scrollDelta.dy > 0) {
            _storiesLockdownUntil = DateTime.now().add(
              const Duration(milliseconds: 300),
            );
          }
          final ac = _activeChatScrollController();
          if (ac != null && ac.hasClients && ac.offset <= 0) {
            if (pointerSignal.scrollDelta.dy < 0) {
              if (_allowStoriesPullOverscrollTop()) {
                _startStoriesAutoReveal(max(_pullRatio, 0.18));
              }
            } else if (pointerSignal.scrollDelta.dy > 0 && _pullRatio > 0) {
              _startStoriesAutoClose();
            }
          }
        }
      },
      child: _buildChatListContent(),
    );
    if (!isDesktopPlatform || widget.forwardMode || _shareMode) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showRail)
          Padding(
            padding: EdgeInsets.only(
              bottom: AppVisualStyle.isTelegram
                  ? SlidingPillNav.flatHeight
                  : 90,
            ),
            child: DesktopFolderRail(
              folders: _folders,
              selectedId: _selectedFolderId,
              unread: _unreadForFolder,
              onSelect: _selectFolder,
              onRead: _markFolderRead,
            ),
          ),
        Expanded(key: const ValueKey('chat-pages'), child: list),
      ],
    );
  }

  Widget _buildChatListContent() {
    final header = _buildPinnedChatsHeader(context);
    final pages = PageView.builder(
      controller: _folderPageController,
      physics: _folderPageCount <= 1
          ? const NeverScrollableScrollPhysics()
          : const BouncingScrollPhysics(),
      onPageChanged: (i) {
        if (_folders.isEmpty) return;
        if (i < 0 || i >= _folders.length) return;
        setState(() {
          _keyboardChatId = null;
          _selectedFolderId = _folders[i].id;
        });
      },
      itemCount: _folderPageCount,
      itemBuilder: (context, pageIndex) {
        return _buildFolderChatPage(pageIndex);
      },
    );
    Widget layout(Widget body) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: body),
      ],
    );
    if (!_inlineSearch) return layout(pages);
    return SearchPanel(
      searchApi: api,
      embedded: true,
      controller: _searchController,
      focusNode: _searchFocus,
      onChatSelected: (selection) => widget.onChatSelected!(selection),
      onClose: _searchActive ? _closeSearch : null,
      builder: (results) => layout(
        Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _searchActive,
              child: ExcludeFocus(excluding: _searchActive, child: pages),
            ),
            if (_searchActive)
              Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewPaddingOf(context).bottom + 86,
                ),
                child: results,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDockedBottomNav(PillNavGeometry geometry, double bottomInset) {
    final flat = AppVisualStyle.isTelegram;
    final inactiveWidth = geometry.inactiveWidth;
    final bubbleW = geometry.activeWidth - 8;

    double bubbleLeftForIndex(int index) => index * inactiveWidth + 4;

    final minBubbleLeft = bubbleLeftForIndex(0);
    final maxBubbleLeft = bubbleLeftForIndex(3);

    int indexForBubbleLeft(double left) {
      final cx = left + bubbleW / 2;
      var best = 0;
      var bestD = double.infinity;
      for (var i = 0; i < 4; i++) {
        final c = bubbleLeftForIndex(i) + bubbleW / 2;
        final d = (c - cx).abs();
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      return best;
    }

    return AnimatedPositioned(
      duration: AppVisualStyle.motion(300),
      curve: Curves.easeOutCubic,
      left: flat ? 0 : 8,
      right: flat ? 0 : 8,
      bottom: _isSelectionMode
          ? (flat ? -SlidingPillNav.flatHeight - bottomInset : -100)
          : flat
          ? 0
          : bottomInset + 10.0,
      child: RepaintBoundary(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            if (_isSelectionMode) return;
            _navPageAnimController.stop();
            _navPageAnimController.value = 1.0;
            _navDragDx.value = 0;
            setState(() {
              _navDragging = true;
              _navDragBaseLeft = bubbleLeftForIndex(_currentNavIndex);
            });
          },
          onHorizontalDragUpdate: (details) {
            if (!_navDragging) return;
            _navDragDx.value += details.delta.dx;
          },
          onHorizontalDragEnd: (_) {
            if (!_navDragging) return;
            final left = (_navDragBaseLeft + _navDragDx.value).clamp(
              minBubbleLeft,
              maxBubbleLeft,
            );
            final next = indexForBubbleLeft(left);
            _navDragDx.value = 0;
            setState(() {
              _currentNavIndex = next;
              _navDragging = false;
            });
            widget.onSettingsTabChanged?.call(
              next == _chatsNavItems.length - 1,
            );
            if (next == 0) _scheduleInformerPresentation();
          },
          onHorizontalDragCancel: () {
            if (!_navDragging) return;
            _navDragDx.value = 0;
            setState(() {
              _navDragging = false;
            });
          },
          child: ValueListenableBuilder<double>(
            valueListenable: _navDragDx,
            builder: (context, navDragDx, _) {
              final position = _navDragging
                  ? ((_navDragBaseLeft + navDragDx).clamp(
                              minBubbleLeft,
                              maxBubbleLeft,
                            ) -
                            4) /
                        inactiveWidth
                  : _currentNavIndex.toDouble();
              return SlidingPillNav(
                items: _chatsNavItems,
                flat: flat,
                position: position,
                animationDuration: _navDragging
                    ? Duration.zero
                    : AppVisualStyle.motion(350),
                geometry: geometry,
                iconSize: 20,
                labelGap: 4,
                backdropKey: _frostBackdrop,
                onTap: _onNavTabSelected,
                onItemLongPress: (index, pos) {
                  if (index == 3) _openAccountSwitcher(pos);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (widget.archiveMode) {
      return _buildArchiveScaffold(cs);
    }
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (widget.forwardMode) {
              return _getChatsBody();
            }
            if (_shareMode) {
              return Column(
                children: [
                  Expanded(child: _getChatsBody()),
                  _buildShareComposer(cs),
                ],
              );
            }
            final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
            final pageW = constraints.maxWidth;
            final pageH = constraints.maxHeight;
            final tabs = <WidgetBuilder>[
              (_) => _getChatsBody(),
              (_) => const CallsTab(),
              (_) => const ContactsTab(),
              (_) => const SettingsTab(),
            ];
            final telegram = AppVisualStyle.isTelegram;
            final itemCount = _chatsNavItems.length;
            final geometry = telegram
                ? PillNavGeometry.equal(pageW / itemCount, itemCount)
                : PillNavGeometry.fromInnerWidth(pageW - 20, itemCount);
            final inactiveWidth = geometry.inactiveWidth;
            final fabBottom =
                bottomInset + (telegram ? SlidingPillNav.flatHeight + 12 : 90);
            double bubbleLeftForPageT(int index) {
              double lo = 0;
              for (int i = 0; i < index; i++) {
                lo += inactiveWidth;
              }
              return lo + 4;
            }

            return Stack(
              children: [
                if (AppSpectrumBackground.isEnabled)
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _navPageAnimController,
                        _navDragDx,
                      ]),
                      child: const RepaintBoundary(child: SpectrumBackground()),
                      builder: (context, child) {
                        final pageDisplayT = _effectivePageNavRowT(
                          inactiveWidth: inactiveWidth,
                          bubbleLeftForIndex: bubbleLeftForPageT,
                        );
                        return Transform.translate(
                          offset: Offset(
                            -pageDisplayT * pageW * SpectrumTuning.parallax,
                            0,
                          ),
                          child: child,
                        );
                      },
                    ),
                  ),
                if (isDesktopPlatform)
                  Positioned.fill(
                    child: DesktopAppTabs(index: _currentNavIndex, tabs: tabs),
                  )
                else
                  ClipRect(
                    child: SizedBox(
                      width: pageW,
                      height: pageH,
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        maxWidth: pageW * 4,
                        maxHeight: pageH,
                        child: SizedBox(
                          width: pageW * 4,
                          height: pageH,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _navPageAnimController,
                              _navDragDx,
                            ]),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final tab in tabs)
                                  RepaintBoundary(
                                    child: SizedBox(
                                      width: pageW,
                                      height: pageH,
                                      child: Builder(builder: tab),
                                    ),
                                  ),
                              ],
                            ),
                            builder: (context, child) {
                              final pageDisplayT = _effectivePageNavRowT(
                                inactiveWidth: inactiveWidth,
                                bubbleLeftForIndex: bubbleLeftForPageT,
                              );
                              return Transform.translate(
                                offset: Offset(-pageDisplayT * pageW, 0),
                                child: child,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                _buildDockedBottomNav(geometry, bottomInset),
                AnimatedBuilder(
                  animation: Listenable.merge([
                    _fabController,
                    _navPageAnimController,
                  ]),
                  builder: (context, _) {
                    final pageDisplayT = _effectivePageNavRowT(
                      inactiveWidth: inactiveWidth,
                      bubbleLeftForIndex: bubbleLeftForPageT,
                    );
                    final showChatsFab =
                        !_isSelectionMode &&
                        !_searchActive &&
                        (_navDragging || _navPageAnimController.isAnimating
                            ? pageDisplayT < 1.0
                            : _currentNavIndex == 0);
                    final double val = Curves.easeOutCubic.transform(
                      _fabController.value,
                    );
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (_fabController.value > 0)
                          Positioned.fill(
                            child: GestureDetector(
                              onTap: _toggleFab,
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                color: Colors.black.withValues(
                                  alpha: val * 0.2,
                                ),
                              ),
                            ),
                          ),
                        if (showChatsFab) ...[
                          if (_fabController.value > 0)
                            Positioned(
                              right: 20,
                              bottom: fabBottom + 74,
                              child: RepaintBoundary(
                                child: Transform.scale(
                                  scale: val,
                                  alignment: Alignment.bottomRight,
                                  child: Opacity(
                                    opacity: val > 0.5 ? (val - 0.5) * 2 : 0,
                                    child: _buildFabMenu(),
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            right: 20,
                            bottom: fabBottom,
                            child: ValueListenableBuilder<VisualStyle>(
                              valueListenable: AppVisualStyle.current,
                              builder: (context, style, child) =>
                                  ValueListenableBuilder<NavPillStyle>(
                                    valueListenable: AppNavPillStyle.current,
                                    builder: (context, navStyle, child) {
                                      final liquid =
                                          style.glossyChrome &&
                                          NavPillMaterial.isLiquid(navStyle);
                                      final frost =
                                          style.glossyChrome &&
                                          NavPillMaterial.isFrost(navStyle);
                                      return GlossyPill(
                                        onTap: _toggleFab,
                                        color: telegram
                                            ? TelegramPalette.compose(cs)
                                            : frost || liquid
                                            ? AppFrost.glassTint(cs)
                                            : cs.primaryContainer,
                                        blurSigma: frost
                                            ? AppFrost.sigma
                                            : null,
                                        liquid: liquid,
                                        backdropKey: _frostBackdrop,
                                        borderRadius: BorderRadius.circular(28),
                                        elevated: !telegram,
                                        depth: 12,
                                        child: child!,
                                      );
                                    },
                                    child: child,
                                  ),
                              child: SizedBox(
                                width: 56,
                                height: 56,
                                child: Center(
                                  child: Transform.rotate(
                                    angle: val * (pi / 4),
                                    child: Icon(
                                      Symbols.add,
                                      color: telegram
                                          ? cs.onPrimary
                                          : cs.onPrimaryContainer,
                                      size: 28,
                                      weight: 400,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                _buildSelectionActionBar(cs),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildArchiveScaffold(ColorScheme cs) {
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                _buildArchiveAppBar(cs),
                Expanded(child: _buildFolderChatPage(0)),
              ],
            ),
            _buildSelectionActionBar(cs),
          ],
        ),
      ),
    );
  }

  Widget _buildArchiveAppBar(ColorScheme cs) {
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            IconButton(
              icon: Icon(Symbols.arrow_back, color: cs.onSurface),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 4),
            Text(
              AppLocalizations.of(context)!.desktopArchiveTitle,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                fontFamily: displayFontOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _shouldShowArchiveEntry(int pageIndex) {
    if (widget.archiveMode || widget.forwardMode) return false;
    if (_isInitialLoading) return false;
    if (_archivedCount <= 0) return false;
    if (_folders.isEmpty) return pageIndex == 0;
    final allIdx = _folders.indexWhere(
      (f) => FoldersModule.isAllChatsFolder(f),
    );
    return pageIndex == (allIdx >= 0 ? allIdx : 0);
  }

  Widget _buildArchiveEntry(ColorScheme cs) {
    return InkWell(
      onTap: () {
        if (_isSelectionMode) return;
        pushSwipeable(context, (_) => const ChatListScreen(archiveMode: true));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: cs.surfaceContainerHighest,
              child: Icon(
                Symbols.archive,
                color: cs.onSurfaceVariant,
                weight: 500,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.desktopArchiveTitle,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_archivedUnread > 0)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _archivedUnread > 99 ? '99+' : '$_archivedUnread',
                  style: TextStyle(
                    color: cs.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Icon(Symbols.chevron_right, color: cs.outline),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionActionBar(ColorScheme cs) {
    return AnimatedPositioned(
      duration: AppVisualStyle.motion(300),
      curve: Curves.easeOutCubic,
      top: _isSelectionMode ? 0 : -80,
      left: 0,
      right: 0,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: cs.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Builder(
          builder: (_) {
            final selected = _selectedChatObjects();
            final deleteCategory = _selectionDeleteCategoryFor(selected);
            final anyMuted = selected.any((c) => c.isMuted);
            final anyPinned = selected.any((c) => (c.favIndex ?? 0) > 0);
            return Row(
              children: [
                IconButton(
                  icon: Icon(Symbols.arrow_back, color: cs.onSurface),
                  onPressed: _clearSelection,
                ),
                const SizedBox(width: 8),
                Text(
                  _selectedChats.length.toString(),
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (deleteCategory != null)
                  IconButton(
                    icon: Icon(Symbols.delete, color: cs.onSurface),
                    onPressed: _onDeleteTap,
                  ),
                IconButton(
                  icon: Icon(
                    widget.archiveMode ? Symbols.unarchive : Symbols.archive,
                    color: cs.onSurface,
                  ),
                  onPressed: selected.isEmpty ? null : _onArchiveTap,
                ),
                IconButton(
                  icon: Icon(
                    anyPinned ? Symbols.keep_off : Symbols.keep,
                    color: cs.onSurface,
                  ),
                  onPressed: selected.isEmpty ? null : _onPinTap,
                ),
                IconButton(
                  icon: Icon(
                    anyMuted ? Symbols.volume_up : Symbols.volume_off,
                    color: cs.onSurface,
                  ),
                  onPressed: selected.isEmpty ? null : _onMuteTap,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStoriesRow() {
    final previews = storiesModule.previews;
    final me = _profile?.id;
    final selfInfo = _selfOwnerInfo();
    final myIndex = me == null
        ? -1
        : previews.indexWhere((p) => p.owner.ownerId == me);
    final otherIndices = <int>[
      for (var i = 0; i < previews.length; i++)
        if (i != myIndex) i,
    ];
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: otherIndices.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return StorySelfTile(
            preview: myIndex >= 0 ? previews[myIndex] : null,
            selfInfo: selfInfo == null
                ? null
                : StoryOwnerInfo(
                    name: 'Ваша история',
                    avatarUrl: selfInfo.avatarUrl,
                  ),
            onOpen: (center) => _openStories(myIndex < 0 ? 0 : myIndex, center),
            onAdd: _composeStory,
          );
        }
        final gi = otherIndices[index - 1];
        return StoryRing(
          preview: previews[gi],
          onTap: (center) => _openStories(gi, center),
        );
      },
    );
  }

  Future<void> _composeStory() async {
    await showAttachmentSheet(
      context,
      title: 'Новая история',
      onSend: (photos, caption) async {
        if (photos.isEmpty) return;
        final picked = photos.first;
        final isVideo = picked.item.isVideo;
        final file =
            picked.editedFile ??
            picked.item.localFile ??
            await picked.item.originFile();
        if (file == null) {
          if (mounted) {
            showCustomNotification(
              context,
              isVideo ? 'Не удалось открыть видео' : 'Не удалось открыть фото',
            );
          }
          return;
        }
        if (!mounted) return;
        pushSwipeable(
          context,
          (_) => StoryComposerScreen(
            file: file,
            isVideo: isVideo,
            durationMs: picked.item.duration?.inMilliseconds,
          ),
        );
      },
    );
  }

  String _folderChipLabel(ChatFolder f) {
    if (_wideDesktop && FoldersModule.isAllChatsFolder(f)) {
      return AppLocalizations.of(context)!.desktopAllChats;
    }
    final e = f.emoji;
    if (e != null && e.isNotEmpty) return '$e ${f.title}';
    return f.title;
  }

  bool _selectFolder(String folderId) {
    final target = _folders.indexWhere((f) => f.id == folderId);
    if (target < 0) return false;
    if (_searchActive) _closeSearch();
    setState(() {
      _keyboardChatId = null;
      _selectedFolderId = folderId;
    });
    if (_folderPageController.hasClients) {
      final cur = _folderPageController.page?.round() ?? 0;
      if (cur == target) return true;
      if (_wideDesktop) {
        _folderPageController.jumpToPage(target);
        return true;
      }
      if ((target - cur).abs() > 1) {
        final neighbor = target > cur ? target - 1 : target + 1;
        _folderPageController.jumpToPage(neighbor);
      }
      _folderPageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    return true;
  }

  void _markFolderRead(String id) {
    final index = _folders.indexWhere((folder) => folder.id == id);
    if (index >= 0) unawaited(_markAllChatsRead(_chatsForPageIndex(index)));
  }

  Widget _buildFolderChip(ChatFolder folder) {
    final cs = Theme.of(context).colorScheme;
    final folderId = folder.id;
    final isSelected = _selectedFolderId == folderId;
    return GestureDetector(
      onTap: () => _selectFolder(folderId),
      onSecondaryTapUp: _wideDesktop
          ? (details) => showFolderActionSheet(
              context,
              folder: folder,
              position: details.globalPosition,
              onRead: () => _markFolderRead(folderId),
            )
          : null,
      onLongPress: () {
        Haptics.medium();
        showFolderActionSheet(context, folder: folder);
      },
      child: AppVisualStyle.isTelegram
          ? AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? cs.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                _folderChipLabel(folder),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? cs.primary : cs.outline,
                ),
              ),
            )
          : GlossyPill(
              color: isSelected ? cs.primaryContainer : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(50),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              depth: 4,
              child: Center(
                child: Text(
                  _folderChipLabel(folder),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? cs.onPrimaryContainer : cs.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
    );
  }

  String? _draftFor(int chatId) {
    final raw = DraftStore.instance.get(_profile?.id ?? 0, chatId);
    if (raw == null) return null;
    final oneLine = raw.replaceAll('\n', ' ').trim();
    return oneLine.isEmpty ? null : oneLine;
  }

  static const double _ownStatusIconSize = 14;

  String? _ownStatusFor(CachedChat chat, bool isPlaceholder) {
    if (isPlaceholder || chat.id == 0) return null;
    final me = _profile?.id;
    if (me == null || chat.lastMsgSenderId != me) return null;
    return chat.lastMsgStatus ?? 'sent';
  }

  Widget _ownStatusIcon(
    ColorScheme cs,
    String status,
    bool read, {
    required bool active,
  }) {
    final sending = isSendingStatus(status);
    final effective = (read && !sending && status != 'error') ? 'read' : status;
    final visual = messageStatusVisual(
      effective,
      dimColor: AppVisualStyle.isTelegram ? cs.primary : cs.outline,
      readColor: AppVisualStyle.isTelegram ? cs.primary : kReadReceiptBlue,
    );
    final color = active ? cs.primary : visual.color;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: sending
          ? SendingClockIcon(color: color, size: _ownStatusIconSize)
          : Icon(
              visual.icon,
              size: _ownStatusIconSize,
              color: color,
              weight: 400,
            ),
    );
  }

  Widget _animateChatTile(String id, Widget child) {
    return AnimatedChatTile(
      key: ValueKey('chat_$id'),
      id: id,
      revision: _chatListRevision,
      isNew: _enteringChatIds.contains(id),
      child: child,
    );
  }

  Widget _buildPreviewLine(
    ColorScheme cs,
    String message,
    List<FormatRange> messageRanges,
    String? draft,
    bool messageItalic, {
    String prefix = '',
    ChatPreviewMedia? media,
  }) {
    final previewColor = AppVisualStyle.isTelegram
        ? cs.onSurfaceVariant
        : cs.outline;
    if (draft != null) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Черновик: ',
              style: TextStyle(color: cs.error),
            ),
            TextSpan(
              text: draft,
              style: TextStyle(color: previewColor),
            ),
          ],
          style: AppVisualStyle.isTelegram
              ? TelegramTypography.preview.copyWith(fontStyle: FontStyle.italic)
              : const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  fontStyle: FontStyle.italic,
                  height: 1.2,
                ),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return ChatPreviewLine(
      prefix: prefix,
      text: message,
      ranges: messageRanges,
      media: media,
      italic: messageItalic,
      style: AppVisualStyle.isTelegram
          ? TelegramTypography.preview.copyWith(color: previewColor)
          : TextStyle(
              color: previewColor,
              fontSize: 14,
              fontWeight: FontWeight.w400,
              height: 1.2,
            ),
    );
  }

  Widget _countBadge(
    ColorScheme cs,
    String label, {
    required bool muted,
    required bool active,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: active
            ? cs.primary
            : AppVisualStyle.isTelegram
            ? TelegramPalette.badge(cs, muted: muted)
            : muted
            ? cs.surfaceContainerHighest
            : cs.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AppVisualStyle.isTelegram
            ? TelegramTypography.counter.copyWith(color: cs.onPrimary)
            : TextStyle(
                color: muted ? cs.outline : cs.onPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
      ),
    );
  }

  Widget _buildChatItem(
    CachedChat chat,
    DesktopChatSelection selection,
    String message,
    String time, {
    int presenceUserId = 0,
    bool isRead = false,
    int unreadCount = 0,
    bool hasMention = false,
    bool isMuted = false,
    bool isVerified = false,
    bool isPinned = false,
    bool messageItalic = false,
    String? draft,
    String? ownStatus,
    bool ownRead = false,
    List<FormatRange> messageRanges = const [],
    int? previewMessageId,
    String previewPrefix = '',
    String? previewCipherText,
    ChatPreviewMedia? previewMedia,
    IconData? titleIcon,
    bool hasMiniApp = false,
  }) {
    final id = chat.id.toString();
    final name = selection.name;
    final imageUrl = selection.imageUrl;
    final chatType = selection.chatType;
    final base = Theme.of(context).colorScheme;
    final telegram = AppVisualStyle.isTelegram;
    final active =
        telegram && widget.activeChatId == chat.id && !_isSelectionMode;
    final cs = active ? TelegramPalette.activeRow(base) : base;
    final isSelected = _selectedChats.contains(id);
    final isEncrypted = ChatEncryptionStore.instance.isEnabled(
      _profile?.id ?? 0,
      int.tryParse(id) ?? 0,
    );
    final Widget? statusIcon = (ownStatus != null && draft == null)
        ? _ownStatusIcon(cs, ownStatus, ownRead, active: active)
        : null;
    final canDecryptPreview =
        isEncrypted &&
        draft == null &&
        previewMessageId != null &&
        (previewCipherText?.isNotEmpty ?? false);
    final Widget messageLine = canDecryptPreview
        ? DecryptedContent(
            accountId: _profile?.id ?? 0,
            chatId: int.tryParse(id) ?? 0,
            messageId: previewMessageId.toString(),
            cipherText: previewCipherText!,
            builder: (decryption) => switch (decryption?.state) {
              null => _buildPreviewLine(
                cs,
                message,
                messageRanges,
                draft,
                messageItalic,
                prefix: previewPrefix,
                media: previewMedia,
              ),
              MessageDecryptionState.wrongKey => _buildPreviewLine(
                cs,
                'неверный ключ',
                const [],
                draft,
                true,
                prefix: previewPrefix,
              ),
              MessageDecryptionState.decrypted => _buildPreviewLine(
                cs,
                decryption!.plaintext ?? '',
                const [],
                draft,
                messageItalic,
                prefix: previewPrefix,
              ),
            },
          )
        : _buildPreviewLine(
            cs,
            message,
            messageRanges,
            draft,
            messageItalic,
            prefix: previewPrefix,
            media: previewMedia,
          );

    final storyOwnerId = chatType == 'DIALOG'
        ? presenceUserId
        : (int.tryParse(id) ?? 0);
    final story = (_isSelectionMode || widget.forwardMode)
        ? null
        : _storyPreviewFor(storyOwnerId);
    final avatarRadius = story == null ? 24.0 : 20.0;

    final CircleAvatar rawAvatar = CircleAvatar(
      radius: avatarRadius,
      backgroundColor: cs.surfaceContainerHighest,
      backgroundImage: imageUrl.isNotEmpty
          ? chatAvatarProvider(context, imageUrl)
          : null,
      child: imageUrl.isEmpty
          ? Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                color: base.onSurfaceVariant,
                fontSize: story == null ? 20 : 17,
              ),
            )
          : null,
    );

    final Widget avatarCircle = story == null
        ? rawAvatar
        : Builder(
            builder: (avatarContext) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openStoriesForOwner(
                storyOwnerId,
                storyOriginOf(avatarContext),
              ),
              child: StoryAvatarRing(
                diameter: avatarRadius * 2,
                total: story.totalCount,
                read: story.readCount,
                strokeWidth: 2.2,
                ringGap: 4,
                haloWidth: 1.5,
                child: rawAvatar,
              ),
            ),
          );
    return SpringyTap(
      enabled: !telegram,
      key: ValueKey('chat_$id'),
      child: InkWell(
        hoverColor: telegram && !active ? cs.surfaceContainerHigh : null,
        splashFactory: telegram ? NoSplash.splashFactory : null,
        splashColor: telegram ? Colors.transparent : null,
        highlightColor: telegram ? Colors.transparent : null,
        onTap: () {
          if (widget.forwardMode) {
            Navigator.of(context).pop(
              ForwardTarget(
                chatId: chat.id,
                name: name,
                imageUrl: imageUrl,
                chatType: chatType,
              ),
            );
            return;
          }
          if (_shareMode) {
            _toggleShareTarget(id, name);
            return;
          }
          if (_isSelectionMode) {
            _toggleSelection(id);
            return;
          }
          _openChat(selection);
        },
        onLongPress: (widget.forwardMode || _shareMode)
            ? null
            : () => _toggleSelection(id),
        onSecondaryTapUp:
            isDesktopPlatform && !widget.forwardMode && !_shareMode
            ? (details) => _showChatRowMenu(chat, details.globalPosition)
            : null,
        child: AnimatedContainer(
          duration: telegram ? Duration.zero : const Duration(milliseconds: 200),
          color: active
              ? TelegramPalette.selectedChat(base)
              : _keyboardChatId == chat.id && !_isSelectionMode
              ? base.primaryContainer
              : isSelected
              ? cs.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          child: Padding(
            padding: telegram
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    avatarCircle,
                    if (isEncrypted)
                      const Positioned(
                        left: -2,
                        bottom: -2,
                        child: EncryptionLockBadge(size: 18),
                      ),
                    if (isSelected)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: cs.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.surface, width: 2),
                          ),
                          child: Icon(
                            Symbols.check,
                            color: cs.onPrimary,
                            size: 14,
                          ),
                        ),
                      )
                    else if (presenceUserId != 0)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: OnlineDot(
                          userId: presenceUserId,
                          borderColor: cs.surface,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (titleIcon != null) ...[
                                      Icon(
                                        titleIcon,
                                        color: telegram
                                            ? cs.onSurface
                                            : cs.outline,
                                        size: 15,
                                        weight: 500,
                                        fill: 1,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Flexible(
                                      child: Text(
                                        name,
                                        style: telegram
                                            ? TelegramTypography.chatName
                                                  .copyWith(color: cs.onSurface)
                                            : TextStyle(
                                                color: cs.onSurface,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                height: 1.1,
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isVerified) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Symbols.verified,
                                        color: cs.primary,
                                        size: 16,
                                        weight: 600,
                                        fill: 1,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (isMuted) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Symbols.notifications_off,
                                  color: telegram
                                      ? cs.outline
                                      : cs.outlineVariant,
                                  size: 14,
                                  weight: 400,
                                ),
                              ],
                              if (isPinned) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Symbols.keep,
                                  color: telegram
                                      ? cs.outline
                                      : cs.outlineVariant,
                                  size: 14,
                                  weight: 400,
                                ),
                              ],
                              if (telegram) ?statusIcon,
                              const SizedBox(width: 8),
                              Text(
                                time,
                                style: telegram
                                    ? TelegramTypography.time.copyWith(
                                        color: cs.outline,
                                      )
                                    : TextStyle(
                                        color: cs.outline,
                                        fontSize: 12,
                                      ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: ActivitySubtitle(
                                  color: active ? cs.primary : null,
                                  chatId: int.tryParse(id) ?? 0,
                                  group: chatType != 'DIALOG',
                                  child: messageLine,
                                ),
                              ),
                              if (!telegram) ?statusIcon,
                              const SizedBox(width: 8),
                              if (hasMention) ...[
                                _countBadge(
                                  cs,
                                  '@',
                                  muted: isMuted,
                                  active: active,
                                ),
                                const SizedBox(width: 4),
                              ],
                              if (unreadCount > 0)
                                _countBadge(
                                  cs,
                                  unreadCount.toString(),
                                  muted: isMuted,
                                  active: active,
                                )
                              else if (isRead &&
                                  (!telegram || statusIcon == null))
                                Icon(
                                  Symbols.done_all,
                                  color: cs.primary,
                                  size: 16,
                                  weight: 400,
                                ),
                              if (hasMiniApp) ...[
                                const SizedBox(width: 8),
                                _miniAppButton(
                                  cs,
                                  botId: presenceUserId,
                                  chatId: int.tryParse(id) ?? 0,
                                  name: name,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isBotDialog(int contactId, CachedChat chat) {
    if (contactId == 0 || contactId == _profile?.id) return false;
    if (ContactCache.getOptions(contactId)?.contains('BOT') == true)
      return true;
    return chat.options.contains('BOT');
  }

  bool _hasMiniApp(int contactId, CachedChat chat) {
    if (contactId == 0 || widget.forwardMode || _isSelectionMode) return false;
    final options = ContactCache.getOptions(contactId);
    if (options != null && options.any(kMiniAppOptions.contains)) return true;
    return chat.options.any(kMiniAppOptions.contains);
  }

  Widget _miniAppButton(
    ColorScheme cs, {
    required int botId,
    required int chatId,
    required String name,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(
        openMiniApp(context, botId: botId, chatId: chatId, title: name),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: cs.primary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          AppLocalizations.of(context)!.miniAppOpen,
          style: TextStyle(
            color: cs.onPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  void _openAccountSwitcher(Offset point) {
    Haptics.medium();
    final controller = AccountSwitcherController()..attach(point);
    showAccountSwitcher(
      context: context,
      tapPoint: point,
      controller: controller,
      onSelected: (accountId) async {
        controller.dispose();
        if (!mounted) return;
        if (accountId == null) {
          final previousId = await TokenStorage.getActiveAccountId();
          await resetDigitalIdSession();
          try {
            await accountModule.beginAddAccount();
          } catch (_) {}
          if (!mounted) return;
          await Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => LoginScreen(returnToAccountId: previousId),
            ),
            (route) => false,
          );
          return;
        }
        await resetDigitalIdSession();
        try {
          await accountModule.switchAccount(accountId);
        } catch (e) {
          if (!mounted) return;
          showCustomNotification(context, 'Не удалось переключить аккаунт');
          return;
        }
        if (!mounted) return;
        await Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AdaptiveShell()),
          (route) => false,
        );
      },
    );
  }

  Widget _buildFabMenu() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _buildFabMenuItem(
          Symbols.group_add,
          'Создать группу',
          onTap: () {
            _toggleFab();
            showCreateGroupFlow(context);
          },
        ),
        const SizedBox(height: 4),
        _buildFabMenuItem(
          Symbols.campaign,
          'Создать канал',
          onTap: () {
            _toggleFab();
            showCreateChannelFlow(context);
          },
        ),
        const SizedBox(height: 4),
        _buildFabMenuItem(
          Symbols.person_add,
          'Создать контакт',
          onTap: () {
            _toggleFab();
            showAddContactSheet(context);
          },
        ),
        const SizedBox(height: 4),
        _buildFabMenuItem(
          Symbols.create_new_folder,
          'Создать папку',
          onTap: () {
            _toggleFab();
            showFolderEditSheet(context);
          },
        ),
      ],
    );
  }

  Widget _buildFabMenuItem(IconData icon, String title, {VoidCallback? onTap}) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 220,
      child: GlossyPill(
        onTap: onTap,
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(100),
        elevated: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: cs.onSurface, size: 22),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onOverflowMenuSelected(int value) {
    switch (value) {
      case 1:
        _openSavedMessages();
      case 2:
        unawaited(_markAllChatsRead());
    }
  }

  Future<void> _openDownloads() async {
    final record = await pushSwipeable<DownloadRecord>(
      context,
      (_) => const DownloadsScreen(),
    );
    if (record == null || !mounted) return;
    await _openDownloadedMessage(record);
  }

  Future<void> _openDownloadedMessage(DownloadRecord record) async {
    final chatId = record.chatId;
    final messageId = record.messageId;
    if (chatId == null || messageId == null || messageId.isEmpty) return;
    final profile = _profile ?? await AppDatabase.loadActiveProfile();
    if (profile == null || !mounted) return;

    CachedChat? chat;
    for (final item in _chats) {
      if (item.id == chatId) {
        chat = item;
        break;
      }
    }
    if (chat == null) {
      await chats.ensureChatCached(api, profile.id, chatId);
      final cached = await chats.getChat(profile.id, chatId);
      if (cached.isNotEmpty) chat = cached.first;
    }
    if (!mounted) return;

    final selection = DesktopChatSelection(
      accountId: profile.id,
      chatId: chatId,
      name:
          chat?.title ??
          (record.sourceName.trim().isEmpty ? 'Чат' : record.sourceName.trim()),
      imageUrl: chat?.iconUrl ?? '',
      chatType: chat?.type ?? 'CHAT',
      initialMessageId: messageId,
      initialMessageTime: record.messageTime,
    );
    if (widget.onChatSelected != null) {
      widget.onChatSelected!(selection);
      return;
    }
    pushSwipeable(
      context,
      (_) => ChatScreen(
        accountId: selection.accountId,
        chatId: selection.chatId,
        name: selection.name,
        imageUrl: selection.imageUrl,
        chatType: selection.chatType,
        initialMessageId: selection.initialMessageId,
        initialMessageTime: selection.initialMessageTime,
      ),
    );
  }

  void _onSearchFocus() {
    if (_searchFocus.hasFocus && !_searchActive && _inlineSearch) {
      setState(() => _searchActive = true);
    }
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    _searchController.clear();
    setState(() => _searchActive = false);
  }

  void _openSearch() {
    if (_inlineSearch && ModalRoute.isCurrentOf(context) == true) {
      if (_isFabOpen) _toggleFab();
      _onNavTabSelected(0);
      if (_isSelectionMode) _clearSelection();
      _searchFocus.requestFocus();
      return;
    }
    unawaited(_showSearch());
  }

  Future<void> _showSearch() async {
    if (_searchRouteOpen) return;
    _searchRouteOpen = true;
    final selectChat =
        isDesktopPlatform && ModalRoute.isCurrentOf(context) != false
        ? widget.onChatSelected
        : null;
    try {
      final result = await pushSwipeable<DesktopChatSelection>(
        context,
        (_) => SearchScreen(returnChatSelection: selectChat != null),
      );
      if (mounted && result != null) selectChat?.call(result);
    } finally {
      _searchRouteOpen = false;
    }
  }

  Future<void> _showDesktopSettings() async {
    if (_settingsRouteOpen) return;
    _settingsRouteOpen = true;
    try {
      await pushSwipeable<void>(
        context,
        (routeContext) => DesktopEscapeScope(
          onDismiss: () => Navigator.of(routeContext).pop(),
          child: Scaffold(
            appBar: AppBar(
              title: Text(AppLocalizations.of(context)!.notificationsSettings),
            ),
            body: LayoutBuilder(
              builder: (context, constraints) {
                const dividerWidth = 1.0;
                final width = constraints.maxWidth;
                final split = DesktopSettingsPane.canSplit(width, dividerWidth);
                final sidebarWidth = split
                    ? (width * 0.42)
                          .clamp(
                            AdaptivePanes.minPrimaryWidth,
                            min(
                              380.0,
                              width -
                                  DesktopSettingsPane.minSectionWidth -
                                  dividerWidth,
                            ),
                          )
                          .toDouble()
                    : width;
                return DesktopSettingsPane(
                  active: true,
                  builder: (context, pane, open) => AdaptivePanes(
                    split: split,
                    detailOpen: open,
                    primaryWidth: sidebarWidth,
                    dividerWidth: dividerWidth,
                    primary: const SettingsTab(),
                    divider: const VerticalDivider(width: 1),
                    detail: pane,
                  ),
                );
              },
            ),
          ),
        ),
      );
    } finally {
      _settingsRouteOpen = false;
    }
  }

  void _openSavedMessages() {
    CachedChat? self;
    for (final c in _chats) {
      if (c.id == 0) {
        self = c;
        break;
      }
    }
    openChatSelection(
      Navigator.of(context),
      DesktopChatSelection(
        accountId: _profile?.id,
        chatId: 0,
        name: AppLocalizations.of(context)!.desktopSavedMessages,
        imageUrl: self?.iconUrl ?? '',
        chatType: self?.type ?? 'DIALOG',
      ),
    );
  }

  Future<void> _markAllChatsRead([List<CachedChat>? folderChats]) async {
    final p = _profile ?? await AppDatabase.loadActiveProfile();
    if (p == null) return;
    final all =
        folderChats ??
        await chats.getChats(
          p.id,
          includeHidden: KometSettings.showHiddenChats.value,
          listIndexOnly: true,
        );
    final targets = all
        .where((c) => c.unreadCount > 0)
        .where((c) => c.lastMsgId != null)
        .where((c) => !CloudStorageModule.isCloudStorageGroup(c))
        .toList();
    if (targets.isEmpty) {
      if (mounted) {
        showCustomNotification(
          context,
          AppLocalizations.of(context)!.desktopNoUnread,
        );
      }
      return;
    }
    for (final c in targets) {
      await chats.markRead(
        api,
        p.id,
        c.id,
        c.lastMsgId!.toString(),
        c.lastMsgTime ?? 0,
      );
    }
    if (mounted) {
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.desktopReadDone,
      );
    }
  }

  PopupMenuItem<int> _buildPopupMenuItem(
    int value,
    String title,
    IconData icon,
  ) {
    final cs = Theme.of(context).colorScheme;
    return PopupMenuItem<int>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: cs.onSurface, size: 20),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoriesUi extends ChangeNotifier {
  double pullRatio = 0.0;
  bool dockedOpen = false;
  bool overscrollRevealArmed = true;
  bool shouldCollapseSearch = false;

  void notify() => notifyListeners();
}
