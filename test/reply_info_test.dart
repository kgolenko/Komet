import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';

void main() {
  for (final (name, rawChatId, currentChatId, isDialog, inThread, expected)
      in <(String, Object?, int, bool, bool, int)>[
        ('omitted chat', null, 42, false, false, 42),
        ('malformed chat', 'invalid', 42, false, false, 42),
        ('zero in a group', 0, 42, false, false, 42),
        ('string zero in a group', '0', 42, false, false, 42),
        ('zero in Saved Messages', 0, 0, true, false, 0),
        ('omitted chat in Saved Messages', null, 0, true, false, 0),
        ('current chat as a string', '42', 42, false, false, 42),
        ('signed variant in a dialog', '-42', 42, true, false, 42),
        ('distinct negative ID in a group', -42, 42, false, false, -42),
        ('different dialog', 73, 42, true, false, 73),
        ('different chat from Saved Messages', 73, 0, true, false, 73),
        ('different ID in a comment thread', 73, 42, false, true, 42),
      ]) {
    test('ReplyInfo normalizes $name', () {
      final reply = ReplyInfo.fromPayload({
        'link': {'type': 'REPLY', 'chatId': ?rawChatId, 'messageId': 123},
      });

      expect(reply?.messageId, '123');
      expect(
        reply?.chatIdFor(
          currentChatId,
          isDialog: isDialog,
          inCommentThread: inThread,
        ),
        expected,
      );
    });
  }
}
