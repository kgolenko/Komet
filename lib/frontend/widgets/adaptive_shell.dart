import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/config/app_visual_style.dart';
import '../../l10n/app_localizations.dart';
import '../../core/config/debug_test.dart';
import '../../core/config/persisted_setting.dart';
import '../../core/storage/app_instance.dart';
import '../../core/utils/update_checker.dart';
import '../screens/chats/chat_list_screen.dart';
import '../screens/chats/chat_screen.dart';
import 'adaptive_panes.dart';
import 'desktop_chat_details.dart';
import 'desktop_detail_pane.dart';
import 'desktop_settings_pane.dart';
import 'desktop_shortcuts.dart';
import 'desktop_zoom.dart';
import 'update_dialog.dart';

class AdaptiveShell extends StatefulWidget {
  const AdaptiveShell({super.key});

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class DesktopChatSelection {
  final int? accountId;
  final int chatId;
  final String name;
  final String imageUrl;
  final String chatType;
  final bool? channelSubscribed;
  final String? initialMessageId;
  final int? initialMessageTime;

  const DesktopChatSelection({
    this.accountId,
    required this.chatId,
    required this.name,
    required this.imageUrl,
    required this.chatType,
    this.channelSubscribed,
    this.initialMessageId,
    this.initialMessageTime,
  });
}

class _AdaptiveShellState extends State<AdaptiveShell> {
  static const double _defaultListWidth = 380;
  static const double _minListWidth = AdaptivePanes.minPrimaryWidth;
  static const double _maxListWidth = 480;
  static const double _minChatPaneWidth = 420;
  static const double _dividerHitWidth = 10;
  static const double _dividerLineWidth = 1;
  final _widthSetting = PersistedSetting<double>(
    prefKey: 'desktop_list_width${AppInstance.suffix}',
    defaultValue: _defaultListWidth,
    read: (prefs, key) => prefs.getDouble(key),
    write: (prefs, key, value) async {
      await prefs.setDouble(key, value);
    },
    sanitize: (value) => value.isFinite
        ? value.clamp(_minListWidth, _maxListWidth)
        : _defaultListWidth,
  );

  double _listWidth = _defaultListWidth;
  DesktopChatSelection? _selected;
  bool _settingsTabActive = false;
  final _listFocus = FocusScopeNode(debugLabel: 'Desktop chat list');
  var _chatDetailsKey = GlobalKey<DesktopDetailPaneState>();

  double get _minDetailWidth => _settingsTabActive
      ? DesktopSettingsPane.minSectionWidth
      : _minChatPaneWidth;

  @override
  void initState() {
    super.initState();
    _loadListWidth();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCheckUpdate());
  }

  @override
  void dispose() {
    _listFocus.dispose();
    super.dispose();
  }

  Future<void> _maybeCheckUpdate() async {
    if (DebugTest.enabled) return;
    final update = await UpdateChecker.check();
    if (update == null || !mounted) return;
    await showUpdateDialog(context, update);
  }

  Future<void> _loadListWidth() async {
    final saved = await _widthSetting.load();
    if (mounted && saved != _listWidth) setState(() => _listWidth = saved);
  }

  void _resetListWidth() {
    setState(() => _listWidth = _defaultListWidth);
    unawaited(_widthSetting.save(_listWidth));
  }

  void _onChatSelected(DesktopChatSelection chat) {
    if (_settingsTabActive) ChatListScreen.selectTab(0);
    if (chat.imageUrl.isNotEmpty) {
      unawaited(
        precacheImage(
          CachedNetworkImageProvider(
            chat.imageUrl,
            maxWidth: 144,
            maxHeight: 144,
          ),
          context,
        ),
      );
    }
    setState(() {
      if (_selected?.chatId != chat.chatId ||
          _selected?.initialMessageId != chat.initialMessageId) {
        _chatDetailsKey = GlobalKey<DesktopDetailPaneState>();
      }
      _selected = chat;
    });
  }

