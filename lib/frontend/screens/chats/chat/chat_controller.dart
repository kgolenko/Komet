import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../backend/modules/chats.dart';
import '../../../../backend/modules/messages.dart';
import '../../../../core/cache/message_session_cache.dart';
import '../../../../core/config/komet_settings.dart';
import '../../../../core/protocol/packet.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/utils/logger.dart';
import '../../../../main.dart';
import 'chat_history_window.dart';

class HistoryGap {
  HistoryGap({
    required this.edgeId,
    required this.edgeTime,
    required this.tailTime,
  });

  String edgeId;
  int edgeTime;
  final int tailTime;
}

class ChatController extends ChangeNotifier {
  ChatController({MessagesModule? messagesApi})
    : _messagesApi = messagesApi ?? messagesModule;

  final MessagesModule _messagesApi;

  static const int historyPageSize = 30;
  static const int historyInitialLimit = 50;
  static const int jumpWindowBefore = 40;
  static const int jumpWindowAfter = 20;
  static const int historyWalkPageSize = 200;
  static const int gapPageSize = 60;

  int chatId = 0;
  int myId = 0;

  List<CachedMessage> messages = [];
  final ValueNotifier<int> messagesRev = ValueNotifier(0);

  bool hasMoreHistory = true;
  bool isLoadingMore = false;
  bool historyKickedOff = false;
  bool hasNewerHistory = false;
  bool isLoadingNewer = false;
  int newerEvictedCount = 0;

  int _historyWindowGeneration = 0;
  final int _cacheGeneration = MessageSessionCache.generation;

  CachedMessage? get oldestPersisted =>
      messages.where((message) => !isLocalChatMessage(message)).firstOrNull;

  CachedMessage? get newestPersisted => messages.reversed
      .where((message) => !isLocalChatMessage(message))
      .firstOrNull;
  bool loadingGap = false;

  final List<HistoryGap> gaps = [];

  bool get hasGap => gaps.isNotEmpty;

  static bool gapFillLeavesViewportInPlace(
    HistoryGap gap,
    int? oldestRenderedTime,
  ) => oldestRenderedTime != null && oldestRenderedTime >= gap.tailTime;

  bool Function() isMounted = () => true;

  Duration? _editTimeout;

  Future<void> loadEditTimeout() async {
    if (myId == 0) return;
    try {
      final info = await AppDatabase.getLoginInfo(myId);
      if (info == null) return;
      final login = jsonDecode(info);
      if (login is! Map) return;
      final server = login['server'];
      final seconds = server is Map ? server['edit-timeout'] : null;
      _editTimeout = seconds is int && seconds > 0
          ? Duration(seconds: seconds)
          : null;
    } catch (error) {
      logger.w('Could not load the message edit timeout: $error');
    }
  }

  bool canEditMessage(CachedMessage message) {
    if (myId == 0 || message.senderId != myId || message.chatId != chatId) {
      return false;
    }
    if (int.tryParse(message.id) == null ||
        message.isControl ||
        message.deleted ||
        message.isDelayed) {
      return false;
    }
    if (message.status == 'sending' || message.status == 'error') return false;
    final timeout = _editTimeout;
    return timeout == null ||
        DateTime.now().millisecondsSinceEpoch - message.time <
            timeout.inMilliseconds;
  }

  CachedMessage? editableMessageBefore(CachedMessage? current) {
    if (current == null && hasNewerHistory) return null;
    final currentIndex = current == null
        ? messages.length
        : messages.lastIndexWhere((message) => message.id == current.id);
    for (var index = currentIndex - 1; index >= 0; index--) {
      final message = messages[index];
      if (_isEditableText(message)) {
        return message;
      }
    }
    return null;
  }

  bool _isEditableText(CachedMessage message) =>
      message.text?.trim().isNotEmpty == true &&
      (message.attachments?.isEmpty ?? true) &&
      canEditMessage(message);

