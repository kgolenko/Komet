import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../main.dart';
import '../../../l10n/app_localizations.dart';
import '../../../backend/api.dart';
import '../../../backend/modules/chats.dart';
import '../../../backend/modules/contacts.dart';
import '../../../backend/modules/messages.dart' show ContactCache;
import '../../../core/storage/app_database.dart';
import '../../../core/utils/debouncer.dart';
import '../../../core/utils/names.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/desktop_shortcuts.dart';
import '../../widgets/komet_avatar.dart';
import '../../widgets/small_spinner.dart';
import '../contacts/open_contact_profile.dart';
import 'chat_navigation.dart';

typedef _SearchSection = ({String title, List<_SearchResult> results});

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.returnChatSelection = false});

  final bool returnChatSelection;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _openChat(DesktopChatSelection chat) {
    if (widget.returnChatSelection) {
      Navigator.of(context).pop(chat);
      return;
    }
    openChatSelection(Navigator.of(context), chat);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SearchPanel(
      searchApi: api,
      controller: _controller,
      focusNode: _focusNode,
      onChatSelected: _openChat,
      onClose: () => Navigator.of(context).pop(),
      builder: (results) => Scaffold(
        backgroundColor: cs.surface,
        appBar: AppBar(
          backgroundColor: cs.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 0,
          leading: IconButton(
            icon: Icon(Symbols.arrow_back, color: cs.onSurface),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: TextField(
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            style: TextStyle(color: cs.onSurface, fontSize: 16),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Поиск',
              hintStyle: TextStyle(color: cs.outline, fontSize: 16),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          actions: [
            if (_controller.text.trim().isNotEmpty)
              IconButton(
                icon: Icon(Symbols.close, color: cs.onSurfaceVariant),
                onPressed: () {
                  _controller.clear();
                  _focusNode.requestFocus();
                },
              ),
          ],
        ),
        body: results,
      ),
    );
  }
}

class InlineSearchField extends StatelessWidget {
  const InlineSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            textInputAction: TextInputAction.search,
            style: TextStyle(color: cs.onSurface, fontSize: 15),
            decoration: InputDecoration.collapsed(
              hintText: onClose == null ? hint : 'Поиск',
              hintStyle: TextStyle(color: cs.outline, fontSize: 15),
            ),
          ),
        ),
        if (onClose != null)
          IconButton(
            icon: Icon(Symbols.close, color: cs.outline, size: 20),
            onPressed: onClose,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          ),
      ],
    );
  }
}

class SearchPanel extends StatefulWidget {
  const SearchPanel({
    super.key,
    this.embedded = false,
    required this.searchApi,
    required this.controller,
    required this.focusNode,
    required this.onChatSelected,
    required this.onClose,
    required this.builder,
  });

  final bool embedded;
  final Api searchApi;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<DesktopChatSelection> onChatSelected;
  final VoidCallback? onClose;
  final Widget Function(Widget results) builder;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _debounce = Debouncer(const Duration(milliseconds: 300));
  int _seq = 0;
  late final Future<ProfileData?> _profile;
  int? _accountId;
  String _query = '';