  void _closeChat() {
    setState(() => _selected = null);
    if (!isDesktopPlatform) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selected == null) _listFocus.requestFocus();
    });
  }

  double _boundedWidth(double width, double totalWidth) {
    final maxWidth = math.min(
      totalWidth * 0.45,
      totalWidth - _minDetailWidth - _dividerHitWidth,
    );
    return width.clamp(
      _minListWidth,
      maxWidth.clamp(_minListWidth, _maxListWidth),
    );
  }

  void _onDrag(double dx, double totalWidth) {
    final current = _boundedWidth(_listWidth, totalWidth);
    final next = _boundedWidth(current + dx, totalWidth);
    if (next != current) setState(() => _listWidth = next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final windowWidth =
            DesktopZoom.windowWidthOf(context) ?? constraints.maxWidth;
        final totalWidth = constraints.maxWidth;
        final split = _settingsTabActive
            ? DesktopSettingsPane.canSplit(totalWidth, _dividerHitWidth)
            : windowWidth >= AdaptivePanes.desktopBreakpoint &&
                  totalWidth >=
                      _minListWidth + _dividerHitWidth + _minChatPaneWidth;
        if (!split && !isDesktopPlatform) {
          return const ChatListScreen();
        }
        final effectiveListWidth = _boundedWidth(_listWidth, totalWidth);
        final cs = Theme.of(context).colorScheme;
        final chat = switch (_selected) {
          final selected? => ChatScreen(
            key: ValueKey((selected.chatId, selected.initialMessageId)),
            accountId: selected.accountId,
            chatId: selected.chatId,
            name: selected.name,
            imageUrl: selected.imageUrl,
            chatType: selected.chatType,
            channelSubscribed: selected.channelSubscribed,
            initialMessageId: selected.initialMessageId,
            initialMessageTime: selected.initialMessageTime,
            embedded: true,
            onClose: _closeChat,
          ),
          null => _EmptyChatPane(colorScheme: cs),
        };
        return DesktopSettingsPane(
          active: _settingsTabActive,
          builder: (context, settingsPane, settingsOpen) => Scaffold(
            backgroundColor: cs.surface,
            body: AdaptivePanes(
              split: split,
              detailOpen:
                  settingsOpen || (!_settingsTabActive && _selected != null),
              primaryWidth: effectiveListWidth,
              dividerWidth: _dividerHitWidth,
              primary: FocusScope(
                node: _listFocus,
                child: ChatListScreen(
                  activeChatId: split ? _selected?.chatId : null,
                  onCloseChat: _closeChat,
                  onChatSelected: _onChatSelected,
                  onSettingsTabChanged: isDesktopPlatform
                      ? (active) => setState(() => _settingsTabActive = active)
                      : null,
                ),
              ),
              divider: _ResizeDivider(
                hitWidth: _dividerHitWidth,
                lineWidth: _dividerLineWidth,
                color: AppVisualStyle.isTelegram
                    ? cs.outlineVariant
                    : cs.outlineVariant.withValues(alpha: 0.35),
                onDrag: (dx) => _onDrag(dx, totalWidth),
                onDragEnd: () => _widthSetting.save(_listWidth),
                onReset: _resetListWidth,
              ),
              detail: Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: _settingsTabActive,
                    child: ExcludeFocus(
                      excluding: _settingsTabActive,
                      child: TickerMode(
                        enabled: !_settingsTabActive,
                        child: DesktopChatDetails(
                          paneKey: _chatDetailsKey,
                          wide: split,
                          active: _selected != null,
                          chat: chat,
                        ),
                      ),
                    ),
                  ),
                  settingsPane,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResizeDivider extends StatefulWidget {
  final double hitWidth;
  final double lineWidth;
  final Color color;
  final ValueChanged<double> onDrag;
  final VoidCallback onReset;
  final Future<void> Function() onDragEnd;

  const _ResizeDivider({
    required this.hitWidth,
    required this.lineWidth,
    required this.color,
    required this.onDrag,
    required this.onReset,
    required this.onDragEnd,
  });

  @override
  State<_ResizeDivider> createState() => _ResizeDividerState();
}

class _ResizeDividerState extends State<_ResizeDivider> {
  bool _hovering = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final highlight = _dragging || _hovering;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onReset,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) async {
          setState(() => _dragging = false);
          await widget.onDragEnd();
        },
        onHorizontalDragCancel: () => setState(() => _dragging = false),
        child: SizedBox(
          width: widget.hitWidth,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: widget.lineWidth,
              color: highlight
                  ? cs.primary.withValues(alpha: 0.6)
                  : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyChatPane extends StatelessWidget {
  final ColorScheme colorScheme;

  const _EmptyChatPane({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppVisualStyle.isTelegram
          ? colorScheme.surfaceContainerLowest
          : colorScheme.surfaceContainerLow,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.chat_bubble,
              size: 56,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              weight: 300,
            ),
            const SizedBox(height: 14),
            Text(
              AppLocalizations.of(context)!.desktopSelectChat,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
