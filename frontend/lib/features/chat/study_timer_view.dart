import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/audio/bgm.dart';
import '../../core/state/game_state.dart';
import '../../core/state/study_timer.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/pixel_icons.dart';

/// 공부방 장면의 모습 (타이머 상태에서 정한다).
enum _Mood { idle, focus, rest, paused, done }

/// 챗봇 탭 옆 "공부 타이머" 칸 (기획 2026-10-29-AI-챗봇-체크인 3-5, 2026-11-02 공부방으로 개편 — 결정 D-59).
/// 고른 루틴몬(1~3마리)이 공부방 책상에 앉아 같이 공부한다. 뽀모도로(집중 → 쉬는 시간)로 돌고,
/// 집중하는 동안엔 배경음악 대신 공부 소리가 난다 (셸이 [StudySound.track]을 튼다).
/// 끝내면 집중한 분만 오늘 그 습관에 쌓이고 챗봇 체크인 때 미리 채워 준다. 최대 [StudyTimer.maxMinutes]분이면 저절로 끝난다.
class StudyTimerView extends StatefulWidget {
  const StudyTimerView({super.key, required this.timer, this.onSaved, this.onGoChat, this.onClose, this.onPreview});
  final StudyTimer timer;

  /// 끝내서 기록이 쌓였을 때 (분). 셸이 토스트를 띄운다.
  final void Function(int minutes)? onSaved;

  /// [챗봇에 기록하러].
  final VoidCallback? onGoChat;

  /// 맨 위 ◀ (채팅방으로).
  final VoidCallback? onClose;

  /// 설정에서 소리를 고르면 잠깐 들려준다.
  final void Function(BgmTrack track)? onPreview;

  /// 타이머를 쓸 수 있는 습관: 단위가 분인 목표형 (운동 · 공부 · 명상, D-63 — 서버와 같은 기준).
  static List<Habit> timerHabits(GameState s) => [
        for (final h in s.habits)
          if (s.measureOf(h).unit == '분' && s.measureOf(h).mode == ScoringMode.targetRatio) h,
      ];

  /// 같이 공부하는 친구: 고른 몬스터 중 아직 가진 것, 없으면 대화 상대 (그것도 없으면 첫 몬스터).
  static List<OwnedMonster> friendsOf(GameState s, StudyTimer t) {
    final picked = [for (final uid in t.friends) if (s.monsterByUid(uid) case final m?) m];
    if (picked.isNotEmpty) return picked;
    final first = s.monsterByUid(s.chatPartnerUid) ?? s.monsters.firstOrNull;
    return [if (first != null) first];
  }

  /// 시계 글자: 1시간 미만이면 mm:ss, 넘으면 h:mm:ss.
  static String clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final mmss = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return d.inHours > 0 ? '${d.inHours}:$mmss' : mmss;
  }

  @override
  State<StudyTimerView> createState() => _StudyTimerViewState();
}

class _StudyTimerViewState extends State<StudyTimerView> {
  Timer? _tick;
  /// 0.6초마다 바뀌는 박자 (몬스터 움직임 · 반짝임).
  int _beat = 0;

  /// 방금 끝낸 기록 (다시 시작하기 전까지 "수고했어" 장면).
  int? _doneMinutes;
  int _doneTomatoes = 0;