  Future<CachedMessage?> findCachedEditTarget(
    CachedMessage? current, {
    required bool Function() stillRequested,
  }) async {
    if (myId == 0) return null;
    final beforeMessage =
        current != null && !messages.any((message) => message.id == current.id)
        ? current
        : (current == null && hasNewerHistory ? null : oldestPersisted);
    var before = beforeMessage != null
        ? ChatMessageCursor.of(beforeMessage)
        : ChatMessageCursor(DateTime.now().millisecondsSinceEpoch + 1, '');
    final timeout = _editTimeout;
    final cutoff = timeout == null
        ? 0
        : DateTime.now().millisecondsSinceEpoch - timeout.inMilliseconds;
    while (before.time > cutoff && stillRequested()) {
      final page = await loadOlderFromDb(
        before.time,
        true,
        limit: historyInitialLimit,
        beforeId: before.id,
      );
      if (!stillRequested() || page.isEmpty) return null;
      final target = page.where(_isEditableText).firstOrNull;
      if (target != null || page.length < historyInitialLimit) return target;
      final next = ChatMessageCursor.of(page.last);
      if (next.compareTo(before) >= 0) return null;
      before = next;
    }
    return null;
  }

  void bump() {
    messagesRev.value++;
  }

  bool trimToWindow({String? anchorId, bool keepOldest = false}) {
    final window = limitChatHistory(
      messages,
      anchorId: anchorId,
      keepOldest: keepOldest,
    );
    if (identical(window.messages, messages)) return false;
    messages = window.messages;
    if (window.evictedOlder > 0) hasMoreHistory = true;
    if (window.evictedNewer > 0) {
      hasNewerHistory = true;
      newerEvictedCount += window.evictedNewer;
    }
    return true;
  }

  int prependOlder(List<CachedMessage> olderDesc, {String? anchorId}) {
    if (olderDesc.isEmpty) return 0;
    final existing = messages.map((m) => m.id).toSet();
    final toAdd = <CachedMessage>[];
    for (final m in olderDesc.reversed) {
      if (existing.add(m.id)) toAdd.add(m);
    }
    if (toAdd.isEmpty) return 0;
    messages = [...toAdd, ...messages]
      ..sort(
        (a, b) => ChatMessageCursor.of(a).compareTo(ChatMessageCursor.of(b)),
      );
    trimToWindow(anchorId: anchorId, keepOldest: true);
    messagesRev.value++;
    return toAdd.length;
  }

  bool settleOutgoing(String tempId, CachedMessage message) {
    if (message.accountId != myId || message.chatId != chatId) return false;
    final index = messages.indexWhere((m) => m.id == tempId);
    if (index == -1) return false;
    if (message.id == tempId) {
      messages[index] = message;
    } else if (hasNewerHistory || messages.any((m) => m.id == message.id)) {
      messages.removeAt(index);
    } else {
      messages[index] = message;
    }
    return true;
  }

  String resolveOutgoingId(String id) {
    if (!id.startsWith('temp_')) return id;
    return messages.where((m) => m.acknowledgedTempId == id).firstOrNull?.id ??
        id;
  }

  Future<bool> deleteMessages(
    List<String> ids, {
    required bool forEveryone,
  }) async {
    final resolved = ids.map(resolveOutgoingId).toSet();
    final local = resolved.where((id) => id.startsWith('temp_'));
    final server = resolved.where((id) => !id.startsWith('temp_')).toList();
    try {
      if (server.isNotEmpty &&
          !await _messagesApi.deleteMessages(
            chatId,
            server,
            forEveryone: forEveryone,
          )) {
        return false;
      }
      for (final id in local) {
        await AppDatabase.deleteMessage(myId, chatId, id);
      }
      return true;
    } catch (error) {
      logger.w('Could not delete messages: $error');
      return false;
    }
  }

  bool mergeMessages(
    List<CachedMessage> decodedDesc, {
    String? anchorId,
    bool keepOldest = false,
    bool refreshPayload = false,
  }) {
    final byId = <String, CachedMessage>{for (final m in messages) m.id: m};
    var changed = false;
    final confirmed = <String>{
      if (decodedDesc.any(isLocalChatMessage))
        for (final m in messages) ?m.acknowledgedTempId,
      for (final m in decodedDesc) ?m.acknowledgedTempId,
    };
    for (final id in confirmed) {
      if (byId.remove(id) != null) changed = true;
    }
    for (final fresh in decodedDesc) {
      if (confirmed.contains(fresh.id)) continue;
      final old = byId[fresh.id];
      if (old == null) {
        byId[fresh.id] = fresh;
        changed = true;
      } else if (refreshPayload || !_sameMessage(old, fresh)) {
        byId[fresh.id] = fresh;
        changed = true;
      }
    }

    if (!changed) return false;

    messages = byId.values.toList()
      ..sort(
        (a, b) => ChatMessageCursor.of(a).compareTo(ChatMessageCursor.of(b)),
      );
    trimToWindow(anchorId: anchorId, keepOldest: keepOldest);
    messagesRev.value++;
    return true;
  }

