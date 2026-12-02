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
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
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
              // 흰 판: 장면 아래쪽을 둥글게 덮는다
              Padding(
                padding: const EdgeInsets.only(top: _sheetTop),
                child: Container(
                  constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - _sheetTop)),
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

/// 습관 한 줄: 아이콘 · 이름 · 하루 목표, 오른쪽에 오늘 상태 아이콘(빈 칸 = 미체크, 초록 체크 = 했음, 회색 체크 = 반영 안 됨).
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
    return Semantics(
      label: '${habit.name}, $goal, $label${note != null && st == _CheckState.done ? ' $note' : ''}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        // 방금 등록한 습관만 옅은 버터색 바탕 (흰 판 위에서는 상자 없이 줄만, 11-27)
        decoration: isNew ? BoxDecoration(color: AppColors.butter.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(14)) : null,
        child: Row(
          children: [
            _CheckBox(state: st, tilt: habit.id.hashCode.isEven),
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
    );
  }
}

enum _CheckState { todo, done, missed, notCounted }

/// 오늘 상태 체크칸 (34px, 흰 판 위 — 11-27): 빈 칸 · 보라 체크(살짝 기울어짐) · 주황 X · 회색 체크.
class _CheckBox extends StatelessWidget {
  const _CheckBox({required this.state, this.tilt = false});
  final _CheckState state;

  /// 다 한 칸을 기울이는 방향 (줄마다 번갈아 — 손으로 찍은 느낌).
  final bool tilt;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color line, String? path, Color ink) = switch (state) {
      _CheckState.todo => (AppColors.white, AppColors.sheetCheckLine, null, AppColors.ink),
      _CheckState.done => (AppColors.purple, AppColors.purpleDeep, PixelIcons.checkStroke, AppColors.white),
      _CheckState.missed => (AppColors.orange, AppColors.purpleDeep, 'M4 4l8 8 M12 4l-8 8', AppColors.white),
      _CheckState.notCounted => (AppColors.sheetTrack, AppColors.sheetCheckLine, PixelIcons.checkStroke, AppColors.sheetMuted),
    };
    return AnimatedRotation(
      turns: state == _CheckState.done ? (tilt ? 0.017 : -0.017) : 0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: line, width: 3),
        ),
        child: path == null ? null : PixelIcon(layers: [PixelLayer(path, ink)], size: 16, strokeWidth: 3.5),
      ),
    );
  }
}
