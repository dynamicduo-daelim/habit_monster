import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/state/game_repository.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/features/chat/study_timer_view.dart';
import 'package:habit_monster/features/home/bag_overlay.dart';
import 'package:habit_monster/features/home/home_screen.dart';
import 'package:habit_monster/features/home/monster_overlay.dart';
import 'package:habit_monster/features/shell/main_shell.dart';

/// 화면 이동 버그 (버그 체크리스트 2026-12-07의 2 · 5 · 7).
void main() {
  Widget app(GameState s) => GameScope(
        notifier: s,
        child: GameRepositoryScope(
            repository: LocalGameRepository(s), child: const MaterialApp(home: MainShell(initialTab: MainShell.homeTab))),
      );

  testWidgets('타이머 열기 요청은 챗봇 탭의 공부 타이머를 연다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(GameState.sample()));
    await tester.pump();
    expect(find.byType(StudyTimerView), findsNothing);
    tester.state<MainShellState>(find.byType(MainShell)).openTimer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(StudyTimerView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('교감 창 → 상점 → 구매 → 몬스터에게 주기는 보던 몬스터로 돌아온다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample();
    s.inventory.updateAll((_, __) => 0);
    s.gold = 999;
    // 기본으로 고르는 대화 상대가 아닌 몬스터를 본다
    final other = s.fieldMonsters.firstWhere((m) => m.uid != s.chatPartnerUid && m.uid != s.fieldMonsters.first.uid);
    await tester.pumpWidget(app(s));
    await tester.pump();
    final home = tester.state(find.byType(HomeScreen, skipOffstage: false)) as dynamic;
    home.debugOpenMonster(other);
    await tester.pump(const Duration(milliseconds: 500));
    tester.widget<MonsterOverlay>(find.byType(MonsterOverlay)).onOpenShop();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.textContaining(RegExp(r'^\d+G$')).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('1개 사기'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('몬스터에게 주기'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<MonsterOverlay>(find.byType(MonsterOverlay)).monster.uid, other.uid);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('가진 게 없는 아이템은 구매하기, 있으면 사용하러 가기', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (count, label) in [(0, '구매하기 ▶'), (2, '사용하러 가기 ▶')]) {
      final s = GameState.sample();
      s.inventory.updateAll((_, __) => count);
      s.inventory['cookie'] = count;
      var shop = 0, use = 0;
      await tester.pumpWidget(GameScope(
        notifier: s,
        child: GameRepositoryScope(
          repository: LocalGameRepository(s),
          child: MaterialApp(
            home: Scaffold(
              body: BagOverlay(
                  key: ValueKey(count),
                  onClose: () {},
                  onUse: (_) => use++,
                  onShop: () => shop++,
                  onMonstersChanged: () {}),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.tap(find.text('쿠키').first);
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
      expect((shop, use), count == 0 ? (1, 0) : (0, 1));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