  bool mergeLatest(
    List<CachedMessage> page, {
    String? anchorId,
    bool refreshPayload = false,
  }) {
    if (hasNewerHistory || page.isEmpty) return false;
    final newest = newestPersisted;
    if (newest != null &&
        ChatMessageCursor.of(
              page.last,
            ).compareTo(ChatMessageCursor.of(newest)) >
            0) {
      messages = messages.where(isLocalChatMessage).toList();
      hasMoreHistory = true;
    }
    return mergeMessages(
      page,
      anchorId: anchorId,
      refreshPayload: refreshPayload,
    );
  }

  bool _sameMessage(CachedMessage a, CachedMessage b) {
    return a.id == b.id &&
        a.time == b.time &&
        a.status == b.status &&
        a.text == b.text &&
        a.senderId == b.senderId &&
        a.deleted == b.deleted;
  }

  Future<List<CachedMessage>> loadInitialFromDb({
    required bool onlyVisible,
  }) async {
    final rows = await AppDatabase.loadMessages(
      myId,
      chatId,
      limit: historyInitialLimit,
      onlyVisible: onlyVisible,
    );
    return CachedMessage.fromDbRowsAsync(rows);
  }

  Future<List<CachedMessage>> loadOlderFromDb(
    int beforeTime,
    bool onlyVisible, {
    int? limit,
    String? beforeId,
  }) async {
    final rows = await AppDatabase.loadMessagesBefore(
      myId,
      chatId,
      beforeTime: beforeTime,
      beforeId: beforeId,
      limit: limit ?? historyPageSize,
      onlyVisible: onlyVisible,
    );
    return CachedMessage.fromDbRowsAsync(rows);
  }

  Future<List<CachedMessage>> loadGapSliceFromDb(
    int afterTime,
    int beforeTime,
    bool onlyVisible,
  ) async {
    final rows = await AppDatabase.loadMessagesBetween(
      myId,
      chatId,
      afterTime: afterTime,
      beforeTime: beforeTime,
      limit: gapPageSize,
      onlyVisible: onlyVisible,
    );
    return CachedMessage.fromDbRowsAsync(rows);
  }

  Future<List<CachedMessage>> loadWindowFromDb(
    int centerTime,
    bool onlyVisible, {
    required String centerId,
  }) async {
    final rows = await AppDatabase.loadMessagesAround(
      myId,
      chatId,
      centerTime: centerTime,
      centerId: centerId,
      before: jumpWindowBefore,
      after: jumpWindowAfter,
      onlyVisible: onlyVisible,
    );
    return CachedMessage.fromDbRowsAsync(rows);
  }

