import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_monster/core/state/game_state.dart';
import 'package:habit_monster/core/widgets/pixel_widgets.dart';
import 'package:habit_monster/data/catalog.dart';
import 'package:habit_monster/features/home/monster_overlay.dart';

import 'game_harness.dart';

/// 간식 칸의 어디를 잡아도 끄는 그림은 손가락에 붙는다 (버그 체크리스트 2026-12-07의 3).
void main() {
  testWidgets('쿠키 칸의 오른쪽 끝을 잡아도 그림이 손가락 위에 있다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = GameState.sample();
    s.inventory['cookie'] = 2;
    await tester.pumpWidget(withGame(
        s,
        MaterialApp(
            home: Scaffold(
                body: MonsterOverlay(
                    monster: s.fieldMonsters.first,
                    initialLine: '',
                    initialFeedOpen: true,
                    bobUp: false,
                    onClose: () {},
                    onOpenShop: () {})))));
    await tester.pump();
    final tile = find.byKey(const ValueKey('feed_cookie'));
    await tester.ensureVisible(tile);
    await tester.pump();
    final grab = tester.getRect(tile).centerRight - const Offset(12, 0);
    final g = await tester.startGesture(grab);
    final finger = grab - const Offset(60, 80);
    await g.moveTo(finger);
    await tester.pump();
    final images = find.byWidgetPredicate((w) => w is PixelImage && w.asset == Catalog.cookie.asset);
    final nearest = images.evaluate().map((e) {
      final box = e.renderObject! as RenderBox;
      return (box.localToGlobal(box.size.center(Offset.zero)) - finger).distance;
    }).reduce((a, b) => a < b ? a : b);
    expect(nearest, lessThan(24));
    await g.cancel();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
