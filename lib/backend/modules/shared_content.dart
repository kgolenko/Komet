import '../../core/protocol/opcode_map.dart';
import '../../core/utils/logger.dart';
import '../../models/attachment.dart';
import '../api.dart';

const Map<String, AttachmentType> _attachTypeByName = {
  'PHOTO': AttachmentType.photo,
  'VIDEO': AttachmentType.video,
  'AUDIO': AttachmentType.audio,
  'FILE': AttachmentType.file,
  'SHARE': AttachmentType.share,
};

class SharedMediaItem {
  final String messageId;
  final int chatId;
  final int senderId;
  final int time;
  final MessageAttachment attachment;
  final String? text;

  const SharedMediaItem({
    required this.messageId,
    required this.chatId,
    required this.senderId,
    required this.time,
    required this.attachment,
    this.text,
  });

  String get dedupKey {
    final a = attachment;
    final String tail;
    if (a is PhotoAttachment) {
      tail = 'p${a.photoId ?? a.baseUrl}';
    } else if (a is VideoAttachment) {
      tail = 'v${a.videoId ?? a.baseUrl}';
    } else if (a is FileAttachment) {
      tail = 'f${a.fileId ?? a.name}';
    } else if (a is AudioAttachment) {
      tail = 'a${a.audioId ?? a.fileUrl}';
    } else if (a is ShareAttachment) {
      tail = 's${a.shareId ?? a.url}';
    } else {
      tail = a.hashCode.toString();
    }
    return '$messageId:$tail';
  }
}

class SharedMediaPage {
  final List<SharedMediaItem> items;
  final int total;

  const SharedMediaPage({required this.items, required this.total});

  static const empty = SharedMediaPage(items: [], total: 0);
}

class CommonChatEntry {
  final int id;
  final String type;
  final String title;
  final String? iconUrl;
  final int participantsCount;
  final List<int> participantIds;

  const CommonChatEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.iconUrl,
    required this.participantsCount,
    required this.participantIds,
  });

  factory CommonChatEntry.fromMap(Map<String, dynamic> map) {
    final participants = map['participants'];
    final ids = <int>[];
    if (participants is Map) {
      for (final key in participants.keys) {
        final id = key is int ? key : int.tryParse(key.toString());
        if (id != null) ids.add(id);
      }
    }
    return CommonChatEntry(
      id: (map['id'] as num?)?.toInt() ?? 0,
      type: map['type']?.toString() ?? 'CHAT',
      title: map['title']?.toString() ?? '',
      iconUrl: map['baseIconUrl'] as String?,
      participantsCount:
          (map['participantsCount'] as num?)?.toInt() ?? ids.length,
      participantIds: ids,
    );
  }
}

class ChatMediaFeed {
  final List<SharedMediaItem> items;
  final int total;
  final bool reachedEnd;
  final String? nextCursor;

  const ChatMediaFeed({
    required this.items,
    required this.total,
    required this.reachedEnd,
    required this.nextCursor,
  });
}

class _ChatMediaIndex {
  final List<SharedMediaItem> items = [];
  String? cursor;
  int total = 0;
  bool reachedEnd = false;
  bool started = false;
  String? inFlightCursor;
  Future<ChatMediaFeed>? inFlight;
}

String mediaDedupKey(String messageId, MessageAttachment attachment) {
  if (attachment is PhotoAttachment) {
    return '$messageId:p${attachment.photoId ?? attachment.baseUrl}';
  }
  if (attachment is VideoAttachment) {
    return '$messageId:v${attachment.videoId ?? attachment.baseUrl}';
  }
  return '$messageId:${attachment.hashCode}';
}

class SharedContentModule {
  static const int _mediaIndexPageSize = 60;
  static const int _mediaIndexMaxPages = 40;
  static const int _mediaIndexChatLimit = 4;
  static const int _mediaIndexItemLimit = 300;

  static final Map<int, _ChatMediaIndex> _mediaIndexes = {};
  static int _mediaGeneration = 0;

  final Api _api;

  SharedContentModule(this._api);

  static void clearMediaIndex() {
    _mediaIndexes.clear();
    _mediaGeneration++;
  }

  _ChatMediaIndex _indexFor(int chatId) {
    final index = _mediaIndexes.remove(chatId) ?? _ChatMediaIndex();
    _mediaIndexes[chatId] = index;
    if (_mediaIndexes.length > _mediaIndexChatLimit) {
      _mediaIndexes.remove(_mediaIndexes.keys.first);
    }
    return index;
  }

  Future<ChatMediaFeed?> mediaFeedFor({
    required int chatId,
    required String mediaKey,
    required Future<String?> Function() resolveAnchor,
  }) async {
    final generation = _mediaGeneration;
    final index = _indexFor(chatId);
    final items = {for (final item in index.items) item.dedupKey: item};
    var cursor = index.cursor;
    var reachedEnd = index.reachedEnd;
    var total = index.total;
    for (var page = 0; page < _mediaIndexMaxPages; page++) {
      if (items.containsKey(mediaKey)) {
        return ChatMediaFeed(
          items: List.unmodifiable(items.values),
          total: reachedEnd || total < items.length ? items.length : total,
          reachedEnd: reachedEnd,
          nextCursor: cursor,
        );
      }
      if (reachedEnd) return null;
      final next = await _nextMediaPage(
        chatId,
        index,
        cursor,
        resolveAnchor: resolveAnchor,
      );
      if (generation != _mediaGeneration) return null;
      cursor = next.nextCursor;
      reachedEnd = next.reachedEnd;
      if (next.total > total) total = next.total;
      for (final item in next.items) {
        items.putIfAbsent(item.dedupKey, () => item);
      }
    }
    return null;
  }