  Future<bool> loadMessageWindow({
    required String targetId,
    required int targetTime,
  }) async {
    if (myId == 0) return false;
    final onlyVisible = !KometSettings.viewDeleted.value;
    final row = await AppDatabase.loadMessage(myId, chatId, targetId);
    if (!isMounted()) return false;
    final cached = row == null ? null : CachedMessage.fromDbRow(row);
    if (cached?.isRemoved == true) return false;

    final window = cached != null
        ? _pageOnTargetSide(
            await loadWindowFromDb(
              cached.time,
              onlyVisible,
              centerId: targetId,
            ),
            cached.time,
          )
        : await _fetchMessageWindow(targetId, targetTime);
    if (!isMounted() || !window.any((m) => m.id == targetId && !m.isRemoved)) {
      return false;
    }
    final ordered = [...window]
      ..sort(
        (a, b) => ChatMessageCursor.of(b).compareTo(ChatMessageCursor.of(a)),
      );
    final newest = ChatMessageCursor.of(ordered.first);
    final newerRows = await AppDatabase.loadMessagesAfter(
      myId,
      chatId,
      afterTime: newest.time,
      afterId: newest.id,
      limit: 1,
      onlyVisible: onlyVisible,
    );
    if (!isMounted()) return false;

    final previousOldest = oldestPersisted;
    final previousNewest = newestPersisted;
    final reachesPreviousEnd =
        previousNewest == null ||
        newest.compareTo(ChatMessageCursor.of(previousNewest)) >= 0;
    final windowIds = {for (final message in ordered) message.id};
    if (!messages.any((message) => windowIds.contains(message.id))) {
      _historyWindowGeneration++;
      if (cached == null &&
          previousOldest != null &&
          newest.time < previousOldest.time) {
        _markGap(ordered.first, previousOldest);
      }
      hasMoreHistory = true;
      hasNewerHistory = newerRows.isNotEmpty || !reachesPreviousEnd;
      newerEvictedCount = 0;
      messages = messages.where(isLocalChatMessage).toList();
    } else {
      if (previousOldest != null &&
          ChatMessageCursor.of(
                ordered.last,
              ).compareTo(ChatMessageCursor.of(previousOldest)) <
              0) {
        hasMoreHistory = true;
      }
      if (reachesPreviousEnd) {
        hasNewerHistory = newerRows.isNotEmpty;
        if (!hasNewerHistory) newerEvictedCount = 0;
      }
    }
    if (!hasNewerHistory) {
      gaps.removeWhere((gap) => gap.tailTime <= ordered.last.time);
    }
    mergeMessages(ordered, anchorId: targetId);
    persistSessionCache();
    return true;
  }

  List<CachedMessage> _pageOnTargetSide(
    List<CachedMessage> page,
    int targetTime,
  ) {
    if (gaps.isEmpty) return page;
    return page.where((message) {
      return gaps.every((gap) {
        if (targetTime <= gap.edgeTime) return message.time <= gap.edgeTime;
        if (targetTime >= gap.tailTime) return message.time >= gap.tailTime;
        return message.time > gap.edgeTime && message.time < gap.tailTime;
      });
    }).toList();
  }

  Future<List<CachedMessage>> _fetchMessageWindow(
    String targetId,
    int targetTime,
  ) async {
    CachedMessage? original;
    try {
      original = await _messagesApi.getMessageById(myId, chatId, targetId);
    } on PacketError catch (error) {
      if (error is SessionExpiredException || targetTime <= 0) rethrow;
      logger.w('Could not look up the message by ID: $error');
    }
    if (!isMounted() || original?.isRemoved == true) return [];
    final knownTime = original?.time ?? 0;
    final time = knownTime > 0 ? knownTime : targetTime;
    if (time <= 0) return [];
    final fetched = await _messagesApi.fetchHistory(
      myId,
      chatId,
      fromTime: time + 1,
      forward: jumpWindowAfter,
      backward: jumpWindowBefore + 1,
      silent: true,
    );
    if (!isMounted()) return [];
    if (fetched.any((message) => message.id == targetId && message.isRemoved)) {
      return [];
    }
    if (fetched.isNotEmpty && KometSettings.viewDeleted.value) {
      await chats.reconcileDeletedFromFetch(myId, chatId, fetched);
    }
    if (original != null && !fetched.any((message) => message.id == targetId)) {
      final row = await AppDatabase.loadMessage(myId, chatId, targetId);
      if (row != null && CachedMessage.fromDbRow(row).isRemoved) return [];
      return [...fetched, original];
    }
    return fetched;
  }

  void _markGap(CachedMessage edge, CachedMessage tail) {
    gaps.removeWhere((gap) => gap.tailTime == tail.time);
    gaps.add(
      HistoryGap(edgeId: edge.id, edgeTime: edge.time, tailTime: tail.time),
    );
  }

  void _closeGap(HistoryGap gap) {
    gaps.remove(gap);
    if (gaps.isEmpty) persistSessionCache();
  }

