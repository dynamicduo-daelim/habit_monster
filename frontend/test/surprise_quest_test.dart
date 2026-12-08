import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/api/api_client.dart';
import 'package:habit_monster/core/state/game_repository.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/http_game_repository.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/core/state/surprise_seen.dart';
import 'package:habit_monster/data/models.dart';
import 'package:habit_monster/features/home/quest_tab.dart';
import 'package:habit_monster/features/home/surprise_popup.dart';
import 'package:habit_monster/features/shell/main_shell.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Tokens implements TokenSource {
  @override
  String? accessToken = 'access';
  @override
  Future<void> refreshOnce() async {}
}

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

Quest _q(String code, {String title = '퀘스트', int progress = 0, int target = 1, QuestStatus status = QuestStatus.inProgress, String? mid, String? mname}) =>
    Quest(
      code: code,
      title: title,
      progress: progress,
      target: target,
      rewardGold: 3,
      status: status,
      targetMonsterId: mid,
      targetMonsterName: mname,
    );

/// 시연 저장소에 깜짝 퀘스트만 더한 것 — 서버가 `surprise`를 줄 때와 같은 흐름을 만든다.
class _SurpriseRepo extends LocalGameRepository {
  _SurpriseRepo(super.state, this.q);
  final Quest q;
  @override
  Future<QuestBoard> loadQuests() async {
    state.applySurprise(q);
    return QuestBoard(enabled: true, daily: state.demoDailyQuests(), weekly: state.demoWeeklyQuests(), surprise: q);
  }
}

