import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/state/chat_history.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/data/results.dart';
import 'package:habit_monster/features/chat/chat_controller.dart';
import 'package:habit_monster/features/chat/chat_screen.dart';

import 'game_harness.dart';

/// 챗봇 지난 대화 (기획 2026-12-07-챗봇-이전-대화-보기).
class _SpyRepository extends LocalGameRepository {
  _SpyRepository(super.state);
  final List<String> sentHistory = [];

  @override
  Future<InterpretResult?> interpret({
    required String message,
    required List<(String, String)> history,
    required Map<String, double> draft,
    String? askingHabitId,
    Set<String> askedAgainHabitIds = const {},
  }) {
    sentHistory.addAll([for (final h in history) h.$2]);
    return super.interpret(message: message, history: history, draft: draft, askingHabitId: askingHabitId);
  }
}

class _BrokenStore implements ChatHistoryStore {
  int writes = 0;
  @override
  Future<String?> read(String userId) async => throw StateError('못 읽음');
  @override
  Future<void> write(String userId, String value) async => writes++;
  @override
  Future<void> delete(String userId) async {}
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  setUp(() => ChatController.minThinkTime = Duration.zero);

  test('30일이 지난 것은 버리고, 500줄까지만 둔다', () async {
    final now = DateTime(2026, 12, 7, 12);
    final h = ChatHistory(MemoryChatHistoryStore(), 'u1', clock: () => now);
    await h.save([
      ChatMessage.me('31일 전', at: now.subtract(const Duration(days: 31))),
      for (var i = 0; i < 501; i++) ChatMessage.me('$i', at: now.subtract(const Duration(days: 1))),
    ]);
    final back = (await h.load())!;
    expect(back.length, 500);
    expect(back.first.text, '1');
    expect(back.last.text, '500');
  });

  test('계정마다 따로 보관한다', () async {
    final store = MemoryChatHistoryStore();
    await ChatHistory(store, 'u1').save([ChatMessage.me('내 말')]);
    expect(await ChatHistory(store, 'u2').load(), isEmpty);
  });

  test('말하지 않은 대화는 남기지 않고, 말한 대화는 다시 켜도 남는다 — AI 문맥에는 안 들어간다', () async {
    final store = MemoryChatHistoryStore();
    final first = ChatController(state: GameState.sample(), history: ChatHistory(store, 'u1'));
    await _settle();
    await first.start();
    await _settle();
    expect(store.values['u1'], isNull);

    await first.sendText('어제 한 이야기');
    await _settle();
    first.dispose();

    final state = GameState.sample();
    final repo = _SpyRepository(state);
    final second = ChatController(state: state, repository: repo, history: ChatHistory(store, 'u1'));
    await _settle();
    await second.start();
    expect(second.past.map((m) => m.text), contains('어제 한 이야기'));
    expect(second.messages.map((m) => m.text), isNot(contains('어제 한 이야기')));
    await second.sendText('오늘 말');
    expect(repo.sentHistory, isNot(contains('어제 한 이야기')));
  });

  test('처음부터 다시 시작해도(몬스터 바꾸기) 방금 대화가 남는다', () async {
    final store = MemoryChatHistoryStore();
    final c = ChatController(state: GameState.sample(), history: ChatHistory(store, 'u1'));
    await _settle();
    await c.start();
    await c.sendText('바꾸기 전 말');
    await c.start();
    await c.sendText('바꾼 뒤 말');
    await _settle();
    final texts = (await ChatHistory(store, 'u1').load())!.map((m) => m.text).toList();
    expect(texts.where((t) => t == '바꾸기 전 말'), hasLength(1));
    expect(texts, contains('바꾼 뒤 말'));
  });

  test('저장소를 못 읽으면 덮어쓰지 않고 대화는 계속된다', () async {
    final store = _BrokenStore();
    final c = ChatController(state: GameState.sample(), history: ChatHistory(store, 'u1'));
    await _settle();
    await c.start();
    await c.sendText('안녕');
    await _settle();
    expect(store.writes, 0);
    expect(c.messages.map((m) => m.text), contains('안녕'));
  });

  testWidgets('지난 대화가 날짜 줄과 함께 지금 대화 위에 보인다', (tester) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = GameState.sample();
    final past = DateTime.now().subtract(const Duration(days: 1));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: withGame(
          state,
          ChatScreen(
            controllerBuilder: (s) => ChatController(state: s)
              ..past.add(ChatMessage.me('어제 한 말', at: past)),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('어제 한 말'), findsOneWidget);
    expect(find.textContaining('${past.month}월 ${past.day}일'), findsOneWidget);
    expect(find.textContaining('${DateTime.now().month}월 ${DateTime.now().day}일'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
