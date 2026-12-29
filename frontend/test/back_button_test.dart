import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/features/chat/explore_view.dart';
import 'package:habit_monster/features/chat/study_timer_view.dart';
import 'package:habit_monster/features/home/home_screen.dart';
import 'package:habit_monster/features/home/monster_overlay.dart';
import 'package:habit_monster/features/home/purchase_popups.dart';
import 'package:habit_monster/features/home/quest_sheet.dart';
import 'package:habit_monster/features/home/shop_overlay.dart';
import 'package:habit_monster/features/shell/main_shell.dart';

import 'chat_test.dart' show FixedRandom;
import 'game_harness.dart';

/// 휴대폰 뒤로가기 (#47): 맨 위에 열린 창 하나만 닫고, 아무것도 안 열려 있을 때만 앱을 나간다.
void main() {
  /// 앱을 나가려 한 횟수 (안드로이드에 보내는 SystemNavigator.pop).
  late int exits;

  Future<void> pumpShell(WidgetTester tester, GameState s, {int tab = MainShell.homeTab, bool tutorial = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    exits = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(withGame(s, MaterialApp(home: MainShell(initialTab: tab, showTutorial: tutorial))));
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  /// 돌고 있는 타이머 정리.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('열린 창이 없으면 지금처럼 앱을 나간다', (tester) async {
    await pumpShell(tester, GameState.sample());
    await back(tester);
    expect(exits, 1);
    await finish(tester);
  });

  testWidgets('상점: 수량 팝업 → 상점 순서로 하나씩 닫힌다', (tester) async {
    await pumpShell(tester, GameState.sample(gold: 999));
    await tester.tap(find.bySemanticsLabel('상점'));
    await settle(tester);
    await tester.tap(find.textContaining(RegExp(r'^\d+G$')).first);
    await settle(tester);
    expect(find.text('1개 사기'), findsOneWidget);

    await back(tester);
    expect(find.text('1개 사기'), findsNothing);
    expect(find.byType(ShopOverlay), findsOneWidget);
    await back(tester);
    expect(find.byType(ShopOverlay), findsNothing);
    expect(exits, 0);
    await back(tester);
    expect(exits, 1);
    await finish(tester);
  });

  testWidgets('상점: 구매 완료 팝업만 닫히고 상점은 남는다', (tester) async {
    await pumpShell(tester, GameState.sample(gold: 999));
    await tester.tap(find.bySemanticsLabel('상점'));
    await settle(tester);
    await tester.tap(find.textContaining(RegExp(r'^\d+G$')).first);
    await settle(tester);
    await tester.tap(find.text('1개 사기'));
    await settle(tester);
    expect(find.byType(PurchaseDonePopup), findsOneWidget);

    await back(tester);
    expect(find.byType(PurchaseDonePopup), findsNothing);
    expect(find.byType(ShopOverlay), findsOneWidget);
    expect(exits, 0);
    await finish(tester);
  });

  testWidgets('교감 창이 닫힌다', (tester) async {
    final s = GameState.sample();
    await pumpShell(tester, s);
    (tester.state(find.byType(HomeScreen)) as dynamic).debugOpenMonster(s.fieldMonsters.first);
    await settle(tester);
    expect(find.byType(MonsterOverlay), findsOneWidget);
    await back(tester);
    expect(find.byType(MonsterOverlay), findsNothing);
    expect(exits, 0);
    await finish(tester);
  });

  testWidgets('펼친 퀘스트 시트가 접힌다', (tester) async {
    await pumpShell(tester, GameState.sample());
    final sheet = tester.state<QuestSheetState>(find.byType(QuestSheet));
    sheet.open();
    await settle(tester);
    await back(tester);
    expect(sheet.isOpen, isFalse);
    expect(exits, 0);
    await back(tester);
    expect(exits, 1);
    await finish(tester);
  });

  testWidgets('공부 타이머에서는 대화로 돌아간다', (tester) async {
    await pumpShell(tester, GameState.sample(), tab: MainShell.chatTab);
    tester.state<MainShellState>(find.byType(MainShell)).openTimer();
    await settle(tester);
    expect(find.byType(StudyTimerView), findsOneWidget);
    await back(tester);
    expect(find.byType(StudyTimerView), findsNothing);
    expect(find.bySemanticsLabel('대화 상대 바꾸기'), findsOneWidget);
    expect(exits, 0);
    await finish(tester);
  });

  testWidgets('대화 상대 고르는 창이 닫힌다', (tester) async {
    await pumpShell(tester, GameState.sample(), tab: MainShell.chatTab);
    await tester.tap(find.bySemanticsLabel('대화 상대 바꾸기'));
    await settle(tester);
    expect(find.byWidgetPredicate((w) => '${w.runtimeType}' == '_PartnerPicker'), findsOneWidget);
    await back(tester);
    expect(find.byWidgetPredicate((w) => '${w.runtimeType}' == '_PartnerPicker'), findsNothing);
    expect(exits, 0);
    await finish(tester);
  });

  testWidgets('보이지 않는 탭에 열어 둔 창은 뒤로가기를 막지도, 닫히지도 않는다', (tester) async {
    await pumpShell(tester, GameState.sample());
    await tester.tap(find.bySemanticsLabel('상점'));
    await settle(tester);
    final shell = tester.state<MainShellState>(find.byType(MainShell));
    shell.goTab(MainShell.statsTab);
    await settle(tester);
    await back(tester);
    expect(exits, 1);
    expect(find.byType(ShopOverlay, skipOffstage: false), findsOneWidget);
    await finish(tester);
  });

  testWidgets('튜토리얼은 건너뛰기와 같다 (앱을 나가지 않는다)', (tester) async {
    await pumpShell(tester, GameState.sample(), tutorial: true);
    expect(find.text('모아루틴에 온 걸 환영해요!'), findsOneWidget);
    await back(tester);
    expect(find.text('모아루틴에 온 걸 환영해요!'), findsNothing);
    expect(exits, 0);
    await finish(tester);
  });

  group('탐색', () {
    Future<GameState> explore(WidgetTester tester) async {
      final s = GameState.sample(gold: 1240, balls: 1, random: FixedRandom(double_: 0.5, int_: 1));
      await pumpShell(tester, s, tab: MainShell.chatTab);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await say(tester, '못 했어');
      }
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('탐색하기 (1회 남음)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2100)); // 찾는 중…
      return s;
    }

    testWidgets('등장 화면에서는 ◀처럼 채팅으로', (tester) async {
      await explore(tester);
      expect(find.byType(ExploreView), findsOneWidget);
      await back(tester);
      expect(find.byType(ExploreView), findsNothing);
      expect(exits, 0);
      await finish(tester);
    });

    testWidgets('던지는 중엔 그대로, 결과 팝업은 "확인"과 같고, 잡은 몬스터가 숨은 채 남지 않는다', (tester) async {
      await explore(tester);
      await tester.tap(find.text('던지기 ×1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final c = tester.widget<ExploreView>(find.byType(ExploreView)).controller;
      expect(c.hiddenMonsterUid, isNotNull); // 잡았고, 팝업을 닫기 전
      await tester.binding.handlePopRoute(); // 아직 흔들리는 중
      await tester.pump();
      expect(find.byType(ExploreView), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.text('확인'), findsOneWidget);

      await back(tester);
      expect(find.text('확인'), findsNothing);
      expect(c.hiddenMonsterUid, isNull);
      expect(find.byType(ExploreView), findsOneWidget);
      await back(tester);
      expect(find.byType(ExploreView), findsNothing);
      expect(exits, 0);
      await finish(tester);
    });
  });

  testWidgets('도감: 새 카테고리 고르는 창이 닫힌다', (tester) async {
    final s = GameState.sample(gold: 1240, balls: 1);
    s.caughtSpecies.addAll(['chicken', 'squirrel']); // 가진 종 5 → 칸 +1
    await pumpShell(tester, s, tab: MainShell.dexTab);
    await tester.tap(find.text('새 카테고리 열기! ▶'));
    await settle(tester);
    expect(find.text('새로운 길이 열렸다!'), findsOneWidget);
    await back(tester);
    expect(find.text('새로운 길이 열렸다!'), findsNothing);
    expect(exits, 0);
    await finish(tester);
  });
}
