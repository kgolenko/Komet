import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/comments.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/backend/modules/outbox.dart';
import 'package:komet/backend/modules/stickers.dart';
import 'package:komet/core/cache/message_session_cache.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/core/storage/token_storage.dart';
import 'package:komet/frontend/screens/chats/chat/chat_controller.dart';
import 'package:komet/models/attachment.dart';
import 'package:komet/models/chat_preview_media.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TestPathProvider(this.directory);

  final String directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory;
}

class _TestApi extends Api {
  final pushes = StreamController<Packet>.broadcast();
  final requests = <(int, Map<dynamic, dynamic>)>[];
  Packet? response;
  bool online = false;

  @override
  SessionState get state =>
      online ? SessionState.online : SessionState.disconnected;

  Future<Packet> Function()? onRequest;

  @override
  Stream<Packet> get pushStream => pushes.stream;

  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) async {
    requests.add((opcode, payload));
    final handleRequest = onRequest;
    if (handleRequest != null) return handleRequest();
    return response ?? (throw const SocketException('Synthetic offline'));
  }
}

const _account = 501;
const _chat = 502;
const _sourceChat = 503;
const _peer = 504;
const _originalId = '505';
const _caption = 'Synthetic photo caption';

CachedChat _chatRow({int id = _chat, int unread = 0}) => CachedChat(
  id: id,
  accountId: _account,
  type: 'CHAT',
  unreadCount: unread,
  lastMsgId: 510,
  lastMsgTime: 100,
  lastMsgText: 'Synthetic older preview',
  lastEventTime: 100,
  cachedAt: 100,
  dontDisturbUntil: ChatsModule.muteOff,
  isOnline: false,
  seenTime: 0,
  participants: {_account: 10, _peer: 20},
);

CachedMessage _reply(Object? inline, {Object? linkChatId = '$_sourceChat'}) =>
    CachedMessage(
      id: '506',
      accountId: _account,
      chatId: _chat,
      senderId: _peer,
      time: 200,
      payload: {
        'link': {
          'type': 'REPLY',
          'chatId': ?linkChatId,
          'messageId': int.parse(_originalId),
          'message': inline,
        },
      },
    );

CachedMessage _photo({
  String id = 'temp_synthetic_photo',
  int time = 110,
  String? caption,
  int count = 1,
}) => CachedMessage(
  id: id,
  accountId: _account,
  chatId: _chat,
  senderId: _account,
  text: caption,
  time: time,
  status: id.startsWith('temp_') ? 'sending' : 'sent',
  attachments: List.filled(count, const PhotoAttachment()),
);

