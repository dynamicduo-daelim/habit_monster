import 'package:flutter/material.dart';

import '../../core/constants/economy.dart';
import '../../core/state/game_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/results.dart';
import '../shell/game_action.dart';

/// 통계 (시안 "통계", 4-4 · 12-08 시안 A로 개편): 홈과 같은 밝은 바탕 위 흰 카드.
/// 연속 출석 · 이번 주 평균 → 최근 7일 성실도 막대 → **습관별 성적**(습관마다 7일 점) → 카테고리 레벨.
/// 탭을 열 때마다 [GameRepository.loadStats]로 새로 불러온다 (체크인 뒤 바로 반영되게). 막대 값은 달성률 %.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.active = true});

  /// 지금 보이는 탭인지. 꺼져 있다가 켜지면 다시 불러온다.
  final bool active;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsData? _data;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant StatsScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _failed = false);
    final data = await runGameAction(context, (r) => r.loadStats());
    if (!mounted) return;
    setState(() {
      if (data != null) _data = data;
      _failed = data == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    Widget body;
    if (d == null) {
      // 안 보이는 탭(IndexedStack 뒤)에서 로딩 원이 계속 돌지 않게 — 탭을 열 때 불러온다
      body = !widget.active
          ? const SizedBox.shrink()
          : Center(
              child: _failed
                  ? SizedBox(width: 180, child: PixelButton(label: '다시 시도', onPressed: _load))
                  : const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.purple)),
            );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('통계',
              style: TextStyle(
                  fontFamily: AppTheme.pixelFont, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
          const SizedBox(height: 14),
          _TopTiles(d),
          const SizedBox(height: 14),
          _SincerityCard(d),
          if (d.habits.isNotEmpty) ...[
            const SizedBox(height: 14),
            _HabitScoreCard(d.habits),
          ],
          const SizedBox(height: 14),
          _Card(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Title('카테고리별 레벨'),
                for (final c in Catalog.categories) _CategoryRow(category: c, level: d.categories[c.id]),
              ],
            ),
          ),
        ],
      );
    }
    return ColoredBox(color: AppColors.statPage, child: body);
  }
}

/// 흰 카드 (모서리 18 · 옅은 보라 테두리).
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.habitPanel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.habitLine, width: 2),
        ),
        child: child,
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.purpleDeep))),
          if (trailing != null) Text(trailing!, style: const TextStyle(fontSize: 12, color: AppColors.habitMuted)),
        ],
      );
}

/// 맨 위 두 칸: 연속 출석(+ 최근 14일 점) · 이번 주 평균.
class _TopTiles extends StatelessWidget {
  const _TopTiles(this.d);
  final StatsData d;

  @override
  Widget build(BuildContext context) {
    final avg = d.averageRate;
    Widget tile(String label, String value, Color color, Widget sub) => Expanded(
          child: _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: AppColors.habitMuted)),
                const SizedBox(height: 4),
                Text(value,
                    style: TextStyle(
                        fontFamily: AppTheme.pixelFont, fontSize: 26, fontWeight: FontWeight.w700, color: color)),
                const SizedBox(height: 4),
                sub,
              ],
            ),
          ),
        );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile(
            '연속 출석',
            '${d.currentStreak}일',
            AppColors.purple,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('최장 기록 ${d.longestStreak}일', style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted)),
                const SizedBox(height: 6),
                // 최근 14일 출석 점 (오늘은 금색)
                Row(
                  children: [
                    for (var i = 0; i < d.last14Days.length; i++) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: d.last14Days[i]
                                  ? (i == d.last14Days.length - 1 ? AppColors.gold : AppColors.purple)
                                  : AppColors.habitSoft,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          tile(
            '이번 주 평균',
            avg == null ? '-' : '$avg%',
            AppColors.goldDeep,
            Text(
              avg == null
                  ? '아직 체크한 날이 없어요'
                  : avg >= goalRate
                      ? '목표 $goalRate% 넘었어요!'
                      : '목표 $goalRate%까지 ${goalRate - avg}%',
              style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _SincerityCard extends StatelessWidget {
  const _SincerityCard(this.d);
  final StatsData d;

  static const double _chartHeight = 140;

  @override
  Widget build(BuildContext context) {
    final last = d.last7Days.length - 1;
    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title('성실도 그래프 · 최근 7일', trailing: '점선 = 목표 $goalRate%'),
          const SizedBox(height: 14),
          SizedBox(
            height: _chartHeight,
            child: Stack(
              children: [
                // 목표 80% 점선
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: _Bar.maxBar * goalRate / 100,
                  child: CustomPaint(size: Size(double.infinity, 2), painter: _DashPainter()),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i <= last; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: _Bar(rate: d.last7Days[i].$2)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i <= last; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Text(i == last ? '오늘' : d.last7Days[i].$1,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12,
                          color: i == last ? AppColors.purpleDeep : AppColors.habitMuted,
                          fontWeight: i == last ? FontWeight.w700 : FontWeight.w400)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// 목표선 (달성률 %).
const int goalRate = 80;

/// 달성률에 따른 막대 색: 80% 이상 보라 · 50 ~ 79% 옅은 보라 · 50% 미만 주황 (12-08 — 밝은 판에 맞춤, 전엔 민트 · 노랑 · 코랄).
Color rateColor(int rate) => rate >= goalRate ? AppColors.purple : (rate >= 50 ? AppColors.statMid : AppColors.statMiss);

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.sheetCheckLine
      ..strokeWidth = 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 1), Offset((x + 4).clamp(0, size.width), 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 막대 하나: 위에 값, 높이 = 달성률 % (최소 4). 색 = [rateColor]. 체크인 안 한 날은 "-"만.
class _Bar extends StatelessWidget {
  const _Bar({required this.rate});
  final int? rate;

  static const double maxBar = 112;

  @override
  Widget build(BuildContext context) {
    final r = rate;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(r == null ? '-' : '$r',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.habitMuted)),
        const SizedBox(height: 4),
        Container(
          height: r == null ? 6 : (r.clamp(0, 100) / 100 * maxBar).clamp(4, maxBar).toDouble(),
          decoration: BoxDecoration(
            color: r == null ? AppColors.habitLine : rateColor(r),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4)),
          ),
        ),
      ],
    );
  }
}

/// 습관별 성적 (12-08 사용자 "습관마다 잘했는지"): 습관마다 최근 7일 점 + 해낸 날 수 + 한마디 알약.
class _HabitScoreCard extends StatelessWidget {
  const _HabitScoreCard(this.habits);
  final List<HabitWeek> habits;

  @override
  Widget build(BuildContext context) {
    // 가장 많이 놓친 습관 한 줄 안내 (놓친 날이 2일 이상일 때만)
    final worst = [...habits]..sort((a, b) => (b.recordedCount - b.doneCount).compareTo(a.recordedCount - a.doneCount));
    final missed = worst.isEmpty ? 0 : worst.first.recordedCount - worst.first.doneCount;
    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title('습관별 성적 · 최근 7일', trailing: '오래된 날 → 오늘'),
          const SizedBox(height: 8),
          const Row(
            children: [
              _Legend(fill: AppColors.purple, label: '했어'),
              SizedBox(width: 12),
              _Legend(fill: AppColors.statMiss, label: '못 했어'),
              SizedBox(width: 12),
              _Legend(line: AppColors.sheetCheckLine, label: '기록 없음'),
            ],
          ),
          for (final h in habits) _HabitWeekRow(h),
          if (missed >= 2)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Text('${worst.first.name}은(는) 최근 7일 중 $missed번 놓쳤어요. 내일은 꼭 같이 해요!',
                  style: const TextStyle(fontSize: 12, height: 1.5, color: AppColors.habitMuted)),
            )
          else
            const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({this.fill, this.line, required this.label});
  final Color? fill;
  final Color? line;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill ?? AppColors.habitPanel,
              border: line == null ? null : Border.all(color: line!, width: 2),
            ),
          ),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted)),
        ],
      );
}

