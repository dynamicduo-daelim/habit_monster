import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/data/catalog.dart';
import 'package:habit_monster/data/models.dart';
import 'package:habit_monster/data/results.dart';
import 'package:habit_monster/features/chat/chat_controller.dart';
import 'package:habit_monster/features/shell/main_shell.dart';
import 'game_harness.dart';

/// 정해진 값을 돌려주는 Random (탐색 결과 고정용).
class FixedRandom implements Random {
  FixedRandom({required this.double_, this.int_ = 0, this.doubles});
  final double double_;
  final int int_;

  /// 있으면 nextDouble이 이 순서대로 나오고, 다 쓰면 [double_]가 나온다.
  final List<double>? doubles;
  int _used = 0;

  @override
  double nextDouble() {
    final d = doubles;
    return d != null && _used < d.length ? d[_used++] : double_;
  }
  @override
  int nextInt(int max) => int_ % max;
  @override
  bool nextBool() => false;
}

/// 서버에 오늘 처리하지 않은 등장이 남아 있는 것처럼 (`GET /explores/pending`).
class _PendingRepo extends LocalGameRepository {
  _PendingRepo(super.state);

  @override
  Future<EncounterResult?> pendingEncounter() async =>
      EncounterResult(species: Catalog.speciesById('chicken'), exploreId: '9', captureRate: 0.6);
}