  Future<int> fillGapForward(
    HistoryGap gap, {
    String? Function()? beforeApply,
  }) async {
    if (loadingGap || myId == 0 || !gaps.contains(gap)) return 0;
    if (gap.edgeTime <= 0 || gap.tailTime <= gap.edgeTime) {
      _closeGap(gap);
      return 0;
    }

    final generation = _historyWindowGeneration;
    bool isCurrent() => isMounted() && generation == _historyWindowGeneration;
    loadingGap = true;
    try {
      final onlyVisible = !KometSettings.viewDeleted.value;
      var slice = await loadGapSliceFromDb(
        gap.edgeTime,
        gap.tailTime,
        onlyVisible,
      );
      if (!isCurrent()) return 0;

      if (slice.length < gapPageSize) {
        final fetched = await _messagesApi.fetchHistory(
          myId,
          chatId,
          fromTime: gap.edgeTime,
          forward: gapPageSize,
          backward: 0,
        );
        if (!isCurrent()) return 0;
        if (fetched.isNotEmpty && KometSettings.viewDeleted.value) {
          await chats.reconcileDeletedFromFetch(myId, chatId, fetched);
        }
        final refreshed = await loadGapSliceFromDb(
          gap.edgeTime,
          gap.tailTime,
          onlyVisible,
        );
        if (!isCurrent()) return 0;
        if (refreshed.length <= slice.length) {
          if (refreshed.isNotEmpty) {
            mergeMessages(refreshed, anchorId: beforeApply?.call());
          }
          _closeGap(gap);
          return refreshed.length;
        }
        slice = refreshed;
      }

      if (slice.isEmpty) {
        _closeGap(gap);
        return 0;
      }

      mergeMessages(slice, anchorId: beforeApply?.call());

      var edge = slice.first;
      for (final m in slice) {
        if (m.time > edge.time) edge = m;
      }
      gap.edgeId = edge.id;
      gap.edgeTime = edge.time;
      if (edge.time >= gap.tailTime) _closeGap(gap);
      return slice.length;
    } catch (e) {
      logger.e('Error filling history gap: $e');
      return 0;
    } finally {
      loadingGap = false;
    }
  }

  void persistSessionCache() {
    if (myId == 0 ||
        messages.isEmpty ||
        hasNewerHistory ||
        hasGap ||
        _cacheGeneration != MessageSessionCache.generation) {
      return;
    }
    MessageSessionCache.save(
      myId,
      chatId,
      messages,
      reachedStart: !hasMoreHistory,
    );
  }

  Future<void> loadMoreHistory({
    required void Function() onLoadingStarted,
    required void Function(int added) onLoaded,
    required void Function(Object error) onError,
    int? pageSize,
    String? Function()? anchorId,
    bool persist = true,
  }) async {
    final oldest = oldestPersisted;
    if (isLoadingMore || !hasMoreHistory || oldest == null) return;
    isLoadingMore = true;
    onLoadingStarted();

    final size = pageSize ?? historyPageSize;
    final onlyVisible = !KometSettings.viewDeleted.value;

    try {
      var older = await loadOlderFromDb(
        oldest.time,
        onlyVisible,
        limit: size,
        beforeId: oldest.id,
      );

      if (older.length < size) {
        final fetched = await _messagesApi.fetchHistory(
          myId,
          chatId,
          fromTime: oldest.time + 1,
          count: size,
        );
        if (fetched.isNotEmpty) {
          if (KometSettings.viewDeleted.value) {
            await chats.reconcileDeletedFromFetch(myId, chatId, fetched);
          }
          older = await loadOlderFromDb(
            oldest.time,
            onlyVisible,
            limit: size,
            beforeId: oldest.id,
          );
        }
      }

      if (!isMounted() || oldestPersisted?.id != oldest.id) return;
      final added = prependOlder(older, anchorId: anchorId?.call());
      isLoadingMore = false;
      if (added == 0) hasMoreHistory = false;
      if (persist) persistSessionCache();
      onLoaded(added);
    } catch (e) {
      logger.e('Error loading more history: $e');
      onError(e);
    } finally {
      isLoadingMore = false;
    }
  }