  bool _loading = false;
  List<_SearchSection> _sections = const [];
  List<_SearchResult> _results = const [];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _profile = AppDatabase.loadActiveProfile();
    widget.controller.addListener(_onChanged);
    _onChanged();
  }

  @override
  void didUpdateWidget(SearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
      _onChanged();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _debounce.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onChanged() {
    final query = widget.controller.text.trim();
    if (_query == query) return;
    final token = ++_seq;
    _debounce.cancel();
    setState(() {
      _query = query;
      _loading = query.isNotEmpty;
      _sections = const [];
      _results = const [];
      _selectedIndex = 0;
    });
    if (query.isNotEmpty) _debounce.run(() => _runSearch(query, token));
  }

  Future<void> _runSearch(String query, int token) async {
    final accountId = (await _profile)?.id;
    if (!mounted || token != _seq) return;
    _accountId = accountId;
    final phoneQuery = _phoneCandidate(query);
    final results = await Future.wait([
      accountId == null
          ? Future.value(const <Map<String, dynamic>>[])
          : AppDatabase.searchContacts(accountId, query),
      accountId == null
          ? Future.value(const <Map<String, dynamic>>[])
          : AppDatabase.searchChatsByTitle(accountId, query),
      chats.searchMessages(widget.searchApi, query),
      chats.searchPublic(widget.searchApi, query),
      phoneQuery == null
          ? Future<PhoneLookupResult?>.value(null)
          : ContactsModule.findByPhone(widget.searchApi, phoneQuery),
    ]);

    if (!mounted || token != _seq) return;

    final localChats = results[1] as List<Map<String, dynamic>>;
    final messages = results[2] as List<MessageSearchHit>;
    final localChatIds = localChats.map((c) => c['id'] as int).toSet();
    final public = (results[3] as List<ChatSearchHit>)
        .where((c) => !localChatIds.contains(c.id))
        .toList();

    var meta = <int, Map<String, dynamic>>{};
    if (accountId != null && messages.isNotEmpty) {
      final ids = messages.map((m) => m.chatId).toSet().toList();
      final rows = await AppDatabase.loadChatsByIds(accountId, ids);
      meta = {for (final r in rows) r['id'] as int: r};
      if (!mounted || token != _seq) return;
    }

    final phoneResult = results[4] as PhoneLookupResult?;
    final contacts = results[0] as List<Map<String, dynamic>>;
    final sections = <_SearchSection>[
      if (phoneResult != null)
        (
          title: 'По номеру',
          results: [
            _SearchResult(
              name: _phoneResultName(phoneResult),
              imageUrl: phoneResult.avatarUrl,
              subtitle: query,
              onTap: () => _openContact(
                phoneResult.id,
                _phoneResultName(phoneResult),
                phoneResult.avatarUrl,
              ),
            ),
          ],
        ),
      if (contacts.isNotEmpty)
        (
          title: 'Контакты',
          results: [
            for (final row in contacts)
              _SearchResult(
                name: _contactName(row),
                imageUrl: row['base_url'] as String?,
                subtitle: '+${row['phone']}',
                onTap: () => _openContact(
                  row['id'] as int,
                  _contactName(row),
                  row['base_url'] as String?,
                ),
              ),
          ],
        ),
      if (localChats.isNotEmpty)
        (title: 'Чаты', results: localChats.map(_localChatResult).toList()),
      if (messages.isNotEmpty)
        (
          title: 'Сообщения',
          results: [
            for (final hit in messages) _messageResult(hit, meta[hit.chatId]),
          ],
        ),
      if (public.isNotEmpty)
        (title: 'Глобальный поиск', results: public.map(_chatResult).toList()),
    ];
    setState(() {
      _sections = sections;
      _results = sections.expand((section) => section.results).toList();
      _loading = false;
    });
  }

  KeyEventResult _handleNavigation(FocusNode node, KeyEvent event) {
    if (!widget.focusNode.hasFocus ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final composing = widget.controller.value.composing;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent &&
          _results.isNotEmpty &&
          ModalRoute.isCurrentOf(context) != false) {
        _results[_selectedIndex].onTap();
      }
      return KeyEventResult.handled;
    }
    if (_results.isEmpty) return KeyEventResult.ignored;
    final direction = switch (key) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (direction == 0) return KeyEventResult.ignored;

    final selected = (_selectedIndex + direction).clamp(0, _results.length - 1);
    if (_selectedIndex != selected) setState(() => _selectedIndex = selected);
    _revealSelection();
    return KeyEventResult.handled;
  }

  double get _headerHeight => 22 + MediaQuery.textScalerOf(context).scale(16);

  double get _resultHeight {
    final textScaler = MediaQuery.textScalerOf(context);
    return max(64, 18 + textScaler.scale(20) + textScaler.scale(18));
  }

  void _revealSelection() {
    if (!_scrollController.hasClients) return;
    var rows = 0;
    var headers = 0;
    for (final section in _sections) {
      headers++;
      rows += section.results.length;
      if (_selectedIndex < rows) break;
    }
    final position = _scrollController.position;
    final top = _headerHeight * headers + _resultHeight * _selectedIndex;
    final bottom = top + _resultHeight;
    final offset = position.pixels;
    final target = top < offset
        ? top
        : max(offset, bottom - position.viewportDimension);
    if (target != offset) {
      position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
  }

  String _contactName(Map<String, dynamic> row) {
    final id = row['id'];
    if (id is int) {
      final cached = ContactCache.get(id);
      if (cached != null && cached.isNotEmpty) return cached;
    }
    return displayName(
      row['first_name'],
      row['last_name'],
      fallback: '+${row['phone']}',
    );
  }

  String _phoneResultName(PhoneLookupResult result) {
    return ContactCache.get(result.id) ?? result.name ?? 'User #${result.id}';
  }

  ({String name, String? avatar, String type}) _chatIdentity(
    int chatId,
    String? type,
    String? title,
    String? iconUrl,
  ) {
    final fallbackType = type ?? 'CHAT';
    if (chatId == 0) {
      return (name: 'Избранное', avatar: iconUrl, type: fallbackType);
    }
    final me = _accountId ?? 0;
    final peer = me == 0 ? 0 : chatId ^ me;
    if ((type != null && type != 'DIALOG') || peer <= 0) {
      return (name: title ?? '', avatar: iconUrl, type: fallbackType);
    }
    final cachedName = ContactCache.get(peer);
    final cachedAvatar = ContactCache.getAvatar(peer);
    final known = cachedName != null && cachedName.isNotEmpty;
    return (
      name: known ? cachedName : (title ?? ''),
      avatar: (cachedAvatar != null && cachedAvatar.isNotEmpty)
          ? cachedAvatar
          : iconUrl,
      type: known ? 'DIALOG' : fallbackType,
    );
  }

  void _openChat(
    int chatId,
    String name,
    String? avatarUrl,
    String type, {
    String? messageId,
    int? messageTime,
  }) {
    widget.onChatSelected(
      DesktopChatSelection(
        accountId: _accountId,
        chatId: chatId,
        name: name,
        imageUrl: avatarUrl ?? '',
        chatType: type,
        initialMessageId: messageId,
        initialMessageTime: messageTime,
      ),
    );
  }

  Future<void> _openContact(int id, String name, String? avatarUrl) async {
    if (!widget.embedded || usesDesktopProfileDialog(context)) {
      return openContactDialogProfile(
        context,
        accountId: _accountId,
        contactId: id,
        name: name,
        avatarUrl: avatarUrl,
      );
    }
    final token = _seq;
    final chatId = await resolveContactDialogId(_accountId, id);
    if (mounted && token == _seq) _openChat(chatId, name, avatarUrl, 'DIALOG');
  }

  String? _phoneCandidate(String query) {
    if (!RegExp(r'^[+\d\s\-()]+$').hasMatch(query)) return null;
    final digits = query.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.length < 5) return null;
    return query;
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.builder(_buildBody(Theme.of(context).colorScheme));
    return DesktopShortcuts(
      onEscape: () {
        if (widget.onClose == null) return false;
        widget.onClose!();
        return true;
      },
      child: isDesktopPlatform
          ? Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _handleNavigation,
              child: content,
            )
          : content,
    );
  }

  Widget _buildBody(ColorScheme cs) {
    if (_query.isEmpty) {
      return _buildHint(
        cs,
        Symbols.search,
        AppLocalizations.of(context)!.desktopSearchPrompt,
      );
    }
    if (_loading) return const Center(child: SmallSpinner(size: 36));
    if (_results.isEmpty) {
      return _buildHint(
        cs,
        Symbols.search_off,
        AppLocalizations.of(context)!.desktopSearchEmpty,
      );
    }
    final desktop = isDesktopPlatform;
    final headerHeight = _headerHeight;
    final resultHeight = _resultHeight;
    final children = <Widget>[];
    var index = 0;
    for (final section in _sections) {
      children.add(_sectionHeader(cs, section.title));
      for (final result in section.results) {
        children.add(
          _ResultTile(
            result: result,
            selected: desktop && index == _selectedIndex,
          ),
        );
        index++;
      }
    }
    return ListView.builder(
      key: ValueKey(_query),
      controller: desktop ? _scrollController : null,
      padding: const EdgeInsets.only(bottom: 16),
      keyboardDismissBehavior: desktop
          ? ScrollViewKeyboardDismissBehavior.manual
          : ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: children.length,
      itemExtentBuilder: desktop
          ? (index, _) =>
                children[index] is _ResultTile ? resultHeight : headerHeight
          : null,
      itemBuilder: (context, index) => children[index],
    );
  }

  _SearchResult _chatResult(ChatSearchHit hit) => _SearchResult(
    name: hit.title ?? '',
    imageUrl: hit.avatarUrl,
    subtitle: hit.subtitle,
    onTap: () => _openChat(hit.id, hit.title ?? '', hit.avatarUrl, hit.type),
  );

  _SearchResult _localChatResult(Map<String, dynamic> row) {
    final chatId = row['id'] as int;
    final identity = _chatIdentity(
      chatId,
      (row['type'] as String?) ?? 'CHAT',
      row['title'] as String?,
      row['icon_url'] as String?,
    );
    return _SearchResult(
      name: identity.name,
      imageUrl: identity.avatar,
      onTap: () =>
          _openChat(chatId, identity.name, identity.avatar, identity.type),
    );
  }

  _SearchResult _messageResult(
    MessageSearchHit hit,
    Map<String, dynamic>? meta,
  ) {
    final identity = _chatIdentity(
      hit.chatId,
      meta?['type'] as String?,
      meta?['title'] as String?,
      meta?['icon_url'] as String?,
    );
    final name = identity.name.isEmpty ? 'Чат' : identity.name;
    return _SearchResult(
      name: name,
      imageUrl: identity.avatar,
      subtitle: hit.text?.trim(),
      onTap: () => _openChat(
        hit.chatId,
        name,
        identity.avatar,
        identity.type,
        messageId: widget.embedded || isDesktopPlatform ? hit.messageId : null,
        messageTime: widget.embedded || isDesktopPlatform ? hit.time : null,
      ),
    );
  }

  Widget _sectionHeader(ColorScheme cs, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
    child: Text(
      title,
      style: TextStyle(
        color: cs.primary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _buildHint(ColorScheme cs, IconData icon, String text) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 48, color: cs.outline),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
        ),
      ],
    ),
  );
}

class _SearchResult {
  final String name;
  final String? imageUrl;
  final String? subtitle;
  final VoidCallback onTap;

  const _SearchResult({
    required this.name,
    required this.onTap,
    this.imageUrl,
    this.subtitle,
  });
}

class _ResultTile extends StatelessWidget {
  final _SearchResult result;
  final bool selected;

  const _ResultTile({required this.result, required this.selected});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = result.name;
    final sub = result.subtitle?.trim();
    return Semantics(
      selected: isDesktopPlatform ? selected : null,
      child: Ink(
        color: selected ? cs.primaryContainer : null,
        child: InkWell(
          onTap: result.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                KometAvatar(name: name, size: 48, imageUrl: result.imageUrl),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name.isEmpty ? 'Без названия' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected
                              ? cs.onPrimaryContainer
                              : cs.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (sub != null && sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
