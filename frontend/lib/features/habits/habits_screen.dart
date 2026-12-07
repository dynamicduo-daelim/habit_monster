import 'dart:ui' show ImageFilter;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/economy.dart';
import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/pixel_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/pixel_icons.dart';
import '../home/habit_manage_screen.dart';
import '../home/habit_sheet.dart' show SincerityHelp;
import '../shell/main_shell.dart';
import 'home_scene.dart';

/// 첫 화면 "홈" (11-27 홈 개편, 시안 C2 — 전에는 "오늘" 탭, D-99): 위에 가로 꽉 찬 필드 장면(루틴몬 1마리 · 만화 말풍선 · 애니메이션),
/// 그 아래를 흰 판이 둥글게 덮고 성실도 막대 → 습관 리스트. 체크받기 카드는 없앴다 (말풍선을 누르면 챗봇).
/// 루틴몬은 홈에 들어올 때마다 가진 아이 중 하나를 랜덤으로 고른다. 필드(여러 마리 · 상점 아이콘)는 가운데 "필드" 탭.
class HabitsScreen extends StatefulWidget {
  const HabitsScreen({super.key, this.active = true, this.random});

  /// 이 탭이 보이는 중인지 — 다시 보일 때마다 루틴몬을 새로 고른다.
  final bool active;

  /// 테스트용 난수 (없으면 `Random()`).
  final math.Random? random;

  @override
  State<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends State<HabitsScreen> {
  late final math.Random _rng = widget.random ?? math.Random();
  String? _uid; // 홈에 나온 루틴몬

  /// 판을 올리면 필드 장면은 제자리에 있고(고정), 판만 위로 올라와 덮는다. 장면은 그만큼 살짝 흐려진다 (12-07).
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 장면 높이 · 흰 판이 장면을 덮기 시작하는 곳 (시안 C2).
  static const double _sceneH = 360; // 상단 바가 장면 위에 뜨므로 시안 C2처럼 크게 (12-02)
  static const double _sheetTop = 330;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _uid ??= _pick(GameScope.read(context));
  }

  @override
  void didUpdateWidget(HabitsScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _uid = _pick(GameScope.read(context));
  }

  String? _pick(GameState s) => s.monsters.isEmpty ? null : s.monsters[_rng.nextInt(s.monsters.length)].uid;

