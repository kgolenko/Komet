import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../backend/modules/chats.dart' show ChatMembersPage;

class MentionCandidate {
  final int id;
  final String name;
  final String? avatarUrl;
  final bool isContact;

  const MentionCandidate({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.isContact = false,
  });

  @override
  bool operator ==(Object other) =>
      other is MentionCandidate &&
      other.id == id &&
      other.name == name &&
      other.avatarUrl == avatarUrl &&
      other.isContact == isContact;

  @override
  int get hashCode => Object.hash(id, name, avatarUrl, isContact);
}

class MentionQuery {
  final int start;
  final int end;
  final String text;

  const MentionQuery({
    required this.start,
    required this.end,
    required this.text,
  });
}

MentionQuery? mentionQueryAt(String text, int cursor) {
  if (cursor <= 0 || cursor > text.length) return null;
  const maxQueryLength = 32;

  var index = cursor - 1;
  while (index >= 0) {
    final code = text.codeUnitAt(index);
    if (code == 0x40) break;
    if (code == 0x20 || code == 0x0A || code == 0x09) return null;
    if (cursor - index > maxQueryLength) return null;
    index--;
  }
  if (index < 0) return null;
  if (index > 0) {
    final before = text.codeUnitAt(index - 1);
    if (before != 0x20 && before != 0x0A && before != 0x09) return null;
  }

  return MentionQuery(
    start: index,
    end: cursor,
    text: text.substring(index + 1, cursor),
  );
}

class MentionPanelController {
  MentionPanelController({
    required TickerProvider vsync,
    required this.loadMembers,
    required this.enabled,
    required this.selfId,
    required this.valueOf,
    required this.onSelected,
  }) {
    anim = AnimationController(
      vsync: vsync,
      duration: const Duration(milliseconds: 200),
    );
  }

  static const int _pageSize = 50;

  final Future<ChatMembersPage?> Function(int marker, int count) loadMembers;
  final bool Function() enabled;
  final int Function() selfId;
  final TextEditingValue Function() valueOf;
  final void Function(MentionCandidate candidate, MentionQuery query)
  onSelected;

  late final AnimationController anim;
  final ValueNotifier<List<MentionCandidate>> matches = ValueNotifier(const []);
  final ValueNotifier<bool> loadingMore = ValueNotifier(false);

  final List<({MentionCandidate candidate, String searchName})> _members = [];
  final Set<int> _seen = {};
  int _marker = 0;
  bool _end = false;
  bool _disposed = false;
  bool _preloaded = false;
  bool _visible = false;
  MentionQuery? _query;
  String? _lastSearch;
  int? _lastSelfId;

  bool get hasMore => !_end;

  Future<void> preload() async {
    if (!_preloaded) await loadMore();
  }

  void update() {
    final query = enabled() ? _queryAt(valueOf()) : null;
    _query = query;
    if (query == null) {
      _setVisible(false);
      return;
    }

    final search = query.text.toLowerCase();
    final me = selfId();
    if (_lastSearch != search || _lastSelfId != me) {
      _lastSearch = search;
      _lastSelfId = me;
      _match(search, me);
    }

    _setVisible(matches.value.isNotEmpty || hasMore);
  }

  void select(MentionCandidate candidate) {
    final query = _query;
    if (query == null || !matches.value.contains(candidate)) return;
    onSelected(candidate, query);
  }

  MentionQuery? _queryAt(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;
    return mentionQueryAt(value.text, selection.baseOffset);
  }

  void _match(String search, int me) {
    final contacts = <MentionCandidate>[];
    final others = <MentionCandidate>[];
    for (final member in _members) {
      final candidate = member.candidate;
      if (candidate.id == me || !member.searchName.contains(search)) continue;
      (candidate.isContact ? contacts : others).add(candidate);
    }
    final found = [...contacts, ...others];
    if (!listEquals(matches.value, found)) matches.value = found;
  }

  Future<void> loadMore() async {
    if (_disposed || !enabled() || loadingMore.value || _end) return;
    loadingMore.value = true;
    try {
      final page = await loadMembers(_marker, _pageSize);
      if (_disposed || page == null) return;
      _preloaded = true;
      for (final member in page.members) {
        final name = member.fullName ?? member.name;
        if (name == null || name.isEmpty || member.blocked) continue;
        if (!_seen.add(member.id)) continue;
        final candidate = MentionCandidate(
          id: member.id,
          name: name,
          avatarUrl: member.avatarUrl,
          isContact: member.isContact,
        );
        _members.add((candidate: candidate, searchName: name.toLowerCase()));
      }

      _end = page.members.isEmpty || page.marker == _marker;
      _marker = page.marker;
      _lastSearch = null;
      update();
    } finally {
      if (!_disposed) loadingMore.value = false;
    }
  }

  void _setVisible(bool show) {
    if (show == _visible) return;
    _visible = show;
    if (show) {
      anim.forward();
    } else {
      anim.reverse();
    }
  }

  void dispose() {
    _disposed = true;
    anim.dispose();
    matches.dispose();
    loadingMore.dispose();
  }
}