void main() {
  _amountFieldTests();

  test('체크인한 날 챗봇을 열면 남은 등장을 되살린다 (서버 모드)', () async {
    final s = _checkedIn(GameState.sample(gold: 1240, balls: 1));
    final c = ChatController(state: s, repository: _PendingRepo(s));
    await c.start();
    expect(c.step, ChatStep.explore);
    expect(c.encounter!.exploreId, '9');
    expect(c.canThrow, isTrue);
    expect(c.messages.last.text, contains('아까 만난 횃불 닭이'));
  });

  group('체크인 규칙 (하루 1번 일괄 확정)', () {
    test('점수 상위 3개만 골드 · 카테고리 포인트에 반영', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      s.habits.add(Habit(id: 'h4', name: '스쿼트', categoryId: 'ex', measureIndex: 1, target: 30, periodIndex: 0));
      // 러닝 30/30 → 20, 공부 0 → 0, 물 3/2 → 25, 스쿼트 15/30 → 10 → 상위 3개: 물 25 · 러닝 20 · 스쿼트 10
      final r = s.confirmCheckin({'h1': 30, 'h2': 0, 'h3': 3, 'h4': 15})!;
      expect(r.totalScore, 55);
      expect(r.countedScore, 55);
      expect(r.scores.firstWhere((x) => x.habit.id == 'h2').counted, isFalse);
      expect(s.todayScore, 55);
      expect(s.categoryPoints['ex'], 64 + 20 + 10);
      expect(s.categoryPoints['st'], 38);
      expect(s.gold, 1240 + r.goldEarned);
    });

    test('카테고리 레벨이 오르면 레벨당 +20G', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      s.categoryPoints['ex'] = 95; // Lv.4, Lv.5까지 5 남음
      final r = s.confirmCheckin({'h1': 30, 'h2': 0, 'h3': 0})!;
      expect(r.levelUps, {'ex': 5});
      expect(r.goldEarned, 20 + 20);
    });

    test('확정은 하루 1번 (두 번째 확정은 무시)', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      s.confirmCheckin({'h1': 30, 'h2': 0, 'h3': 0});
      final gold = s.gold;
      expect(s.confirmCheckin({'h1': 60, 'h2': 60, 'h3': 2}), isNull);
      expect(s.gold, gold);
      expect(s.todayRecords['h1'], 30);
    });

    test('다시 제출하면 기록만 바뀌고 보상은 첫 확정 그대로', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      expect(s.resubmitCheckin({'h1': 30}), isNull); // 확정 전엔 다시 제출할 게 없다
      s.confirmCheckin({'h1': 30, 'h2': 0, 'h3': 0}); // 러닝 20점만
      final gold = s.gold;
      final exPoints = s.categoryPoints['ex'];
      s.encountersLeft = 1; // 탐색을 두 번 쓴 뒤

      final r = s.resubmitCheckin({'h1': 45, 'h2': 60, 'h3': 2})!; // 러닝 25 · 공부 20 · 물 20으로 고침
      expect(r.goldEarned, 0);
      expect(r.scores.map((x) => x.score), [25, 20, 20]);
      expect(s.todayRecords, {'h1': 45, 'h2': 60, 'h3': 2});
      expect(s.scoreOf(s.habits[0]), 25); // 최신 점수
      expect(s.rewardedScoreOf(s.habits[0]), 20); // 보상 기준은 그대로
      expect(s.todayScore, 20);
      expect(s.gold, gold);
      expect(s.categoryPoints['ex'], exPoints);
      expect(s.encountersLeft, 1); // 탐색 횟수도 다시 생기지 않는다
      expect(s.currentStreak, 11); // 연속 출석은 접속 기준이라 체크인으로는 안 오른다
    });

    test('확정하면 탐색 3회 + 오늘 체크인한 카테고리가 탐색 풀', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      expect(s.encountersLeft, 0);
      expect(s.explore(), isNull); // 체크인 전엔 탐색 불가
      s.confirmCheckin({'h1': 30}); // 운동만 체크인
      expect(s.encountersLeft, 3);
      expect(s.encounterPool.map((sp) => sp.categoryId).toSet(), {'ex'});
      expect(s.currentStreak, 11); // 연속 출석은 접속 기준이라 체크인으로는 안 오른다
    });

    test('수면 시간은 목표 ± 1시간이면 20점 (RANGE)', () {
      final sleep = Catalog.category('sl').measures.first;
      expect(sincerityScore(measure: sleep, target: 7, value: 7.5), 20);
      expect(sincerityScore(measure: sleep, target: 7, value: 6), 20);
      expect(sincerityScore(measure: sleep, target: 7, value: 9), 0);
      expect(sincerityScore(measure: sleep, target: 7, value: 0), 0);
    });
  });

  group('탐색 · 잡기 규칙', () {
    test('탐색하면 몬스터가 나타나기만 한다 (아직 안 잡음)', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.9, int_: 1))); // 풀: 원숭이, 토끼, 쥐, 사슴, 거북 (원숭이 · 쥐 · 거북은 보유 중)
      final e = s.explore()!;
      expect(e.species!.id, 'rabbit');
      expect(e.alreadyOwned, isFalse);
      expect(s.discoveredSpecies, contains('rabbit')); // 잡지 않아도 만나면 도감에 등록
      expect(s.caughtCount, 3); // 본 종은 카테고리 칸 진행에 안 센다 (API 명세 v5)
      expect(s.monsters.length, 3);
      expect(s.encountersLeft, 2);
    });

    test('명상만 체크인하면 명상 몬스터만 나온다', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      s.habits.add(Habit(id: 'h9', name: '10분 명상', categoryId: 'md', measureIndex: 0, target: 10, periodIndex: 0));
      s.pickedCategories.add('md');
      s.confirmCheckin({'h9': 10}); // 명상만 체크인
      expect(s.encounterPool.map((sp) => sp.id), ['koala']); // 명상 Lv.1에서는 첫 파트너만 (악어는 Lv.3)
    });

    test('탐색은 35% 확률로 아무도 안 나온다 (횟수는 쓴다)', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.34, int_: 1)));
      final e = s.explore()!;
      expect(e.found, isFalse);
      expect(e.emptyPool, isFalse); // 만날 몬스터는 있는데 이번에만 안 나옴
      expect(s.encountersLeft, 2);
      final s2 = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.35, int_: 1)));
      expect(s2.explore()!.found, isTrue);
    });

    test('잡힐 확률은 희귀도별 80 · 60 · 40%', () {
      final s = GameState.sample(gold: 1240, balls: 10);
      expect(s.captureRateOf(Catalog.speciesById('mouse')), 0.8); // 흔함
      expect(s.captureRateOf(Catalog.speciesById('chicken')), 0.6); // 보통
      expect(s.captureRateOf(Catalog.speciesById('peacock')), 0.4); // 희귀
      // 같은 운(0.5)이면 보통은 잡히고 희귀는 도망간다
      final lucky = GameState.sample(gold: 1240, balls: 10, random: FixedRandom(double_: 0.5));
      expect(lucky.throwBall(Catalog.speciesById('chicken'))!.caught, isTrue);
      expect(lucky.throwBall(Catalog.speciesById('peacock'))!.caught, isFalse);
    });

    test('던지면 볼 1개를 쓰고 잡으면 새 몬스터', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.5, int_: 1)));
      final e = s.explore()!;
      final r = s.throwBall(e.species!)!;
      expect(r.kind, CatchKind.newMonster);
      expect(r.toField, isTrue);
      expect(s.balls, 0);
      expect(s.monsters.length, 4);
      expect(s.discoveredSpecies, contains('rabbit'));
      expect(s.caughtSpecies, contains('rabbit'));
    });

    test('놓치면 볼만 쓰고 몬스터는 안 생긴다', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.9, int_: 1)));
      final r = s.throwBall(s.explore()!.species!)!;
      expect(r.kind, CatchKind.escaped);
      expect(r.caught, isFalse);
      expect(s.balls, 0);
      expect(s.monsters.length, 3);
    });

    test('이미 가진 종이 나오면 볼 없이 바로 +15G (던질 수 없다)', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.9, int_: 0, doubles: [0.9, 0.1]))); // 불씨 원숭이(보유 중) 등장
      final before = s.gold;
      final e = s.explore()!;
      expect(e.alreadyOwned, isTrue);
      expect(e.catchable, isFalse);
      expect(e.gold, 15);
      expect(s.gold, before + 15);
      expect(s.throwBall(e.species!), isNull);
      expect(s.balls, 1);
    });

    test('첫 제출이 전부 "못 했어"면 탐색 1회', () {
      final s = GameState.sample(gold: 1240, balls: 1);
      final r = s.confirmCheckin({for (final h in s.activeHabits) h.id: 0})!;
      expect(r.exploreCount, 1);
      expect(s.encountersLeft, 1);
    });

    test('볼이 없으면 못 던지고, 탐색 횟수가 없으면 탐색 못 함', () {
      final s = _checkedIn(GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.9)));
      s.balls = 0;
      expect(s.throwBall(Catalog.speciesById('chicken')), isNull);
      s.encountersLeft = 0;
      expect(s.explore(), isNull);
    });
  });

  testWidgets('챗봇: 습관 3개 체크 → 탐색', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.5, int_: 1));
    await tester.pumpWidget(withGame(s, const MaterialApp(home: MainShell())));
    await tester.tap(find.text('챗봇'));
    await tester.pump();
    await tester.pump();

    expect(find.text('안녕! 나 찌릿 쥐. 오늘 습관 체크하러 왔어.'), findsOneWidget);
    expect(find.text("[운동] '아침 러닝' 오늘 했어?"), findsOneWidget);

    // 체크인 전: 탐색 횟수 없음
    expect(find.textContaining('탐색 기회'), findsNothing);

    // 아침 러닝: "했어" → 얼마나? → "30분" (보상은 아직 — 마지막에 한 번에 확정). 버튼 없이 말로만 (11-12)
    await say(tester, '했어');
    expect(find.text('좋아! 운동 시간은 얼마나 했어? 목표는 30분이야.'), findsOneWidget);
    await say(tester, '30분');
    expect(s.gold, 1240);
    expect(s.todayRecords, isEmpty);

    // 전공 공부: 못 했어
    await say(tester, '못 했어');

    // 물 2L: "3L 마셨어" → 마지막 답이라 확정
    await say(tester, '3L 마셨어');
    expect(find.text('이대로 기록할까?'), findsNothing); // 확인 카드 없이 바로 제출 (11-12)
    await tester.pump(); // 맨 아래로 스크롤된 프레임
    expect(find.textContaining('오늘 체크 끝! 오늘의 성실도는 45/75야.'), findsOneWidget);
    expect(find.text('성실도 +45 · +45G'), findsOneWidget);
    expect(s.todayScore, 45);
    expect(s.todayRecords['h2'], 0);
    expect(find.text('식습관/건강 Lv.3 달성! +20G'), findsOneWidget); // 물 25점으로 21 → 46점
    expect(s.gold, 1240 + 45 + 20);
    expect(find.text('연속 12일째'), findsNothing); // 상단 바의 연속 · 탐색 줄은 뺐다 (11-26)
    expect(find.bySemanticsLabel('다시 체크'), findsOneWidget); // 기록은 고칠 수 있다 (보상은 그대로, 11-26 작은 글자로)

    await tester.tap(find.bySemanticsLabel('탐색하기 (3회 남음)'));
    await tester.pump();
    expect(find.textContaining('풀숲을 살펴보는 중'), findsOneWidget); // 바로 나오지 않고 찾는 과정
    await tester.pump(const Duration(milliseconds: 2100));
    expect(find.text('새로운 루틴몬이 등장했어요!'), findsOneWidget);
    expect(find.textContaining('야생의 깡총 불토끼가 나타났다!'), findsOneWidget);
    expect(find.text('던지기 ×1'), findsOneWidget);
    await tester.tap(find.text('던지기 ×1'));
    await tester.pump();
    expect(find.text('성실볼을 던졌다! 과연…'), findsOneWidget);
    expect(s.balls, 0);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('잡았다!'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pump();
    expect(find.text('NEW!'), findsOneWidget);
    expect(find.textContaining('깡총 불토끼(흔함)를 잡았어요!'), findsOneWidget);
    await tester.tap(find.text('그만'));
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel('탐색하기 (2회 남음)'), findsOneWidget);
    expect(find.textContaining('깡총 불토끼를 잡았어! 새 친구가 생겼네.'), findsOneWidget);
    // 채팅방 위 프로필을 누르면 대화 상대 고르기 창 — 방금 잡은 친구도 있다 (11-12 메신저형)
    await tester.tap(find.bySemanticsLabel('대화 상대 바꾸기'));
    await tester.pump();
    expect(find.text('누구랑 이야기할까?'), findsOneWidget);
    // 옆으로 밀어 맨 끝(방금 잡은 친구)까지 → 버튼이 그 친구로 바뀐다
    for (var i = 0; i < s.monsters.length; i++) {
      await tester.drag(find.byType(PageView), const Offset(-200, 0));
      await tester.pumpAndSettle();
    }
    expect(find.text('깡총 불토끼와 대화하기'), findsOneWidget);
    final before = s.chatPartnerUid;
    await tester.tap(find.text('깡총 불토끼와 대화하기'));
    await tester.pump();
    expect(find.text('누구랑 이야기할까?'), findsNothing);
    expect(s.chatPartnerUid, isNot(before));

    // 다시 체크: 기록만 고치고 보상 · 탐색 횟수는 그대로
    final goldBefore = s.gold;
    await tester.tap(find.bySemanticsLabel('다시 체크'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('처음부터 다시 물어볼게'), findsOneWidget);
    await say(tester, '45분 뛰었어'); // 아침 러닝 30 → 45분
    await say(tester, '못 했어'); // 전공 공부
    await say(tester, '못 했어'); // 물 3L → 못 함
    await tester.pump();
    expect(find.text('기록을 고쳐 뒀어! 보상은 처음 확정한 그대로야.'), findsOneWidget);
    expect(s.todayRecords, {'h1': 45, 'h2': 0, 'h3': 0});
    expect(s.todayScore, 45);
    expect(s.gold, goldBefore);
    expect(find.bySemanticsLabel('탐색하기 (2회 남음)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });
}


/// 채팅방처럼 말로만 답한다 (11-12 빠른 답장 버튼 없앰). 시연 모드는 AI 대신 말을 직접 읽는다.
void _amountFieldTests() {
  testWidgets('말로만 답하기: 했어 → 얼마나? / 숫자 섞인 말 / 숫자만 / 못 알아들으면 말하는 법', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample(gold: 1240, balls: 1);
    await tester.pumpWidget(withGame(s, const MaterialApp(home: MainShell())));
    await tester.tap(find.text('챗봇'));
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel('했어! 보내기'), findsOneWidget); // 추천 답장 칩 (11-26)
    expect(find.text('메시지 보내기 (예: 했어 / 못 했어)'), findsOneWidget);

    await say(tester, '음…');
    expect(find.textContaining('잘 못 알아들었어'), findsOneWidget);

    await say(tester, '응 했지');
    expect(find.text('메시지 보내기 (예: 30분 했어)'), findsOneWidget); // 얼마나? 단계
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, isNot(const TextInputType.numberWithOptions(decimal: true))); // 한글 키보드

    await say(tester, '25분 뛰었어');
    expect(find.text('25분 뛰었어'), findsOneWidget); // 내 말풍선
    expect(find.textContaining("'전공 공부' 오늘 했어?"), findsOneWidget); // 다음 습관으로

    await say(tester, '60'); // 숫자만
    expect(find.textContaining("'물 2L 마시기' 오늘 했어?"), findsOneWidget);
  });
  testWidgets('추천 답장 칩: 했어! → 얼마나? 칩 (목표만큼) → 다음 습관 (11-26)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample(gold: 1240, balls: 1);
    await tester.pumpWidget(withGame(s, const MaterialApp(home: MainShell())));
    await tester.tap(find.text('챗봇'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('했어! 보내기'));
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel('30분 했어 보내기'), findsOneWidget); // 아침 러닝 목표 30분
    await tester.tap(find.bySemanticsLabel('30분 했어 보내기'));
    await tester.pump();
    await tester.pump();
    expect(find.text("[공부/학습] '전공 공부' 오늘 했어?"), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });

}

/// 체크인 확정 (탐색하려면 먼저 필요): 샘플 습관 3개 모두 응답.
GameState _checkedIn(GameState s) {
  s.confirmCheckin({'h1': 30, 'h2': 60, 'h3': 2});
  return s;
}