  /// 말풍선: 체크 전이면 첫 습관을 묻고, 하는 중이면 다음 습관, 다 했으면 칭찬.
  static String _line(GameState s) {
    if (s.habits.isEmpty) return '같이 할 습관을 하나 만들어 볼까?';
    if (s.todayRecords.isEmpty) return '오늘 ${s.activeHabits.first.name} 했어?';
    // 실제로 해낸 습관만 센다 (기록만 있고 0이면 못 한 것)
    final missed = [for (final h in s.activeHabits) if ((s.todayRecords[h.id] ?? 0) <= 0) h];
    if (missed.isEmpty) return '오늘 다 했어! 정말 최고야!!';
    if (s.checkedInToday) return '수고했어! ${missed.first.name}은 내일 하자';
    return '잘하고 있어! 다음은 ${missed.first.name} 어때?';
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final shell = MainShell.maybeOf(context);
    Future<void> add() async {
      final msg = await HabitManageScreen.open(context);
      if (msg != null) shell?.toast(msg);
    }

    final mon = s.monsterByUid(_uid) ?? s.monsters.firstOrNull;
    final asset = mon == null ? null : Catalog.speciesById(mon.speciesId).assetAt(mon.level);
    final toChat = shell == null ? null : () => shell.goTab(MainShell.chatTab);
    return LayoutBuilder(builder: (context, box) {
      return SingleChildScrollView(
        controller: _scroll,
        // 끝에서 더 당겨지지 않게 (12-07 사용자) — iOS 기본 튕김 대신 딱 멈춤
        physics: const ClampingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Stack(
            children: [
              // 필드 장면: 스크롤한 만큼 거꾸로 옮겨 화면에 고정, 판이 올라온 만큼 흐리게 (최대 6)
              AnimatedBuilder(
                animation: _scroll,
                builder: (context, child) {
                  final off = _scroll.hasClients ? _scroll.offset.clamp(0.0, _sheetTop) : 0.0;
                  final blur = 6 * off / _sheetTop;
                  return Transform.translate(
                    offset: Offset(0, off),
                    child: blur < 0.2
                        ? child
                        : ClipRect(child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: child)),
                  );
                },
                child: SizedBox(
                  width: box.maxWidth,
                  child: HomeScene(
                  height: _sceneH,
                  monsterAsset: asset,
                  line: mon == null ? null : _line(s),
                  lineSub: toChat == null ? null : (s.checkedInToday ? '눌러서 이야기하기 ▸' : '눌러서 알려 주기 ▸'),
                  onTapBubble: toChat,
                  animate: widget.active && TickerMode.valuesOf(context).enabled,
                  bubbleTop: 84,
                ),
                ),
              ),
              // 흰 판: 장면 아래쪽을 둥글게 덮는다
              Padding(
                padding: const EdgeInsets.only(top: _sheetTop),
                child: Container(
                  // 화면 아래 끝까지만 (12-07 "흰 바탕이 너무 길다") — 습관이 많아 넘칠 때만 올라가며 장면을 덮는다
                  constraints: BoxConstraints(minHeight: (box.maxHeight - _sheetTop).clamp(0.0, double.infinity)),
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
                  decoration: const BoxDecoration(
                    color: AppColors.homePanel,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ScoreTrack(s: s, monsterAsset: asset),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Text('오늘의 습관',
                                style: TextStyle(
                                    fontFamily: AppTheme.pixelFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                          ),
                          _NewHabitButton(onTap: add),
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (s.habits.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text('아직 습관이 없어요',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.sheetMuted)),
                        )
                      else
                        for (final h in s.habits) HabitRow(s: s, habit: h, counted: !s.checkedInToday || s.isCounted(h)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// 오른쪽 위 "+ 새 습관": 흰 판 위 보라 글자 버튼 (높이 44).
class _NewHabitButton extends StatelessWidget {
  const _NewHabitButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '새 습관',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(layers: [PixelLayer(PixelIcons.plus, AppColors.purple)], size: 12),
              SizedBox(width: 6),
              Text('새 습관', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.purple)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 오늘의 성실도: 굵은 막대 위를 루틴몬이 걸어가고, 끝에는 골드 (시안 C2).
class _ScoreTrack extends StatelessWidget {
  const _ScoreTrack({required this.s, this.monsterAsset});
  final GameState s;
  final String? monsterAsset;

  @override
  Widget build(BuildContext context) {
    final score = s.todayScore;
    final pct = (score / GameState.maxDailyScore).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('오늘의 성실도',
                style: TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
            const SizedBox(width: 2),
            const SincerityHelp(),
            const Spacer(),
            Text('${(pct * 100).round()}%',
                style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.purple)),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Text('${s.checkedCount} / ${s.activeHabits.length} 체크',
                style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 13, color: AppColors.purpleDeep)),
            const Spacer(),
            Text('$score / ${GameState.maxDailyScore}점 · ', style: const TextStyle(fontSize: 12.5, color: AppColors.sheetMuted)),
            Text('+${score * Economy.goldPerSincerity}G',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.goldDeep)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: LayoutBuilder(builder: (context, box) {
            const coin = 28.0;
            final track = box.maxWidth - coin / 2;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: pct),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutBack,
              builder: (context, v, _) {
                final p = v.clamp(0.0, 1.0);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      width: track,
                      top: 20,
                      height: 12,
                      child: Container(decoration: BoxDecoration(color: AppColors.sheetTrack, borderRadius: BorderRadius.circular(6))),
                    ),
                    Positioned(
                      left: 0,
                      width: track * p,
                      top: 20,
                      height: 12,
                      child: Container(decoration: BoxDecoration(color: AppColors.purple, borderRadius: BorderRadius.circular(6))),
                    ),
                    Positioned(
                      right: 0,
                      top: 12,
                      child: Container(
                        width: coin,
                        height: coin,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.goldLight,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.purpleDeep, width: 2.5),
                        ),
                        child: const PixelIcon(layers: [PixelLayer(PixelIcons.coin, AppColors.goldDeep)], size: 14),
                      ),
                    ),
                    if (monsterAsset != null)
                      Positioned(
                        left: (track * p - 18).clamp(-4.0, track - 30),
                        top: -2,
                        child: PixelImage(monsterAsset!, height: 36),
                      ),
                  ],
                );
              },
            );
          }),
        ),
      ],
    );
  }
}

/// 습관 한 줄: 왼쪽 오늘 상태 말풍선 · 이름 · 하루 목표 · 분야 아이콘. 누르면 챗봇으로 (12-07).
class HabitRow extends StatelessWidget {
  const HabitRow({super.key, required this.s, required this.habit, required this.counted});
  final GameState s;
  final Habit habit;

  /// 오늘 성실도에 반영되는지 (상위 [Economy.dailyHabitCap]개 안).
  final bool counted;

