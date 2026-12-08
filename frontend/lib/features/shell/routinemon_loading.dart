import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';

/// 루틴몬 로딩 화면 (12-08, 사용자 "로딩할 때 몬스터를 깨우는 중 — 루틴몬으로 로딩 페이지").
/// 밤 필드에서 루틴몬 세 마리가 자고 있다가(Zz) 차례로 깨어나 폴짝 뛴다. 아래에 "루틴몬을 깨우는 중…"과 한 줄 팁.
/// [error]가 있으면 모두 다시 잠들고 그 문구 + [onRetry] 버튼.
class RoutinemonLoading extends StatefulWidget {
  const RoutinemonLoading({super.key, this.error, this.onRetry});

  final String? error;
  final VoidCallback? onRetry;

  /// 화면에 나오는 문구 (테스트에서 찾는다).
  static const String title = '루틴몬을 깨우는 중';

  @override
  State<RoutinemonLoading> createState() => _RoutinemonLoadingState();
}

class _RoutinemonLoadingState extends State<RoutinemonLoading> with SingleTickerProviderStateMixin {
  /// 한 바퀴 3초: 0~1/3 첫째, 1/3~2/3 둘째, 2/3~1 셋째가 깨어난다. 마지막 조금은 다 같이 깨어 있다가 다시 잔다.
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));

  static const _tips = [
    '오늘 한 습관은 챗봇에게 말로 알려 주면 돼요',
    '체크를 마치면 탐색에서 새 친구를 만날 수 있어요',
    '쓰다듬고 간식을 주면 루틴몬이 더 좋아해요',
    '성실도 80%를 넘긴 날은 출석 도장이 반짝여요',
  ];
  late final String _tip = _tips[Random().nextInt(_tips.length)];

  /// 분야가 다른 첫 세 종 (불꽃 · 번개 · 새싹처럼).
  late final List<MonsterSpecies> _mons = () {
    final seen = <String>{};
    return [
      for (final sp in Catalog.species)
        if (seen.add(sp.categoryId)) sp,
    ].take(3).toList();
  }();

  @override
  void initState() {
    super.initState();
    if (widget.error == null) _c.repeat();
  }

  @override
  void didUpdateWidget(RoutinemonLoading old) {
    super.didUpdateWidget(old);
    if (widget.error != null) {
      _c.stop();
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    return Scaffold(
      backgroundColor: AppColors.introSky,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 밤 필드 (낮 그림을 어둡게)
          const ColorFiltered(
            colorFilter: ColorFilter.mode(Color(0xB3141030), BlendMode.srcATop),
            child: PixelImage(AppAssets.homeField, fit: BoxFit.cover, alignment: Alignment(0, 0.3)),
          ),
          SafeArea(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value;
                final awake = error != null ? 0 : (t * 3.4).floor().clamp(0, 3); // 깨어난 수
                final dots = '.' * ((t * 9).floor() % 3 + 1);
                return Column(
                  children: [
                    const Spacer(flex: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _mons.length; i++) ...[
                          if (i > 0) const SizedBox(width: 14),
                          _Mon(sp: _mons[i], awake: i < awake, t: t, index: i),
                        ],
                      ],
                    ),
                    const SizedBox(height: 36),
                    if (error == null) ...[
                      Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: RoutinemonLoading.title),
                          // 점은 폭이 바뀌지 않게 3칸 자리를 잡아 둔다
                          TextSpan(text: dots.padRight(3)),
                        ]),
                        style: const TextStyle(
                            fontFamily: AppTheme.pixelFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.offWhite),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: i < awake ? 22 : 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: i < awake ? AppColors.gold : AppColors.nightLine2,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(error,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, height: 1.6, color: AppColors.text)),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(width: 180, child: PixelButton(label: '다시 시도', onPressed: widget.onRetry)),
                    ],
                    const Spacer(flex: 2),
                    if (error == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.nightDeep.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.nightLine2, width: 2),
                          ),
                          child: Row(
                            children: [
                              const Text('TIP',
                                  style: TextStyle(
                                      fontFamily: AppTheme.pixelFont,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.gold)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(_tip, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.text)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 루틴몬 한 마리: 자는 중엔 어둡게 + 머리 위 Zz, 깨어나면 밝게 + 폴짝.
class _Mon extends StatelessWidget {
  const _Mon({required this.sp, required this.awake, required this.t, required this.index});
  final MonsterSpecies sp;
  final bool awake;
  final double t;
  final int index;

  @override
  Widget build(BuildContext context) {
    // 깨어 있을 땐 0.4초마다 살짝 뛴다 (마리마다 박자를 조금 어긋나게)
    final phase = (t * 7.5 + index * 0.33) % 1;
    final hop = awake ? -10 * sin(phase * pi).clamp(0.0, 1.0) : 0.0;
    // 자는 중엔 천천히 숨 쉬듯
    final breathe = awake ? 1.0 : 1 + 0.03 * sin((t + index * 0.2) * 2 * pi);
    final zRise = (t * 2 + index * 0.3) % 1;
    return SizedBox(
      width: 92,
      height: 130,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // 그림자
          Positioned(
            bottom: 0,
            child: Container(
              width: 60,
              height: 10,
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(6)),
            ),
          ),
          Positioned(
            bottom: 4,
            child: Transform.translate(
              offset: Offset(0, hop),
              child: Transform.scale(
                scaleY: breathe,
                alignment: Alignment.bottomCenter,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: awake ? 1 : 0.55,
                  child: PixelImage(sp.asset, height: 84),
                ),
              ),
            ),
          ),
          if (!awake)
            Positioned(
              right: 0,
              top: 18 - zRise * 18,
              child: Opacity(
                opacity: 1 - zRise * 0.7,
                child: const Text('Zz',
                    style: TextStyle(
                        fontFamily: AppTheme.pixelFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.purpleSoft)),
              ),
            )
          else
            const Positioned(
              right: 4,
              top: 14,
              child: Text('!',
                  style: TextStyle(
                      fontFamily: AppTheme.pixelFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.gold)),
            ),
        ],
      ),
    );
  }
}
