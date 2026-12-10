import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/frontend/screens/chats/chat/mention_panel_controller.dart';

void main() {
  testWidgets('preloads members and filters queries without loading pages', (
    tester,
  ) async {
    var value = TextEditingValue.empty;
    final requestedMarkers = <int>[];
    final secondPage = Completer<ChatMembersPage>();
    final panel = MentionPanelController(
      vsync: const TestVSync(),
      enabled: () => true,
      selfId: () => 1,
      valueOf: () => value,
      onSelected: (_, _) {},
      loadMembers: (marker, count) async {
        requestedMarkers.add(marker);
        if (marker != 0) return secondPage.future;
        return const ChatMembersPage(
          marker: 7,
          members: [
            ChatMemberEntry(id: 1, name: 'Mira Self', presenceStatus: 0),
            ChatMemberEntry(id: 2, name: 'Rowan Member', presenceStatus: 0),
            ChatMemberEntry(
              id: 3,
              name: 'Mira Contact',
              presenceStatus: 0,
              isContact: true,
            ),
          ],
        );
      },
    );
    addTearDown(panel.dispose);

    void type(String text) {
      value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      panel.update();
    }

    await panel.preload();
    expect(panel.anim.isDismissed, isTrue);
    expect(requestedMarkers, [0]);

    type('@');
    expect(panel.matches.value.map((candidate) => candidate.id), [3, 2]);
    type('@mIRa');
    expect(panel.matches.value.map((candidate) => candidate.id), [3]);
    type('@zen');
    expect(panel.matches.value, isEmpty);
    expect(requestedMarkers, [0]);

    final loading = panel.loadMore();
    secondPage.complete(
      const ChatMembersPage(
        marker: 7,
        members: [
          ChatMemberEntry(id: 4, name: 'Zen Member', presenceStatus: 0),
        ],
      ),
    );
    await loading;
    expect(panel.matches.value.single.id, 4);
    expect(panel.hasMore, isFalse);
    expect(requestedMarkers, [0, 7]);
    await tester.pumpAndSettle();
  });

  testWidgets('a request finishing after disposal is ignored', (tester) async {
    final page = Completer<ChatMembersPage>();
    final panel = MentionPanelController(
      vsync: const TestVSync(),
      enabled: () => true,
      selfId: () => 1,
      valueOf: () => TextEditingValue.empty,
      onSelected: (_, _) {},
      loadMembers: (_, _) => page.future,
    );
    final loading = panel.preload();
    panel.dispose();
    page.complete(const ChatMembersPage(marker: 0, members: []));
    await loading;
    expect(tester.takeException(), isNull);
  });
}