  @override
  Widget build(BuildContext context) {
    final m = s.measureOf(habit);
    final v = s.todayRecords[habit.id];
    // 값은 최신 기록, +점수는 보상에 쓰인 첫 확정 점수 (다시 체크해도 보상은 그대로)
    final score = s.rewardedScoreOf(habit) ?? 0;
    final goal = m.isOX ? '매일 했다 / 못 했다' : '하루 ${formatNum(habit.target)}${m.unit}';
    // 방금 등록한 습관: 금색 테두리 + NEW (기획 2026-11-26)
    final isNew = s.lastAddedHabitId == habit.id;

    final _CheckState st;
    final String? note; // 아이콘 옆 작은 글자 (값 · 점수)
    if (v == null) {
      st = _CheckState.todo;
      note = isNew ? (s.checkedInToday ? '내일부터' : '오늘부터') : null;
    } else if (!counted) {
      st = _CheckState.notCounted;
      note = '반영 안 됨';
    } else if (m.isOX ? v <= 0 : score <= 0) {
      st = _CheckState.missed;
      note = m.isOX ? null : '${formatNum(v)}${m.unit}';
    } else {
      st = _CheckState.done;
      note = m.isOX ? '+$score' : '${formatNum(v)}${m.unit} · +$score';
    }
    final label = switch (st) {
      _CheckState.todo => '미체크',
      _CheckState.done => '체크 완료',
      _CheckState.missed => '못 함',
      _CheckState.notCounted => '반영 안 됨',
    };
    // 줄을 누르면 챗봇으로 — 체크는 챗봇과 이야기하면서 한다 (12-07 사용자)
    final shell = MainShell.maybeOf(context);
    return Semantics(
      button: shell != null,
      label: '${habit.name}, $goal, $label${note != null && st == _CheckState.done ? ' $note' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: shell == null ? null : () => shell.goTab(MainShell.chatTab),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        // 방금 등록한 습관만 옅은 버터색 바탕 (흰 판 위에서는 상자 없이 줄만, 11-27)
        decoration: isNew ? BoxDecoration(color: AppColors.butter.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(14)) : null,
        child: Row(
          children: [
            _TalkMark(state: st, tilt: habit.id.hashCode.isEven),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(habit.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: st == _CheckState.done ? AppColors.sheetMuted : AppColors.purpleDeep,
                                decoration: st == _CheckState.done ? TextDecoration.lineThrough : null,
                                decorationColor: AppColors.sheetMuted)),
                      ),
                      if (isNew) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(6)),
                          child: const Text('NEW',
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(goal, style: const TextStyle(fontSize: 12, color: AppColors.sheetMuted)),
                ],
              ),
            ),
            if (note != null) ...[
              Text(note,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: st == _CheckState.done ? AppColors.goldDeep : AppColors.sheetMuted)),
              const SizedBox(width: 10),
            ],
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.sheetTrack, shape: BoxShape.circle),
              child: CategoryIcon(habit.categoryId, size: 22),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

enum _CheckState { todo, done, missed, notCounted }

/// 오늘 상태 표시 (12-07, 사용자 "체크 말고 대화를 끝냈다 싶은 아이콘") — 말풍선 모양 34px.
/// 아직: 빈 말풍선 안에 점 세 개(…, 할 말이 남음) · 했음: 보라로 채운 말풍선 + 흰 하트(이야기 끝, 살짝 기울어짐)
/// · 못 함: 주황 말풍선 + … · 반영 안 됨: 회색 말풍선 + 하트.
class _TalkMark extends StatelessWidget {
  const _TalkMark({required this.state, this.tilt = false});
  final _CheckState state;

  /// 다 한 칸을 기울이는 방향 (줄마다 번갈아 — 손으로 찍은 느낌).
  final bool tilt;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color line, Color ink, bool heart) = switch (state) {
      _CheckState.todo => (AppColors.white, AppColors.sheetCheckLine, AppColors.sheetCheckLine, false),
      _CheckState.done => (AppColors.purple, AppColors.purpleDeep, AppColors.white, true),
      _CheckState.missed => (AppColors.orange, AppColors.purpleDeep, AppColors.white, false),
      _CheckState.notCounted => (AppColors.sheetTrack, AppColors.sheetCheckLine, AppColors.sheetMuted, true),
    };
    return AnimatedRotation(
      turns: state == _CheckState.done ? (tilt ? 0.02 : -0.02) : 0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      child: SizedBox(
        width: 36,
        height: 34,
        child: CustomPaint(
          painter: _BubblePainter(fill: fill, line: line),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6), // 꼬리만큼 위로
            child: Center(
              child: heart
                  ? Icon(Icons.favorite, size: 13, color: ink)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Container(width: 4, height: 4, decoration: BoxDecoration(color: ink, shape: BoxShape.circle)),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 둥근 말풍선 + 왼쪽 아래 꼬리.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({required this.fill, required this.line});
  final Color fill;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 2.5;
    final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - 7 - w / 2), const Radius.circular(11));
    final tail = Path()
      ..moveTo(8, size.height - 9)
      ..lineTo(7, size.height - w / 2)
      ..lineTo(17, size.height - 9)
      ..close();
    final shape = Path.combine(PathOperation.union, Path()..addRRect(body), tail);
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
        shape,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.fill != fill || old.line != line;
}