Future<CachedChat> _preview() async => (await chats.getChats(_account)).single;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _TestApi api;
  late MessagesModule messages;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp(
      'komet_chat_state_',
    );
    final priorProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(directory.path);
    SharedPreferences.setMockInitialValues({});
    await TokenStorage.setActiveAccount(_account);
    await AppDatabase.init();
    await AppDatabase.saveProfile(ProfileData.stub(_account));
    await AppDatabase.saveChats([
      _chatRow(id: _sourceChat).toDbRow()..['in_list'] = 0,
    ]);
    api = _TestApi();
    messages = MessagesModule(api);
    chats.attachGlobalPushHandlers(api);
    addTearDown(() async {
      await api.pushes.close();
      await api.dispose();
      await AppDatabase.close();
      PathProviderPlatform.instance = priorProvider;
      await directory.delete(recursive: true);
    });
  });

  const pending = CachedMessage(
    id: 'temp_601',
    accountId: _account,
    chatId: _chat,
    senderId: _account,
    text: 'Synthetic outgoing',
    time: 120,
    status: 'pending',
  );
  const server = {
    'id': '701',
    'cid': '-601',
    'sender': _account,
    'time': 121,
    'text': 'Synthetic outgoing',
  };

  test(
    'local rows precede the network and a cid settles once on refresh',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      await AppDatabase.saveMessages([pending.toDbRow()]);
      final controller = ChatController(messagesApi: messages)
        ..myId = _account
        ..chatId = _chat;
      final requested = Completer<void>();
      final reply = Completer<Packet>();
      api.onRequest = () {
        requested.complete();
        return reply.future;
      };
      final snapshots = <List<String>>[];
      final loading = controller.loadRemainingHistory(
        onApplyMerged: (page, {markLoaded = false}) {
          controller.mergeLatest(page);
          snapshots.add(controller.messages.map((m) => m.id).toList());
        },
        onLoadingFinished: () {},
        onPreview: () => fail('unexpected preview'),
        onSenderNames: () {},
      );
      await requested.future;
      expect(snapshots, [
        [pending.id],
      ]);
      reply.complete(
        Packet(
          cmd: CmdType.ok,
          payload: {
            'messages': [server, server],
          },
        ),
      );
      await loading;
      expect(snapshots.last, ['701']);
      expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
      controller.persistSessionCache();
      controller.dispose();
      expect(controller.messages, isEmpty);
      expect(controller.isMounted(), isFalse);
      expect(
        MessageSessionCache.get(_account, _chat)!.messages.single.id,
        '701',
      );
      chats.resetForAccountSwitch();
      expect(MessageSessionCache.get(_account, _chat), isNull);
    },
  );

  test(
    'member pages share an in-flight request and invalidate on membership change',
    () async {
      final response = Completer<Packet>();
      api.onRequest = () => response.future;
      final first = chats.getChatMembers(api, _chat);
      final second = chats.getChatMembers(api, _chat);
      expect(api.requests, hasLength(1));
      response.complete(
        Packet(cmd: CmdType.ok, payload: {'members': [], 'marker': 3}),
      );
      expect((await first)?.marker, 3);
      expect(await second, same(await first));
      await chats.getChatMembers(api, _chat);
      expect(api.requests, hasLength(1));
      chats.invalidateMembers(_chat);
      await chats.getChatMembers(api, _chat);
      expect(api.requests, hasLength(2));
      chats.resetForAccountSwitch();
      expect(chats.memberPageCount, 0);
    },
  );

  test(
    'pack lookup shares the request and drops a late response on account change',
    () async {
      final stickers = StickersModule(api);
      addTearDown(stickers.dispose);
      final response = Completer<Packet>();
      api.onRequest = () => response.future;
      final first = stickers.ensureSet(5);
      final second = stickers.ensureSet(5);
      expect(api.requests, hasLength(1));
      stickers.clear();
      response.complete(
        Packet(
          cmd: CmdType.ok,
          payload: {
            'stickerSets': [
              {'id': 5},
            ],
          },
        ),
      );
      expect(await first, isNull);
      expect(await second, isNull);
      expect(stickers.cachedSet(5), isNull);
      expect((await stickers.ensureSet(5))?.id, 5);
      expect(api.requests, hasLength(2));
    },
  );

  test('history replaces a pending row and merges the same cid once', () async {
    await AppDatabase.saveChats([_chatRow().toDbRow()]);
    await AppDatabase.saveMessages([pending.toDbRow()]);
    api.response = Packet(
      cmd: CmdType.ok,
      payload: {
        'messages': [server],
      },
    );
    await chats.applyOutgoing(
      _account,
      _chat,
      messageId: pending.id,
      time: pending.time,
      text: pending.text!,
      status: 'pending',
    );
    final history = await messages.fetchHistory(_account, _chat);
    final preview = await _preview();
    expect(preview.lastMsgId, 701);
    expect(preview.lastMsgStatus, 'sent');
    final controller = ChatController(messagesApi: messages)
      ..messages = [pending]
      ..mergeMessages(history);
    addTearDown(controller.dispose);
    expect(controller.messages.map((m) => m.id), ['701']);
    expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
  });

  test(
    'send accepts a messageId acknowledgement without a message map',
    () async {
      api.response = Packet(cmd: CmdType.ok, payload: {'messageId': 701});
      expect(
        await messages.sendMessage(_account, _chat, 'Synthetic outgoing'),
        '701',
      );
    },
  );

  for (final order in [
    'response then push',
    'push then response',
    'push only',
    'response only',
    'push then rejection',
    'timeout then push',
    'empty response then push',
    'rejection then push',
  ]) {
    test('outgoing message settles once on $order', () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      await AppDatabase.saveMessages([pending.toDbRow()]);
      final controller = ChatController(messagesApi: messages)
        ..myId = _account
        ..chatId = _chat
        ..messages = [pending];
      addTearDown(controller.dispose);
      final subscription = chats.messageEvents.listen((event) {
        if (event is MessageSentEvent) {
          controller.settleOutgoing(event.tempId, event.message);
        }
      });
      addTearDown(subscription.cancel);
      final response = Completer<Packet>();
      api.onRequest = () => response.future;
      final sending = OutboxService.send(messages, pending);
      expect(api.requests.single.$2['message']['cid'], -601);

      Future<void> push() async {
        final event = chats.messageEvents.firstWhere(
          (e) => e is MessageSentEvent && e.message.id == '701',
        );
        api.pushes.add(
          Packet(
            opcode: Opcode.notifMessage,
            payload: {'chatId': _chat, 'message': server},
          ),
        );
        await event.timeout(const Duration(seconds: 3));
      }

      void checkSent() {
        expect(controller.messages.map((m) => m.id), ['701']);
        expect(controller.messages.single.status, 'sent');
        expect(controller.resolveOutgoingId(pending.id), '701');
      }

      if (order.startsWith('push')) {
        await push();
        checkSent();
        expect(await sending.timeout(const Duration(seconds: 2)), '701');
      }
      if (order != 'push only') {
        if (order.contains('rejection')) {
          response.completeError(const PacketError('Synthetic failure'));
        } else if (order == 'timeout then push') {
          response.completeError(TimeoutException('Synthetic timeout'));
        } else {
          response.complete(
            Packet(
              cmd: CmdType.ok,
              payload: {
                if (order != 'empty response then push') 'message': {'id': 701},
              },
            ),
          );
        }
        await sending;
        await Future<void>.delayed(Duration.zero);
      }
      if (order.endsWith('then push')) {
        if (order == 'response then push') checkSent();
        await push();
      }
      checkSent();
      final saved = await AppDatabase.loadMessages(_account, _chat);
      expect(saved.map((row) => row['id']), ['701']);
      expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
      api.onRequest = null;
      api.response = Packet(cmd: CmdType.ok);
      expect(
        await controller.deleteMessages([pending.id], forEveryone: true),
        isTrue,
      );
      expect(api.requests.last.$1, Opcode.msgDelete);
      expect(api.requests.last.$2, {
        'chatId': _chat,
        'messageIds': [701],
        'forMe': false,
        'itemType': 'REGULAR',
      });
    });
  }

  test(
    'local failures and queued messages are removed without a request',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      final failed = pending.copyWith(id: 'temp_602', status: 'error');
      await AppDatabase.saveMessages([pending.toDbRow(), failed.toDbRow()]);
      final controller = ChatController(messagesApi: messages)
        ..myId = _account
        ..chatId = _chat;
      addTearDown(controller.dispose);
      expect(
        await controller.deleteMessages([
          pending.id,
          failed.id,
        ], forEveryone: true),
        isTrue,
      );
      expect(await AppDatabase.loadMessages(_account, _chat), isEmpty);
      expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
      expect(api.requests, isEmpty);
    },
  );

  test('a peer with the same cid cannot confirm an outgoing message', () async {
    await AppDatabase.saveChats([_chatRow().toDbRow()]);
    await AppDatabase.saveMessages([pending.toDbRow()]);
    api.response = Packet(
      cmd: CmdType.ok,
      payload: {
        'messages': [
          {...server, 'sender': _peer},
        ],
      },
    );
    final page = await messages.fetchHistory(_account, _chat);
    expect(page.single.acknowledgedTempId, isNull);
    expect(await AppDatabase.loadPendingMessages(_account), hasLength(1));
  });

  test('retry uses the persisted cid, original reply and formatting', () async {
    await AppDatabase.saveChats([_chatRow().toDbRow()]);
    final reply = pending.copyWith(
      payload: {
        'link': {'type': 'REPLY', 'chatId': _sourceChat, 'messageId': 700},
        'elements': [
          {'type': 'BOLD', 'from': 0, 'length': 3},
        ],
      },
    );
    await AppDatabase.saveMessages([reply.toDbRow()]);
    await OutboxService.send(messages, reply);
    final queued = CachedMessage.fromDbRow(
      (await AppDatabase.loadPendingMessages(_account)).single,
    );
    api.response = Packet(cmd: CmdType.ok, payload: {'messageId': 701});
    await OutboxService.send(messages, queued);
    expect(api.requests, hasLength(2));
    expect(api.requests.first.$2, api.requests.last.$2);
    final wire = api.requests.last.$2['message'];
    expect(wire['cid'], -601);
    expect(wire['link'], reply.payload!['link']);
    expect(wire['elements'], reply.payload!['elements']);
    expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
  });

  test(
    'media, forwards and comments keep the placeholder correlation',
    () async {
      api.response = Packet(
        cmd: CmdType.ok,
        payload: {
          'message': {'id': 701},
        },
      );
      final comments = CommentsModule(api);
      addTearDown(comments.dispose);
      await messages.forwardMessage(
        _chat,
        _sourceChat,
        700,
        tempId: pending.id,
      );
      await messages.sendPhotoMessage(_chat, ['synthetic'], tempId: pending.id);
      await messages.sendAudioMessage(
        _chat,
        'synthetic',
        duration: 5,
        tempId: pending.id,
      );
      await messages.sendVideoMessage(_chat, 'synthetic', tempId: pending.id);
      await messages.sendVideoNoteMessage(
        _chat,
        'synthetic',
        duration: 5,
        tempId: pending.id,
      );
      await messages.sendStickerMessage(_chat, 5, tempId: pending.id);
      await messages.sendContactMessage(_chat, _peer, tempId: pending.id);
      await messages.sendLocationMessage(_chat, 0, 0, tempId: pending.id);
      await messages.sendPollMessage(_chat, 'Synthetic', [
        'A',
        'B',
      ], tempId: pending.id);
      await comments.sendComment(
        _account,
        _chat,
        '706',
        'Synthetic',
        tempId: pending.id,
      );
      for (final request in api.requests) {
        expect(request.$2['message']['cid'], -601);
      }
      await messages.sendFileMessage(_chat, 5, tempId: pending.id);
      expect(api.requests.last.$2['message']['cid'], 601);
      final file = CachedMessage.fromPushPayload(_account, _chat, {
        ...server,
        'cid': 601,
      });
      expect(file.acknowledgedTempId, pending.id);
    },
  );

  test('reconnect checks history before retrying the pending queue', () async {
    await AppDatabase.saveChats([_chatRow().toDbRow()]);
    await AppDatabase.saveMessages([pending.toDbRow()]);
    api.response = Packet(
      cmd: CmdType.ok,
      payload: {
        'messages': [server],
      },
    );
    final outbox = OutboxService.instance;
    outbox.init(api, messages);
    api.online = true;
    await outbox.flush();
    expect(api.requests.map((r) => r.$1), [Opcode.chatHistory]);
    expect(await AppDatabase.loadPendingMessages(_account), isEmpty);
  });

  test('a login snapshot confirms an interrupted send from its cid', () async {
    await AppDatabase.saveChats([_chatRow().toDbRow()]);
    await AppDatabase.saveMessages([
      pending.copyWith(status: 'sending').toDbRow(),
    ]);
    await chats.syncFromLoginPayload(
      {
        'chats': [
          {'id': _chat, 'type': 'CHAT', 'lastMessage': server},
        ],
      },
      _account,
      _account,
    );
    final rows = await AppDatabase.loadMessages(_account, _chat);
    expect(rows.map((row) => row['id']), ['701']);
    expect(rows.single['status'], 'sent');
    expect(rows.single['text'], pending.text);
  });

  test(
    'SQLite history cursors traverse messages with the same timestamp',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      await AppDatabase.saveMessages([
        for (final id in ['601', '602', '603', '604'])
          CachedMessage(
            id: id,
            accountId: _account,
            chatId: _chat,
            senderId: _peer,
            time: 500,
          ).toDbRow(),
      ]);

      final older = await AppDatabase.loadMessagesBefore(
        _account,
        _chat,
        beforeTime: 500,
        beforeId: '603',
      );
      final newer = await AppDatabase.loadMessagesAfter(
        _account,
        _chat,
        afterTime: 500,
        afterId: '602',
        limit: 2,
        onlyVisible: true,
      );

      expect(older.map((row) => row['id']), ['602', '601']);
      expect(newer.map((row) => row['id']), ['603', '604']);
    },
  );

  test(
    'inline edit lookup starts at the latest message when history is detached',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      final older = CachedMessage(
        id: '601',
        accountId: _account,
        chatId: _chat,
        senderId: _account,
        time: 500,
        text: 'Synthetic older draft',
      );
      final recent = CachedMessage(
        id: '602',
        accountId: _account,
        chatId: _chat,
        senderId: _account,
        time: 501,
        text: 'Synthetic latest draft',
      );
      await AppDatabase.saveMessages([older.toDbRow(), recent.toDbRow()]);
      final controller = ChatController()
        ..myId = _account
        ..chatId = _chat
        ..messages = [older]
        ..hasNewerHistory = true;
      addTearDown(controller.dispose);

      expect(controller.editableMessageBefore(null), isNull);
      final previous = await controller.findCachedEditTarget(
        null,
        stillRequested: () => true,
      );
      expect(previous?.id, recent.id);
    },
  );

  test('reply resolves its original from the source chat cache', () async {
    await AppDatabase.saveMessages([
      _photo(id: _originalId).toDbRow()
        ..['chat_id'] = _sourceChat
        ..['text'] = 'Synthetic cached original',
    ]);

    final reply = await messages.resolveReply(_reply({'sender': '$_account'}));

    expect(reply?.messageId, _originalId);
    expect(reply?.chatId, _sourceChat);
    expect(reply?.senderId, _account);
    expect(reply?.previewText(), 'Synthetic cached original');
    expect(reply?.deleted, isFalse);
  });

  for (final linkChatId in [0, '0', null, 'invalid', _sourceChat]) {
    test(
      'reply resolves the current chat original with source $linkChatId',
      () async {
        await AppDatabase.saveChats([_chatRow().toDbRow()]);
        await AppDatabase.saveMessages([
          _photo(id: _originalId).toDbRow()..['text'] = _caption,
        ]);

        final reply = await messages.resolveReply(
          _reply(null, linkChatId: linkChatId),
        );

        expect(reply?.chatId, _chat);
        expect(reply?.previewText(), _caption);
        expect(api.requests, isEmpty);
      },
    );
  }

  test('an unknown source uses the current chat lookup', () async {
    api.onRequest = () async {
      final (opcode, payload) = api.requests.last;
      if (opcode == Opcode.chatInfo) {
        return Packet(cmd: CmdType.ok, payload: {'chats': []});
      }
      expect(payload['chatId'], _chat);
      return Packet(cmd: CmdType.ok, payload: {'messages': []});
    };

    await messages.resolveReply(_reply(null, linkChatId: 599));

    expect(api.requests.map((request) => request.$1), [
      Opcode.msgGet,
      Opcode.chatInfo,
    ]);
  });

  test(
    'reply fetches the exact original once and stores it in SQLite',
    () async {
      final sourceResponse = Packet(
        cmd: CmdType.ok,
        payload: {
          'chatId': _sourceChat,
          'messages': [
            {
              'id': int.parse(_originalId),
              'sender': '$_account',
              'time': 110,
              'text': 'Synthetic server original',
            },
          ],
        },
      );
      api.onRequest = () async => api.requests.last.$2['chatId'] == _sourceChat
          ? sourceResponse
          : Packet(cmd: CmdType.ok, payload: {'messages': []});
      final message = _reply(null);

      final results = await Future.wait([
        messages.resolveReply(message),
        messages.resolveReply(message),
      ]);

      expect(results.map((reply) => reply?.previewText()), [
        'Synthetic server original',
        'Synthetic server original',
      ]);
      expect(api.requests.map((request) => request.$1), [
        Opcode.msgGet,
        Opcode.msgGet,
      ]);
      expect(api.requests.last.$2, {
        'chatId': _sourceChat,
        'messageIds': [int.parse(_originalId)],
      });
      expect(
        (await AppDatabase.loadMessage(
          _account,
          _sourceChat,
          _originalId,
        ))?['text'],
        'Synthetic server original',
      );
    },
  );

  test(
    'reply distinguishes a deleted original from an unavailable one',
    () async {
      final message = _reply(null);
      expect((await messages.resolveReply(message))?.deleted, isFalse);

      api.response = Packet(cmd: CmdType.ok, payload: {'messages': []});
      expect((await messages.resolveReply(message))?.deleted, isFalse);

      api.response = Packet(
        cmd: CmdType.ok,
        payload: {
          'messages': [
            {'id': _originalId, 'status': 'REMOVED'},
          ],
        },
      );
      expect((await messages.resolveReply(message))?.deleted, isTrue);
    },
  );

  test(
    'photo preview appears before ack and survives restart and sparse sync',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      final pending = _photo();
      chats.showPendingPhoto(pending);
      addTearDown(() => chats.removePendingPhoto(pending));

      final optimistic = await _preview();
      expect(optimistic.lastMsgMedia?.kind, ChatPreviewKind.photo);
      expect(optimistic.lastMsgText, 'Фото');
      expect(optimistic.lastMsgStatus, 'sending');
      expect(
        (await AppDatabase.loadChat(_account, _chat)).single['last_msg_id'],
        510,
      );

      await chats.confirmOutgoingPhoto(_photo(id: '511'));
      chats.removePendingPhoto(pending);
      await AppDatabase.close();
      await chats.cacheServerChat({
        'id': _chat,
        'type': 'CHAT',
        'lastMessage': {'id': '511', 'time': 110, 'sender': _account},
      }, _account);

      final confirmed = await _preview();
      expect(confirmed.lastMsgId, 511);
      expect(confirmed.lastMsgText, 'Фото');
      expect(confirmed.lastMsgMedia?.kind, ChatPreviewKind.photo);
      expect(confirmed.lastMsgStatus, 'sent');
    },
  );

  test(
    'photo album keeps caption and prefers the newest active upload',
    () async {
      await AppDatabase.saveChats([_chatRow().toDbRow()]);
      final pending = _photo(caption: _caption, count: 3);
      final later = _photo(id: 'temp_synthetic_later', time: 120);
      chats.showPendingPhoto(pending);
      chats.showPendingPhoto(later);
      addTearDown(() {
        chats.removePendingPhoto(pending);
        chats.removePendingPhoto(later);
      });

      expect((await _preview()).lastMsgText, 'Фото');
      chats.removePendingPhoto(later);

      expect((await _preview()).lastMsgText, _caption);
      await chats.confirmOutgoingPhoto(
        _photo(id: '511', caption: _caption, count: 3),
      );
      await chats.confirmOutgoingPhoto(_photo(id: '509', time: 109));
      chats.removePendingPhoto(pending);

      final confirmed = await _preview();
      expect(confirmed.lastMsgId, 511);
      expect(confirmed.lastMsgText, _caption);
      expect(confirmed.lastMsgMedia?.kind, ChatPreviewKind.photo);
      expect(confirmed.lastMsgMedia?.captioned, isTrue);
    },
  );

  test(
    'a sparse album ack keeps its caption and all photo attachments',
    () async {
      const id = 110 << 16;
      api.response = Packet(
        cmd: CmdType.ok,
        payload: {
          'message': {'id': '$id', 'text': '', 'attaches': []},
        },
      );
      final payload = await messages.sendPhotoMessage(_chat, [
        'synthetic-photo-a',
        'synthetic-photo-b',
        'synthetic-photo-c',
      ], caption: _caption);
      final message = CachedMessage.fromPushPayload(_account, _chat, {
        ...payload!,
        'sender': _account,
      });

      expect(message.id, '$id');
      expect(message.time, 110);
      expect(message.text, _caption);
      expect(message.attachments?.whereType<PhotoAttachment>(), hasLength(3));
      expect(api.requests.single.$1, Opcode.msgSend);
    },
  );

  test(
    'a partial read updates local history count, then confirms it with the server',
    () async {
      await AppDatabase.saveChats([_chatRow(unread: 4).toDbRow()]);
      await AppDatabase.saveMessages([
        const CachedMessage(
          id: '508',
          accountId: _account,
          chatId: _chat,
          senderId: _peer,
          time: 55,
        ).toDbRow(),
      ]);
      api.response = Packet(
        cmd: CmdType.ok,
        payload: {
          'chats': [
            {
              'id': _chat,
              'newMessages': 2,
              'lastMessage': {'time': 100},
              'participants': {'$_account': 80},
            },
          ],
        },
      );
      final events = chats.messageEvents
          .where((event) => event is MessageReadEvent && event.chatId == _chat)
          .cast<MessageReadEvent>()
          .take(2)
          .toList();
      api.pushes.add(
        Packet(
          opcode: Opcode.notifMark,
          payload: {'chatId': _chat, 'userId': _account, 'mark': 80},
        ),
      );

      final updates = await events.timeout(const Duration(seconds: 3));
      expect(updates.map((event) => event.unreadCount), [3, 2]);
      expect(updates.map((event) => event.mark), [80, 80]);
      expect((await _preview()).unreadCount, 2);
      expect(api.requests.single.$1, Opcode.chatInfo);
    },
  );

  test(
    'chat snapshot delivers a read update for a chat that is not open',
    () async {
      await AppDatabase.saveChats([_chatRow(unread: 4).toDbRow()]);
      final event = chats.messageEvents.firstWhere(
        (event) => event is MessageReadEvent,
      );
      api.pushes.add(
        Packet(
          opcode: Opcode.notifChat,
          payload: {
            'chat': {
              'id': _chat,
              'newMessages': 0,
              'lastMessage': {'time': 100},
              'participants': {'$_account': 100},
            },
          },
        ),
      );

      final update =
          await event.timeout(const Duration(seconds: 3)) as MessageReadEvent;
      expect(update.unreadCount, 0);
      expect((await _preview()).unreadCount, 0);
      expect(api.requests, isEmpty);
    },
  );

  test('a remote read survives the ack for a pending local mark', () async {
    await AppDatabase.saveChats([_chatRow(unread: 4).toDbRow()]);
    final sent = Completer<void>();
    final ack = Completer<Packet>();
    api.onRequest = () {
      sent.complete();
      return ack.future;
    };

    final local = chats.markReadUpTo(
      api,
      _account,
      _chat,
      '508',
      60,
      remaining: 3,
    );
    await sent.future.timeout(const Duration(seconds: 3));
    final beforeAck = await _preview();
    expect(beforeAck.unreadCount, 3);
    expect(beforeAck.participants[_account], 60);

    final remote = chats.messageEvents.firstWhere(
      (event) => event is MessageReadEvent && event.chatId == _chat,
    );
    api.pushes.add(
      Packet(
        opcode: Opcode.notifMark,
        payload: {
          'chatId': _chat,
          'userId': _account,
          'mark': 100,
          'unread': 0,
        },
      ),
    );
    final update =
        await remote.timeout(const Duration(seconds: 3)) as MessageReadEvent;
    expect(update.unreadCount, 0);
    expect(update.mark, 100);

    ack.complete(Packet(cmd: CmdType.ok, payload: {'mark': 60, 'unread': 3}));
    await local;
    final stored = await _preview();
    expect(stored.unreadCount, 0);
    expect(stored.participants[_account], 100);
    expect(api.requests.single.$1, Opcode.chatMark);
  });

  test('own read push updates unread count and rejects older marks', () async {
    await AppDatabase.saveChats([_chatRow(unread: 4).toDbRow()]);
    Future<void> sendMark(int userId, int mark, {int? unread}) async {
      final changed = Completer<void>();
      void listener() {
        if (!changed.isCompleted) changed.complete();
      }

      chats.chatsChanged.addListener(listener);
      try {
        api.pushes.add(
          Packet(
            opcode: Opcode.notifMark,
            payload: {
              'chatId': _chat,
              'userId': userId,
              'mark': mark,
              'unread': ?unread,
            },
          ),
        );
        await changed.future.timeout(const Duration(seconds: 3));
      } finally {
        chats.chatsChanged.removeListener(listener);
      }
    }

    await sendMark(_account, 90, unread: 2);
    expect((await _preview()).unreadCount, 2);
    await sendMark(_peer, 110);
    expect((await _preview()).unreadCount, 2);
    await sendMark(_account, 100);
    expect((await _preview()).unreadCount, 0);

    api.pushes.add(
      Packet(
        opcode: Opcode.notifMark,
        payload: {'chatId': _chat, 'userId': _account, 'mark': 90, 'unread': 2},
      ),
    );
    await sendMark(_peer, 120);
    final chat = await _preview();
    expect(chat.unreadCount, 0);
    expect(chat.participants[_account], 100);
    expect(chat.participants[_peer], 120);
  });
}
