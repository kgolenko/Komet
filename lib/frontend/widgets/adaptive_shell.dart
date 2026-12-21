import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_visual_style.dart';
import '../../core/config/debug_test.dart';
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
  final int chatId;
  final String name;
  final String imageUrl;
  final String chatType;
  final bool? channelSubscribed;
  final String? initialMessageId;
  final int? initialMessageTime;

  const DesktopChatSelection({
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
  static const double _maxListWidth = 560;
  static const double _minChatPaneWidth = 360;
  static const double _dividerHitWidth = 10;
  static const double _dividerLineWidth = 1;
  static const String _prefsKey = 'desktop_list_width';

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
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_prefsKey);
    if (saved == null || !mounted) return;
    setState(() {
      _listWidth = saved.clamp(_minListWidth, _maxListWidth);
    });
  }

  Future<void> _persistListWidth() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsKey, _listWidth);
  }

  void _onChatSelected(DesktopChatSelection chat) {
    _chatDetailsKey.currentState?.close();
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

  void _onDrag(double dx, double totalWidth) {
    final maxAllowedByPane = totalWidth - _minDetailWidth - _dividerHitWidth;
    final upperBound = maxAllowedByPane < _maxListWidth
        ? maxAllowedByPane
        : _maxListWidth;
    final lower = _minListWidth;
    final next = (_listWidth + dx).clamp(lower, upperBound);
    if (next == _listWidth) return;
    setState(() => _listWidth = next);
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
            : windowWidth >= AdaptivePanes.desktopBreakpoint;
        if (!split && !isDesktopPlatform) {
          return const ChatListScreen();
        }
        final effectiveListWidth = _listWidth.clamp(
          _minListWidth,
          (totalWidth - _minDetailWidth - _dividerHitWidth).clamp(
            _minListWidth,
            _maxListWidth,
          ),
        );
        final cs = Theme.of(context).colorScheme;
        final chat = switch (_selected) {
          final selected? => ChatScreen(
            key: ValueKey((selected.chatId, selected.initialMessageId)),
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
                  activeChatId: AppVisualStyle.isTelegram && split
                      ? _selected?.chatId
                      : null,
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
                onDragEnd: _persistListWidth,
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
  final Future<void> Function() onDragEnd;

  const _ResizeDivider({
    required this.hitWidth,
    required this.lineWidth,
    required this.color,
    required this.onDrag,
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
              'Выберите чат',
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
