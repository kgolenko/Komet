import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../storage/app_instance.dart';

typedef MacOSNotificationDestination = ({int accountId, int chatId});
typedef MacOSNotificationMessage = ({
  MacOSNotificationDestination target,
  int id,
  int time,
});

String encodeMacOSNotificationPayload(MacOSNotificationDestination target) =>
    '${target.accountId}/${target.chatId}${Uri.encodeComponent(AppInstance.suffix)}';

MacOSNotificationDestination? decodeMacOSNotificationPayload(String? payload) {
  final parts = payload?.split('/');
  if (parts == null || parts.length != 2) return null;
  final suffix = Uri.encodeComponent(AppInstance.suffix);
  if (!parts[1].endsWith(suffix)) return null;
  final accountId = int.tryParse(parts[0]);
  final chatId = int.tryParse(
    parts[1].substring(0, parts[1].length - suffix.length),
  );
  if (accountId == null || accountId <= 0 || chatId == null || chatId == 0) {
    return null;
  }
  return (accountId: accountId, chatId: chatId);
}

String encodeMacOSMessage(MacOSNotificationMessage message) =>
    '${encodeMacOSNotificationPayload(message.target)}/${message.id}/${message.time}';

MacOSNotificationMessage? decodeMacOSMessage(String? payload) {
  final parts = payload?.split('/');
  if (parts == null || parts.length != 4) return null;
  final target = decodeMacOSNotificationPayload('${parts[0]}/${parts[1]}');
  final id = int.tryParse(parts[2]);
  final time = int.tryParse(parts[3]);
  if (target == null || id == null || id <= 0 || time == null || time <= 0) {
    return null;
  }
  return (target: target, id: id, time: time);
}

const macOSReplyAction = 'reply';
const macOSReadAction = 'markRead';

Future<void> handleMacOSAction(
  NotificationResponse response, {
  required int? activeAccountId,
  required Future<void> Function(MacOSNotificationMessage, String) sendReply,
  required Future<void> Function(MacOSNotificationMessage) markRead,
}) async {
  final message = decodeMacOSMessage(response.payload);
  if (message == null || message.target.accountId != activeAccountId) return;
  switch (response.actionId) {
    case macOSReplyAction:
      final text = response.input?.trim();
      if (text != null && text.isNotEmpty) await sendReply(message, text);
    case macOSReadAction:
      await markRead(message);
  }
}

({int count, int? nextExpiry}) macOSUnreadBadge(
  Iterable<({int unread, int mutedUntil})> groups, {
  required bool includeMuted,
  required int now,
}) {
  var count = 0;
  int? nextExpiry;
  for (final group in groups) {
    final until = group.mutedUntil;
    if (includeMuted || (until >= 0 && until <= now)) {
      count += group.unread;
    } else if (until > now && (nextExpiry == null || until < nextExpiry)) {
      nextExpiry = until;
    }
  }
  return (count: count, nextExpiry: nextExpiry);
}