  StudyTimer get t => widget.timer;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 600), (_) {
      if (!mounted) return;
      if (t.overLimit) {
        _stop(auto: true);
        return;
      }
      setState(() => _beat++);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _start(String habitId) {
    _doneMinutes = null;
    t.start(habitId);
  }

  void _stop({bool auto = false}) {
    final got = t.sessionTomatoes;
    final m = t.stop();
    setState(() {
      _doneMinutes = m;
      _doneTomatoes = got;
    });
    widget.onSaved?.call(m);
    if (auto && mounted) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: const Text('${StudyTimer.maxMinutes ~/ 60}시간이 지나서 타이머를 멈췄어요. 아직 집중하는 중이면 다시 시작해 주세요!'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('확인'))],
        ),
      );
    }
  }

  _Mood get _mood {
    if (t.idle) return _doneMinutes != null ? _Mood.done : _Mood.idle;
    if (t.isPaused) return _Mood.paused;
    return t.phase == StudyPhase.focus ? _Mood.focus : _Mood.rest;
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final habits = StudyTimerView.timerHabits(s);
    if (habits.isEmpty) {
      return Column(
        children: [
          _topRow(),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('시간(분) 습관이 없어요.\n홈 › 습관에서 운동 · 공부 · 명상 시간 습관을 추가하면 타이머를 쓸 수 있어요.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.7, color: AppColors.textMuted)),
              ),
            ),
          ),
        ],
      );
    }
    // 집중 모드 (12-07, 사용자 "타이머에만 집중"): 위 · 아래 바 없이 큰 원 시계 하나 + 버튼만.
    // 공부방 장면 · 칠판 · 친구 줄은 뺐다. 같이 공부하는 친구는 원 아래 작은 얼굴로, 누르면 바꾼다.
    return AnimatedBuilder(
      animation: t,
      builder: (context, _) {
        // 재는 중인 습관 → 마지막에 고른 습관 → 첫 습관
        final current = t.habitId ?? t.pickedHabitId;
        final habit = habits.firstWhere((h) => h.id == current, orElse: () => habits.first);
        final friends = StudyTimerView.friendsOf(s, t);
        final mood = _mood;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _topRow(),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final ring = min(box.maxWidth - 72, box.maxHeight - 120).clamp(180.0, 300.0);
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _ring(habit, mood, ring),
                        const SizedBox(height: 18),
                        _companions(s, friends, mood),
                        if (habits.length > 1 && t.idle) ...[
                          const SizedBox(height: 14),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: _habitChips(habits, habit),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.paddingOf(context).bottom),
              child: _buttons(habit, mood),
            ),
          ],
        );
      },
    );
  }

  /// 맨 위 한 줄: ◀ 나가기 · 제목 · 설정 톱니.
  Widget _topRow() {
    Widget round(Widget child) => Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.nightRaised,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.nightLine2, width: 2),
          ),
          child: child,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: '채팅방으로',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onClose,
              child: round(const Text('◀', style: TextStyle(fontSize: 14, color: AppColors.text))),
            ),
          ),
          const Expanded(
            child: Text('집중 타이머',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
          ),
          Semantics(
            button: true,
            label: '타이머 설정',
            child: GestureDetector(
              key: const ValueKey('timer_settings'),
              onTap: _openSettings,
              child: round(const PixelIcon(layers: [
                PixelLayer(PixelIcons.gear, AppColors.textMuted),
                PixelLayer(PixelIcons.gearHole, AppColors.nightRaised),
              ], size: 20)),
            ),
          ),
        ],
      ),
    );
  }

  /// 큰 원 시계: 바깥 고리가 이번 단계가 얼마나 지났는지, 가운데 남은 시간.
  Widget _ring(Habit habit, _Mood mood, double size) {
    final status = switch (mood) {
      _Mood.idle => t.free ? '준비 · 자유' : '준비 · ${t.focusMinutes}분 집중',
      _Mood.focus => t.free ? '집중 중' : '${t.round}번째 집중',
      _Mood.rest => '쉬는 시간 (${t.breakMinutes}분)',
      _Mood.paused => '잠깐 멈춤',
      _Mood.done => _doneTomatoes > 0 ? '수고했어! 토마토 $_doneTomatoes개' : '수고했어!',
    };
    final shown = mood == _Mood.done ? Duration(minutes: _doneMinutes ?? 0) : t.display;
    final total = (t.phase == StudyPhase.rest ? t.breakMinutes : t.focusMinutes) * 60;
    final progress = switch (mood) {
      _Mood.idle => 0.0,
      _Mood.done => 1.0,
      _ => t.free ? (t.elapsed.inSeconds % 3600) / 3600 : 1 - t.display.inSeconds / max(total, 1),
    };
    final color = mood == _Mood.rest ? AppColors.sky : AppColors.gold;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(progress: progress.clamp(0.0, 1.0), color: color),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(status, style: TextStyle(fontSize: 13, color: mood == _Mood.rest ? AppColors.sky : AppColors.goldLight)),
              const SizedBox(height: 6),
              FittedBox(
                child: Text(
                  StudyTimerView.clock(shown),
                  key: const ValueKey('timer_clock'),
                  style: TextStyle(
                      fontFamily: AppTheme.pixelFont,
                      fontSize: size * 0.22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: mood == _Mood.paused ? AppColors.textMuted : AppColors.offWhite),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text('${habit.name} · 오늘 ${t.todayMinutes(habit.id)}분',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 원 아래 한 줄: 같이 공부하는 친구 얼굴(누르면 바꾸기) · 오늘 모은 토마토.
  Widget _companions(GameState s, List<OwnedMonster> friends, _Mood mood) {
    final tomatoes = t.todayTomatoes() + (t.idle ? 0 : t.sessionTomatoes);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Semantics(
          button: true,
          label: '함께할 친구 바꾸기',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: s.monsters.isEmpty ? null : () => _openFriends(s, friends),
            child: Row(
              children: [
                for (final m in friends) ...[_Avatar(m, size: 32), const SizedBox(width: 4)],
              ],
            ),
          ),
        ),
        if (tomatoes > 0) ...[
          const SizedBox(width: 12),
          const _Tomato(size: 16),
          const SizedBox(width: 4),
          Text('×$tomatoes', style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
        ],
      ],
    );
  }
  Widget _habitChips(List<Habit> habits, Habit habit) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final h in habits)
          ChoiceChip(
            label: Text(h.name),
            selected: h.id == habit.id,
            showCheckmark: false,
            disabledColor: h.id == habit.id ? AppColors.purpleDeep : AppColors.nightRaised,
            onSelected: t.idle ? (_) => t.pickHabit(h.id) : null,
            selectedColor: AppColors.purpleDeep,
            backgroundColor: AppColors.nightRaised,
            labelStyle: TextStyle(color: h.id == habit.id ? AppColors.goldLight : AppColors.text, fontSize: 13),
            side: BorderSide(color: h.id == habit.id ? AppColors.gold : AppColors.nightLine2, width: 2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
      ],
    );
  }

  Widget _buttons(Habit habit, _Mood mood) {
    Widget pair(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
    switch (mood) {
      case _Mood.idle:
        return RoundBlockButton(
            label: '같이 집중 시작', onPressed: () => _start(habit.id), color: AppColors.gold, shadowColor: AppColors.goldShadow);
      case _Mood.done:
        return pair(
          RoundBlockButton(
              label: '한 번 더', onPressed: () => _start(habit.id), color: AppColors.introFloor, textColor: AppColors.text),
          RoundBlockButton(
              label: '챗봇에 기록하러', onPressed: widget.onGoChat, color: AppColors.purple, textColor: AppColors.white),
        );
      case _Mood.focus || _Mood.rest || _Mood.paused:
        return pair(
          RoundBlockButton(
            label: t.running ? '일시정지' : '이어서',
            onPressed: t.running ? t.pause : t.resume,
            color: AppColors.introFloor,
            textColor: AppColors.text,
          ),
          RoundBlockButton(label: '끝내기', onPressed: _stop, color: AppColors.gold, shadowColor: AppColors.goldShadow),
        );
    }
  }

  // ---------- 내 루틴몬 (친구 고르기) ----------
  void _openFriends(GameState s, List<OwnedMonster> shown) {
    if (t.friends.isEmpty) t.setFriends([for (final m in shown) m.uid]);
    String filter = 'all';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.scrim,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AnimatedBuilder(
          animation: t,
          builder: (ctx, _) {
            final cats = [for (final c in Catalog.categories) if (s.monsters.any((m) => _cat(m) == c.id)) c];
            final list = [for (final m in s.monsters) if (filter == 'all' || _cat(m) == filter) m];
            final picked = [for (final uid in t.friends) if (s.monsterByUid(uid) case final m?) m];
            return _Sheet(
              height: MediaQuery.sizeOf(ctx).height * 0.72,
              children: [
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('내 루틴몬',
                        style: TextStyle(
                            fontFamily: AppTheme.pixelFont, fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text('함께할 친구를 골라요 · 최대 ${StudyTimer.maxFriends}마리',
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (id, label) in [('all', '전체'), for (final c in cats) (c.id, c.short)])
                      _Pill(label: label, on: filter == id, onTap: () => setSheet(() => filter = id)),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.82,
                    children: [
                      for (final m in list)
                        _CollectionCard(
                          monster: m,
                          order: t.friends.indexOf(m.uid) + 1,
                          onTap: () => t.toggleFriend(m.uid),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final m in picked) ...[_Avatar(m, size: 28), const SizedBox(width: 4)],
                    const SizedBox(width: 4),
                    Text('${picked.length}마리 골랐어요', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    const Spacer(),
                    SizedBox(
                      width: 96,
                      child: RoundBlockButton(
                          label: '완료', height: 46, color: AppColors.gold, onPressed: () => Navigator.pop(ctx)),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _cat(OwnedMonster m) => Catalog.speciesById(m.speciesId).categoryId;

  // ---------- 타이머 설정 (톱니바퀴) ----------
  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.scrim,
      builder: (ctx) => AnimatedBuilder(
        animation: t,
        builder: (ctx, _) {
          final locked = !t.idle;
          Widget stepper(String label, int value, int step, void Function(int) set) {
            final off = t.free || locked;
            Widget btn(String text, int d) => _SquareButton(
                  text: text,
                  onTap: off ? null : () => set(value + d),
                );
            return Opacity(
              opacity: off ? 0.35 : 1,
              child: Row(
                children: [
                  SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.text))),
                  btn('−', -step),
                  Expanded(
                    child: Text('$value분',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontFamily: AppTheme.pixelFont,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text)),
                  ),
                  btn('+', step),
                ],
              ),
            );
          }

          return _Sheet(
            children: [
              const Text('타이머 설정',
                  style: TextStyle(
                      fontFamily: AppTheme.pixelFont, fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 14),
              _Box(children: [
                Row(
                  children: [
                    const _Tomato(size: 16),
                    const SizedBox(width: 8),
                    const Text('뽀모도로',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.goldLight)),
                    const Spacer(),
                    const Text('시간 제한 없이', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    const SizedBox(width: 8),
                    _Switch(on: t.free, onTap: locked ? null : () => t.setFree(!t.free)),
                  ],
                ),
                const SizedBox(height: 12),
                stepper('집중 시간', t.focusMinutes, 5, t.setFocusMinutes),
                const SizedBox(height: 12),
                stepper('쉬는 시간', t.breakMinutes, 1, t.setBreakMinutes),
                if (locked) ...[
                  const SizedBox(height: 10),
                  const Text('재는 중엔 시간을 바꿀 수 없어요. 끝낸 뒤 바꿔 주세요.',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ]),
              const SizedBox(height: 14),
              _Box(children: [
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('집중 소리',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.purpleSoft)),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text('집중하는 동안 배경음악 대신 들려요',
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final snd in StudySound.values)
                  InkWell(
                    onTap: () {
                      t.setSound(snd);
                      widget.onPreview?.call(snd.track);
                    },
                    child: SizedBox(
                      height: 42,
                      child: Row(
                        children: [
                          const SizedBox(width: 6),
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: t.sound == snd ? AppColors.gold : AppColors.nightLine2, width: 2),
                            ),
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle, color: t.sound == snd ? AppColors.gold : Colors.transparent),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(snd.label, style: const TextStyle(fontSize: 14, color: AppColors.text)),
                          const Spacer(),
                          Text(snd.hint, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              const Text(
                '끝내면 집중한 시간만 오늘 그 습관 기록에 쌓여요 (쉬는 시간은 빼고). 챗봇 체크인 때 미리 채워 줘요. '
                '한 번에 최대 ${StudyTimer.maxMinutes ~/ 60}시간 · 앱을 닫아도 이어서 재요.',
                style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),
              RoundBlockButton(label: '완료', height: 48, color: AppColors.gold, onPressed: () => Navigator.pop(ctx)),
            ],
          );
        },
      ),
    );
  }
}

/// 집중 모드의 원 고리 (12-07): 어두운 바탕 고리 위에 지난 만큼 색 고리를 12시부터 시계 방향으로.
class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 10.0;
    final rect = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final base = Paint()
      ..color = AppColors.nightLine2
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    canvas.drawArc(rect, 0, 2 * pi, false, base);
    if (progress <= 0) return;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    canvas.drawArc(rect, -pi / 2, 2 * pi * progress, false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}

/// 토마토 (뽀모도로 한 번 = 하나).
class _Tomato extends StatelessWidget {
  const _Tomato({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            top: size * 0.15,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.redSoft,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.ink, width: 1.5),
              ),
            ),
          ),
          Positioned(
            left: size * 0.3,
            top: 0,
            child: Container(
              width: size * 0.4,
              height: size * 0.28,
              decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(2)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.monster, {required this.size});
  final OwnedMonster monster;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.purpleDeep,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.gold, width: 2),
      ),
      child: PixelImage(Catalog.speciesById(monster.speciesId).assetAt(monster.level)),
    );
  }
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({required this.monster, required this.order, required this.onTap});
  final OwnedMonster monster;

  /// 고른 순서 (0이면 안 고름).
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sp = Catalog.speciesById(monster.speciesId);
    final cat = Catalog.category(sp.categoryId);
    final on = order > 0;
    return Semantics(
      button: true,
      selected: on,
      label: sp.name,
      child: GestureDetector(
        key: ValueKey('friend_${monster.uid}'),
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
              decoration: BoxDecoration(
                color: on ? AppColors.purpleDeep : AppColors.nightRaised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? AppColors.gold : AppColors.nightLine2, width: 2),
              ),
              child: Column(
                children: [
                  Expanded(child: PixelImage(sp.assetAt(monster.level), alignment: Alignment.bottomCenter)),
                  const SizedBox(height: 4),
                  Text(sp.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text)),
                  Text('${cat.short} · Lv.${monster.level}', style: TextStyle(fontSize: 11, color: cat.color)),
                ],
              ),
            ),
            if (on)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.ink, width: 2),
                  ),
                  child: Text('$order',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 아래에서 올라오는 시트 (손잡이 + 내용).
class _Sheet extends StatelessWidget {
  const _Sheet({required this.children, this.height});
  final List<Widget> children;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      decoration: const BoxDecoration(
        color: AppColors.nightPanel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: AppColors.nightLine2, width: 2)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: AppColors.sheetHandle, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.nightRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.nightLine2, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: on ? AppColors.purpleDeep : AppColors.nightRaised,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: on ? AppColors.gold : AppColors.nightLine2, width: 2),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: on ? AppColors.goldLight : AppColors.textMuted)),
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.text, required this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.introFloor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.ink, width: 2),
        ),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.on, required this.onTap});
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      label: '자유 모드',
      child: GestureDetector(
        key: const ValueKey('timer_free'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 46,
          height: 26,
          padding: const EdgeInsets.all(2),
          alignment: on ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: on ? AppColors.green : AppColors.nightLine2,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.ink, width: 2),
          ),
          child: Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(color: AppColors.cream, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
