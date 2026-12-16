import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/state/game_repository.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/state/local_game_repository.dart';
import 'package:habit_monster/data/models.dart';
import 'package:habit_monster/features/home/home_screen.dart';
import 'package:habit_monster/features/shell/main_shell.dart';

/// 느린 서버에서 쓰다듬기 (버그 체크리스트 2026-12-07의 1 · 4).
class _SlowPet extends LocalGameRepository {
  _SlowPet(super.state);
  final hold = Completer<void>();
  int calls = 0;

  @override
  Future<int> pet(OwnedMonster m) async {
    calls++;
    await hold.future;
    return super.pet(m);
  }
}

void main() {
  testWidgets('응답을 기다리는 동안 계속 문질러도 한 번만 보내고, 몸짓은 바로 보인다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample();
    final m = s.fieldMonsters.firstWhere((m) => !m.pettedToday);
    final repo = _SlowPet(s);
    await tester.pumpWidget(GameScope(
      notifier: s,
      child: GameRepositoryScope(
        repository: repo,
        child: const MaterialApp(home: MainShell(initialTab: MainShell.homeTab)),
      ),
    ));
    await tester.pump();
    (tester.state(find.byType(HomeScreen, skipOffstage: false)) as dynamic).debugOpenMonster(m);
    await tester.pump();
    await tester.tap(find.text('쓰다듬기').last);
    await tester.pump(const Duration(milliseconds: 400));

    final area = tester.getRect(find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.none));
    final g = await tester.startGesture(area.center);
    for (var i = 0; i < 40; i++) {
      await g.moveTo(area.center + Offset(i.isEven ? 60 : -60, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    expect(repo.calls, 1);
    expect(find.textContaining('♥ +'), findsNothing); // 수치는 아직

    repo.hold.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('♥ '), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