  Future<ChatMediaFeed?> loadMoreMedia({
    required int chatId,
    required String afterMessageId,
  }) async {
    final generation = _mediaGeneration;
    final next = await _nextMediaPage(
      chatId,
      _indexFor(chatId),
      afterMessageId,
    );
    return generation == _mediaGeneration ? next : null;
  }

  Future<ChatMediaFeed> _nextMediaPage(
    int chatId,
    _ChatMediaIndex index,
    String? cursor, {
    Future<String?> Function()? resolveAnchor,
  }) async {
    final pending = index.inFlight;
    if (pending != null && index.inFlightCursor == cursor) return pending;
    final task = _loadMediaPage(chatId, index, cursor, resolveAnchor);
    index.inFlight = task;
    index.inFlightCursor = cursor;
    try {
      return await task;
    } finally {
      if (index.inFlight == task) index.inFlight = null;
    }
  }

  Future<ChatMediaFeed> _loadMediaPage(
    int chatId,
    _ChatMediaIndex index,
    String? cursor,
    Future<String?> Function()? resolveAnchor,
  ) async {
    final anchor = cursor ?? await resolveAnchor?.call();
    if (anchor == null || anchor.isEmpty) {
      return const ChatMediaFeed(
        items: [],
        total: 0,
        reachedEnd: true,
        nextCursor: null,
      );
    }

    final initial = cursor == null;
    final page = await fetchMedia(
      chatId: chatId,
      anchorMessageId: anchor,
      attachTypes: const ['PHOTO', 'VIDEO'],
      forward: initial ? _mediaIndexPageSize : 0,
      backward: _mediaIndexPageSize,
    );
    final items = initial
        ? page.items
        : page.items.where((item) => item.messageId != anchor).toList();
    final next = ChatMediaFeed(
      items: items,
      total: page.total,
      reachedEnd: items.isEmpty,
      nextCursor: items.lastOrNull?.messageId,
    );
    if (identical(_mediaIndexes[chatId], index) &&
        ((!index.started && initial) ||
            (index.started && cursor == index.cursor))) {
      _extendIndex(index, next);
    }
    return next;
  }

  void _extendIndex(_ChatMediaIndex index, ChatMediaFeed next) {
    final known = index.items.map((item) => item.dedupKey).toSet();
    final fresh = next.items.where((item) => known.add(item.dedupKey)).toList();
    final space = _mediaIndexItemLimit - index.items.length;
    if (fresh.length > space) {
      final firstExcludedMessage = fresh[space].messageId;
      final end = fresh.indexWhere(
        (item) => item.messageId == firstExcludedMessage,
      );
      fresh.removeRange(end, fresh.length);
    }
    index.items.addAll(fresh);
    if (index.items.isEmpty && !next.reachedEnd) return;
    index.started = true;
    index.cursor = index.items.lastOrNull?.messageId;
    index.reachedEnd = next.reachedEnd;
    if (next.total > index.total) index.total = next.total;
  }

  Future<SharedMediaPage> fetchMedia({
    required int chatId,
    required String anchorMessageId,
    required List<String> attachTypes,
    int forward = 0,
    int backward = 60,
  }) async {
    try {
      final response = await _api.sendRequest(Opcode.chatMedia, {
        'chatId': chatId,
        'messageId': int.tryParse(anchorMessageId) ?? 0,
        'attachTypes': attachTypes,
        'forward': forward,
        'backward': backward,
      });
      if (!response.isOk) return SharedMediaPage.empty;

      final data = response.payload;
      if (data is! Map) return SharedMediaPage.empty;

      final messages = data['messages'];
      if (messages is! List) return SharedMediaPage.empty;

      final wanted = attachTypes
          .map((t) => _attachTypeByName[t])
          .whereType<AttachmentType>()
          .toSet();

      final out = <SharedMediaItem>[];
      for (final m in messages) {
        if (m is! Map) continue;
        final map = Map<String, dynamic>.from(m);
        final id = map['id']?.toString();
        if (id == null) continue;
        final sender = (map['sender'] as num?)?.toInt() ?? 0;
        final time = (map['time'] as num?)?.toInt() ?? 0;
        final text = map['text'] as String?;
        final attaches = map['attaches'];
        if (attaches is! List) continue;
        for (final a in attaches) {
          if (a is! Map) continue;
          final att = MessageAttachment.fromMap(Map<String, dynamic>.from(a));
          if (!wanted.contains(att.type)) continue;
          out.add(
            SharedMediaItem(
              messageId: id,
              chatId: chatId,
              senderId: sender,
              time: time,
              attachment: att,
              text: text,
            ),
          );
        }
      }

      out.sort((a, b) => b.time.compareTo(a.time));
      final total = (data['total'] as num?)?.toInt() ?? out.length;
      return SharedMediaPage(items: out, total: total);
    } catch (e) {
      logger.w('SharedContent.fetchMedia failed: $e');
      return SharedMediaPage.empty;
    }
  }

  Future<List<CommonChatEntry>> fetchCommonChats(int userId) async {
    try {
      final response = await _api.sendRequest(
        Opcode.chatSearchCommonParticipants,
        {
          'userIds': [userId],
        },
      );
      if (!response.isOk) return const [];

      final data = response.payload;
      if (data is! Map) return const [];

      final chats = data['commonChats'];
      if (chats is! List) return const [];

      final out = <CommonChatEntry>[];
      for (final c in chats) {
        if (c is Map) {
          out.add(CommonChatEntry.fromMap(Map<String, dynamic>.from(c)));
        }
      }
      return out;
    } catch (e) {
      logger.w('SharedContent.fetchCommonChats failed: $e');
      return const [];
    }
  }
}