  Future<int> loadNewerHistory({
    required String? Function() beforeApply,
  }) async {
    final newest = newestPersisted;
    if (!hasNewerHistory || isLoadingNewer || newest == null) return 0;
    isLoadingNewer = true;
    try {
      final pendingGap = gaps
          .where(
            (gap) => gap.edgeTime <= newest.time && newest.time < gap.tailTime,
          )
          .firstOrNull;
      if (pendingGap != null) {
        final added = await fillGapForward(
          pendingGap,
          beforeApply: beforeApply,
        );
        if (added > 0 || gaps.contains(pendingGap)) return added;
      }

      final rows = await AppDatabase.loadMessagesAfter(
        myId,
        chatId,
        afterTime: newest.time,
        afterId: newest.id,
        limit: historyPageSize + 1,
        onlyVisible: !KometSettings.viewDeleted.value,
      );
      final page = await CachedMessage.fromDbRowsAsync(
        rows.take(historyPageSize).toList(),
      );
      if (!isMounted() || newestPersisted?.id != newest.id) return 0;
      final anchor = beforeApply();
      hasNewerHistory = rows.length > historyPageSize;
      if (!hasNewerHistory) newerEvictedCount = 0;
      mergeMessages(page, anchorId: anchor);
      persistSessionCache();
      return page.length;
    } catch (error) {
      logger.w('Could not load newer chat history: $error');
      return 0;
    } finally {
      isLoadingNewer = false;
    }
  }

  Future<bool> restoreLatest() async {
    if (!hasNewerHistory) return true;
    final cursor = newestPersisted?.id;
    final page = await loadInitialFromDb(
      onlyVisible: !KometSettings.viewDeleted.value,
    );
    if (!isMounted() || page.isEmpty) return false;
    if (!hasNewerHistory) return true;
    if (newestPersisted?.id != cursor) return false;
    hasNewerHistory = false;
    newerEvictedCount = 0;
    hasMoreHistory = true;
    final latestWindow = _pageOnTargetSide(page, page.first.time);
    messages = messages.where(isLocalChatMessage).toList();
    gaps.clear();
    _historyWindowGeneration++;
    mergeMessages(latestWindow);
    persistSessionCache();
    return true;
  }

  Future<void> loadRemainingHistory({
    required void Function(List<CachedMessage> decoded, {bool markLoaded})
    onApplyMerged,
    required void Function() onLoadingFinished,
    required void Function() onPreview,
    required void Function() onSenderNames,
  }) async {
    final onlyVisible = !KometSettings.viewDeleted.value;
    final generation = _historyWindowGeneration;
    bool current() =>
        isMounted() &&
        generation == _historyWindowGeneration &&
        _cacheGeneration == MessageSessionCache.generation;

    final fullDecoded = await loadInitialFromDb(onlyVisible: onlyVisible);
    if (!current()) return;
    onApplyMerged(fullDecoded);

    final cachedRows = await AppDatabase.loadChat(myId, chatId);
    if (!current()) return;
    final preview =
        cachedRows.isEmpty || !AppDatabase.chatRowIsInList(cachedRows.first);
    if (preview) {
      onPreview();
      if (cachedRows.isEmpty) {
        await chats.ensureChatCached(api, myId, chatId);
        if (!current()) return;
      }
      await chats.subscribeChat(api, chatId);
      if (!current()) return;
    }

    if (fullDecoded.isNotEmpty &&
        !fullDecoded.any(isLocalChatMessage) &&
        chats.wasHistoryFetched(chatId)) {
      if (isMounted()) {
        onLoadingFinished();
      }
      onSenderNames();
      return;
    }

    try {
      final serverMessages = await _messagesApi.fetchHistory(myId, chatId);
      if (!current()) return;
      chats.markHistoryFetched(chatId);
      if (KometSettings.viewDeleted.value) {
        await chats.reconcileDeletedFromFetch(myId, chatId, serverMessages);
      }
      final updatedDecoded = await loadInitialFromDb(onlyVisible: onlyVisible);
      if (!current()) return;
      onApplyMerged(updatedDecoded, markLoaded: true);
      unawaited(chats.reconcileLastMessageIfPlaceholder(myId, chatId));
      onSenderNames();
    } catch (e) {
      logger.e('Error fetching history: $e');
      if (isMounted()) {
        onLoadingFinished();
      }
    }
  }

  @override
  void dispose() {
    isMounted = () => false;
    _historyWindowGeneration++;
    messages = [];
    gaps.clear();
    messagesRev.dispose();
    super.dispose();
  }
}