/// 가방 퀘스트 탭 · 깜짝 퀘스트 알림 (기획 2026-12-03-퀘스트-화면).
void main() {
  setUp(() => SurpriseSeen.store = MemorySurpriseSeenStore());

  group('가기 ▶ 목적지', () {
    test('코드별 목적지 · 버튼 글자', () {
      expect(questGoOf(_q('SURPRISE_COOKIE')), QuestGo.bagItems);
      expect(questGoOf(_q('SURPRISE_BUY_POTION')), QuestGo.shop);
      expect(questGoOf(_q('SURPRISE_MOVE')), QuestGo.bagMonsters);
      expect(questGoOf(_q('SURPRISE_PARTNER')), QuestGo.partner);
      // 조건 깜짝 10종 (명세 v14)
      expect({
        for (final c in ['LONELY', 'GLOOMY', 'ONE_STEP', 'HEAVY_WALLET', 'EMPTY_SPOT', 'PARTNER_TODAY', 'UNKNOWN_SHADOW', 'PARTNER_WORD', 'FAMILY', 'UNLOCK'])
          c: questGoOf(_q('COND_$c')),
      }, {
        'LONELY': QuestGo.field,
        'GLOOMY': QuestGo.feed,
        'ONE_STEP': QuestGo.feed,
        'HEAVY_WALLET': QuestGo.shop,
        'EMPTY_SPOT': QuestGo.bagMonsters,
        'PARTNER_TODAY': QuestGo.partner,
        'UNKNOWN_SHADOW': QuestGo.dex,
        'PARTNER_WORD': QuestGo.field,
        'FAMILY': QuestGo.field,
        'UNLOCK': QuestGo.dex,
      });
      expect(questGoOf(_q('SURPRISE_EXPLORE')), QuestGo.explore);
      expect(questGoOf(_q('SURPRISE_DEX_VIEW')), QuestGo.dex);
      expect(questGoOf(_q('SURPRISE_PET_TWO')), QuestGo.field);
      expect(questGoOf(_q('DAILY_PET')), QuestGo.field);
      expect(questGoOf(_q('DAILY_CHECKIN')), QuestGo.habits);
      expect(questGoOf(_q('DAILY_TIMER')), QuestGo.timer);
      expect(questGoOf(_q('WEEKLY_ATTEND', title: 'x')), QuestGo.field); // weekly 표시가 없으면 필드
      expect(questGoLabel(_q('SURPRISE_BUY_POTION')), '상점 가기 ▶');
      expect(questGoLabel(_q('COND_LONELY', mid: '7', mname: '불토끼')), '불토끼에게 가기 ▶');
    });
  });

  test('깜짝 · 조건 깜짝 20종은 할 일 설명이 있고, 일일 · 주간은 없다', () {
    const codes = [
      'SURPRISE_PET_TWO', 'SURPRISE_COOKIE', 'SURPRISE_EXPLORE', 'SURPRISE_MOVE', 'SURPRISE_PARTNER',
      'SURPRISE_BUY_POTION', 'SURPRISE_TALK_THREE', 'SURPRISE_PLAY', 'SURPRISE_DRAG_TWO', 'SURPRISE_DEX_VIEW',
      'COND_LONELY', 'COND_GLOOMY', 'COND_ONE_STEP', 'COND_HEAVY_WALLET', 'COND_EMPTY_SPOT',
      'COND_PARTNER_TODAY', 'COND_UNKNOWN_SHADOW', 'COND_PARTNER_WORD', 'COND_FAMILY', 'COND_UNLOCK',
    ];
    for (final c in codes) {
      expect(questHint(_q(c)), isNotNull, reason: c);
    }
    expect(questHint(_q('DAILY_PET')), isNull);
    expect(questHint(_q('DAILY_TIMER')), contains('1분 이상'));
    expect(questHint(_q('WEEKLY_ATTEND')), isNull);
    expect(questHint(_q('COND_LONELY', mid: '7', mname: '불토끼')), '불토끼 쓰다듬기');
  });

  group('이미 알렸음 기록', () {
    test('같은 날 같은 퀘스트만 본 것으로 친다', () async {
      final day = DateTime(2026, 12, 3);
      expect(await SurpriseSeen.isSeen('A', day), isFalse);
      await SurpriseSeen.markSeen('A', day);
      expect(await SurpriseSeen.isSeen('A', day), isTrue);
      expect(await SurpriseSeen.isSeen('B', day), isFalse);
      expect(await SurpriseSeen.isSeen('A', DateTime(2026, 12, 4)), isFalse);
    });
  });

  group('서버 응답 읽기', () {
    HttpGameRepository repo(GameState s, Map<String, dynamic> surpriseBody) => HttpGameRepository(
          s,
          ApiClient(
            baseUrl: 'http://x/api/v1',
            tokens: _Tokens(),
            retryDelay: Duration.zero,
            client: MockClient((r) async => r.url.path.endsWith('/gifts')
                ? _json({'gifts': []})
                : _json({'enabled': true, 'daily': [], 'weekly': [], ...surpriseBody})),
          ),
        );

    test('surprise · targetMonster를 읽는다', () async {
      final s = GameState.empty();
      final b = await repo(s, {
        'surprise': {
          'code': 'COND_LONELY',
          'title': '외로운 불토끼',
          'progress': 0,
          'target': 1,
          'rewardGold': 3,
          'status': 'IN_PROGRESS',
          'targetMonster': {'monsterId': 7, 'name': '불토끼'},
        }
      }).loadQuests();
      expect(b.surprise!.code, 'COND_LONELY');
      expect((b.surprise!.targetMonsterId, b.surprise!.targetMonsterName), ('7', '불토끼'));
      expect(s.surprise!.code, 'COND_LONELY');
      expect(s.surpriseSeen, isFalse); // 새로 나타났으니 안 본 상태
    });

    test('surprise가 null이면 없음 (안 나온 날은 아무것도 보이지 않는다)', () async {
      final s = GameState.empty();
      final b = await repo(s, {'surprise': null}).loadQuests();
      expect(b.surprise, isNull);
      expect(s.surprise, isNull);
      expect(s.surpriseSeen, isTrue);
    });

    Map<String, dynamic> body({String status = 'IN_PROGRESS'}) => {
          'surprise': {'code': 'SURPRISE_PLAY', 'title': '놀기', 'progress': 0, 'target': 1, 'rewardGold': 3, 'status': status},
        };

    test('앱을 새로 켰을 때 이미 끝낸 깜짝은 빨간 점이 없다', () async {
      final s = GameState.empty();
      await repo(s, body(status: 'DONE')).loadQuests();
      expect(s.surpriseSeen, isTrue);
    });

    test('보고 있던 깜짝이 끝나면 빨간 점이 꺼진다', () async {
      final s = GameState.empty();
      await repo(s, body()).loadQuests();
      expect(s.surpriseSeen, isFalse);
      await repo(s, body(status: 'DONE')).loadQuests();
      expect(s.surpriseSeen, isTrue);
    });

    test('한 번 본 깜짝은 앱을 새로 켜도 빨간 점이 없다', () async {
      final first = GameState.empty();
      await repo(first, body()).loadQuests();
      first.markSurpriseSeen(); // 퀘스트 창을 펼쳐 봄
      await pumpEventQueue();
      final restarted = GameState.empty();
      await repo(restarted, body()).loadQuests();
      expect(restarted.surpriseSeen, isTrue);
    });
  });

  Future<void> bigScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('퀘스트 탭 그리기', () {
    Widget host(QuestBoard? b, {bool loading = false, ValueChanged<Quest>? onGo}) => MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: QuestTab(board: b, loading: loading, onGo: onGo ?? (_) {}))),
        );

    testWidgets('깜짝이 없으면 구역이 없고, 있으면 맨 위에 나온다', (tester) async {
      await bigScreen(tester);
      final s = GameState.sample();
      final base = QuestBoard(enabled: true, daily: s.demoDailyQuests(), weekly: s.demoWeeklyQuests());
      await tester.pumpWidget(host(base));
      expect(find.text('깜짝 퀘스트'), findsNothing);
      expect(find.text('일일 퀘스트'), findsOneWidget);
      expect(find.text('주간 퀘스트'), findsOneWidget);

      final withSurprise = QuestBoard(
          enabled: true, daily: base.daily, weekly: base.weekly, surprise: _q('SURPRISE_PET_TWO', title: '오늘은 둘이서', target: 2));
      await tester.pumpWidget(host(withSurprise));
      expect(find.text('깜짝 퀘스트'), findsOneWidget);
      expect(find.text('오늘은 둘이서'), findsOneWidget);
      expect(find.text('서로 다른 몬스터 2마리 쓰다듬기'), findsOneWidget); // 할 일 설명
      expect(tester.getTopLeft(find.text('깜짝 퀘스트')).dy, lessThan(tester.getTopLeft(find.text('일일 퀘스트')).dy));
    });

    testWidgets('진행 중에만 가기 ▶, 끝난 것은 선물함으로, 잠긴 것은 이유', (tester) async {
      await bigScreen(tester);
      Quest? went;
      final b = QuestBoard(
        enabled: true,
        daily: [
          _q('DAILY_PET', title: '몬스터 쓰다듬기'),
          _q('DAILY_CHECKIN', title: '오늘의 기록', progress: 1, status: QuestStatus.done),
          const Quest(code: 'DAILY_TIMER', title: '타이머', progress: 0, target: 1, rewardGold: 1, status: QuestStatus.locked, lockReason: 'NO_TIMER_HABIT'),
        ],
        weekly: const [],
      );
      await tester.pumpWidget(host(b, onGo: (q) => went = q));
      expect(find.text('가기 ▶'), findsOneWidget);
      expect(find.text('선물함으로'), findsOneWidget);
      expect(find.text('시간 습관이 있으면 열려요'), findsOneWidget);
      await tester.tap(find.text('가기 ▶'));
      expect(went!.code, 'DAILY_PET');
    });

    testWidgets('못 불러왔을 때 · 쉬는 중', (tester) async {
      await tester.pumpWidget(host(null));
      expect(find.text('퀘스트를 불러오지 못했어요'), findsOneWidget);
      await tester.pumpWidget(host(const QuestBoard(enabled: false, daily: [], weekly: [])));
      expect(find.text('지금은 퀘스트가 쉬는 중이에요'), findsOneWidget);
    });
  });

  testWidgets('팝업: 퀘스트에 맞는 행동 버튼 · 나중에', (tester) async {
    await bigScreen(tester);
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(onPressed: () async => result = await showSurprisePopup(context, _q('SURPRISE_BUY_POTION', title: '물약 사기')), child: const Text('열기')),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('물약 사기'), findsOneWidget);
    expect(find.text('상점에서 하급 물약 사기'), findsOneWidget);
    expect(find.text('보상 3G'), findsOneWidget);
    expect(find.text('상점 가기 ▶'), findsOneWidget);
    expect(find.text('알겠어요'), findsNothing);
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('홈: 새 깜짝이면 ! → 한 줄 → 팝업, 가기 ▶는 목적지로, 같은 퀘스트는 다시 안 띄움', (tester) async {
    await bigScreen(tester);
    final s = GameState.sample();
    final q = _q('SURPRISE_EXPLORE', title: '탐험가의 하루');
    Widget app() => GameScope(
          notifier: s,
          child: GameRepositoryScope(repository: _SurpriseRepo(s, q), child: const MaterialApp(home: MainShell(initialTab: MainShell.homeTab))),
        );
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('!'), findsOneWidget); // 몬스터 옆 느낌표

    await tester.pump(const Duration(milliseconds: 420));
    expect(find.text('깜짝 퀘스트가 나타났어요!'), findsOneWidget); // 한 줄
    await tester.pump(const Duration(milliseconds: 620));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('탐험가의 하루'), findsOneWidget); // 팝업
    expect(find.text('탐색하러 가기 ▶'), findsOneWidget);
    expect(await SurpriseSeen.isSeen('SURPRISE_EXPLORE'), isTrue);

    await tester.tap(find.text('탐색하러 가기 ▶'));
    await tester.pump(); // 눌림 처리
    await tester.pump(const Duration(milliseconds: 500)); // 닫히는 움직임
    await tester.pump(const Duration(milliseconds: 100)); // 길이 지워짐
    expect(find.byType(SurprisePopup), findsNothing); // 챗봇 탭에도 같은 글자가 있을 수 있어 팝업 자체를 본다
    expect(s.surpriseSeen, isTrue);
    // 필드로 다시 돌아와도 같은 퀘스트는 다시 안 띄운다
    tester.state<MainShellState>(find.byType(MainShell)).goTab(MainShell.homeTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('!'), findsNothing);
    expect(find.byType(SurprisePopup), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