class _HabitWeekRow extends StatelessWidget {
  const _HabitWeekRow(this.h);
  final HabitWeek h;

  @override
  Widget build(BuildContext context) {
    final rec = h.recordedCount;
    final rate = rec == 0 ? null : h.doneCount / rec;
    final (String grade, Color bg, Color ink) = rate == null
        ? ('기록 없음', AppColors.habitSoft, AppColors.habitMuted)
        : rate >= 0.99
            ? ('완벽해', AppColors.gradeGoodBg, AppColors.gradeGoodInk)
            : rate >= 0.7
                ? ('잘하고 있어', AppColors.gradeGoodBg, AppColors.gradeGoodInk)
                : ('조금 아쉬워', AppColors.gradeLowBg, AppColors.gradeLowInk);
    return Semantics(
      label: '${h.name}, 최근 7일 중 ${h.doneCount}일 해냄, $grade',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.habitLine, width: 2))),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.habitSoft, shape: BoxShape.circle),
              child: CategoryIcon(h.categoryId, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      for (final day in h.days) ...[
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: day == true
                                ? AppColors.purple
                                : day == false
                                    ? AppColors.statMiss
                                    : AppColors.habitPanel,
                            border: day == null ? Border.all(color: AppColors.sheetCheckLine, width: 2) : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${h.doneCount}/${h.days.length}',
                    style: const TextStyle(
                        fontFamily: AppTheme.pixelFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.purpleDeep)),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                  child: Text(grade, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category, required this.level});
  final HabitCategory category;
  final CategoryLevel? level;

  @override
  Widget build(BuildContext context) {
    final lv = level;
    final color = lv != null ? category.color : AppColors.sheetCheckLine;
    final pct = lv == null ? 0.0 : (lv.isMax ? 1.0 : lv.current / lv.needed);
    final sub = lv == null
        ? '도감을 채우면 열려요'
        : lv.isMax
            ? '최고 레벨 달성!'
            : '다음 레벨까지 ${lv.needed - lv.current} 성실도 · 레벨업마다 +${Economy.categoryLevelUpGold}G';
    return Opacity(
      opacity: lv != null ? 1 : 0.6,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.habitSoft, shape: BoxShape.circle),
              child: CategoryIcon(category.id, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(category.name,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.purpleDeep))),
                      Text(lv != null ? 'Lv.${lv.level}' : '미등록',
                          style: TextStyle(
                              fontFamily: AppTheme.pixelFont,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: lv != null ? AppColors.purple : AppColors.habitMuted)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 8,
                      color: AppColors.habitSoft,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: pct.clamp(0, 1).toDouble(),
                        heightFactor: 1,
                        child: ColoredBox(color: color),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(sub, style: const TextStyle(fontSize: 11.5, color: AppColors.habitMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
