import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/comic_bubble.dart';
import '../../core/widgets/pixel_widgets.dart';

/// 홈 위쪽 필드 장면 (11-27 홈 개편, 시안 C2): 가로 꽉 찬 필드 배경 위에
/// 구름이 흐르고, 반짝이가 깜빡이고, 루틴몬이 숨 쉬다 가끔 점프한다. 왼쪽 위에 만화 말풍선.
///
/// 움직임은 컨트롤러 하나(60초 반복)의 시간으로 모두 계산한다 — 주기는 60초를 나누어떨어지게 골라
/// 한 바퀴가 끝나도 끊기지 않는다. [animate]가 거짓이거나 화면이 가려지면(TickerMode) 멈춘다.
class HomeScene extends StatefulWidget {
  const HomeScene({
    super.key,
    required this.height,
    this.monsterAsset,
    this.line,
    this.lineSub,
    this.onTapBubble,
    this.animate = true,
    this.monsterX = 0,
    this.monsterHeight = 128,
    this.ground = 56,
    this.excited = false,
    this.bubbleTop = 16,
  });

  final double height;

  /// 루틴몬 그림 (없으면 배경만).
  final String? monsterAsset;

  /// 말풍선 한마디 (없으면 말풍선 없음).
  final String? line;
  final String? lineSub;
  final VoidCallback? onTapBubble;

  /// 홈이 보이는 중일 때만 움직인다.
  final bool animate;

  /// 루틴몬 가로 위치 (-1 왼쪽 ~ 0 가운데 ~ 1 오른쪽) · 키 · 바닥에서 띄울 높이 — 새 습관 화면은 오른쪽에 작게 (11-27).
  final double monsterX;
  final double monsterHeight;
  final double ground;

  /// 신났을 때 (등록 직후): 쉬지 않고 통통 뛴다.
  final bool excited;

  /// 말풍선 위쪽 여백 — 홈은 장면 위에 상단 칩이 떠 있어 그 아래로 (12-02).
  final double bubbleTop;

  @override
  State<HomeScene> createState() => _HomeSceneState();
}

class _HomeSceneState extends State<HomeScene>
    with SingleTickerProviderStateMixin {
  static const _loop = 60.0; // 초
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HomeScene old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final run = widget.animate && !reduce;
    if (run && !_c.isAnimating) {
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 0 ~ 1 사이 주기 위치.
  static double _phase(double sec, double period, [double offset = 0]) =>
      ((sec / period) + offset) % 1.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final sec = _c.value * _loop;
            // 점프: 3초마다 한 번 (앞 70%는 가만히, 뒤에서 높이 뛰고 작게 한 번 더 통)
            // 신났으면 0.6초마다 쉬지 않고 통통
            final jp = _phase(sec, 3);
            final jump = widget.excited
                ? math.sin(_phase(sec, 0.6) * math.pi) * 22
                : jp < 0.7
                    ? 0.0
                    : jp < 0.85
                        ? math.sin((jp - 0.7) / 0.15 * math.pi) * 26
                        : math.sin((jp - 0.85) / 0.15 * math.pi) * 6;
            final mh = widget.monsterHeight;
            final mx = (widget.monsterX + 1) / 2 * w; // 루틴몬 가운데 x
            final sw = mh * 0.75; // 그림자 너비
            final breathe = math.sin(_phase(sec, 2.4) * 2 * math.pi) * 0.035;
            final wobble = math.sin(_phase(sec, 3) * 2 * math.pi) * 0.018;
            double cloudX(double period, double off) =>
                _phase(sec, period, off) * (w + 160) - 140;
            double twinkle(double off) =>
                (math.sin(_phase(sec, 2, off) * 2 * math.pi) + 1) / 2;

            return Stack(
              clipBehavior: Clip.hardEdge,
              fit: StackFit.expand,
              children: [
                const Image(
                  image: AssetImage(AppAssets.homeField),
                  fit: BoxFit.cover,
                  alignment: Alignment(0, -0.3), // 위 나무 줄 + 가운데 흙마당이 같이 보이게
                  filterQuality: FilterQuality.none,
                ),
                _Cloud(
                    left: cloudX(30, 0.1), top: 34, width: 80, opacity: 0.92),
                _Cloud(
                    left: cloudX(60, 0.55), top: 70, width: 56, opacity: 0.8),
                _Cloud(left: cloudX(20, 0.8), top: 20, width: 44, opacity: 0.7),
                _Sparkle(
                    left: w * 0.2,
                    top: widget.height * 0.62,
                    size: 14,
                    t: twinkle(0)),
                _Sparkle(
                    left: w * 0.8,
                    top: widget.height * 0.68,
                    size: 18,
                    t: twinkle(0.5)),
                if (widget.monsterAsset != null) ...[
                  // 그림자: 뛰면 작고 옅어진다
                  Positioned(
                    left: mx - sw / 2,
                    bottom: widget.ground - 6,
                    child: Opacity(
                      opacity: (0.32 - jump / 26 * 0.18).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scaleX: 1 - jump / 26 * 0.4,
                        child: Container(
                          width: sw,
                          height: sw / 6,
                          decoration: BoxDecoration(
                              color: AppColors.fieldShadow,
                              borderRadius: BorderRadius.all(
                                  Radius.elliptical(sw / 2, sw / 12))),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: mx - w,
                    width: w * 2,
                    bottom: widget.ground + jump,
                    child: Center(
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.diagonal3Values(
                            1 + breathe, 1 - breathe, 1),
                        child: PixelImage(widget.monsterAsset!, height: mh),
                      ),
                    ),
                  ),
                ],
                if (widget.line != null)
                  Positioned(
                    left: 20,
                    right: 20,
                    top: widget.bubbleTop,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Transform.rotate(
                        angle: wobble,
                        alignment: Alignment.bottomCenter,
                        child: ComicBubble(
                            text: widget.line!,
                            sub: widget.lineSub,
                            onTap: widget.onTapBubble,
                            maxWidth: 300),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      }),
    );
  }
}

class _Cloud extends StatelessWidget {
  const _Cloud(
      {required this.left,
      required this.top,
      required this.width,
      required this.opacity});
  final double left;
  final double top;
  final double width;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final h = width * 0.3;
    return Positioned(
      left: left,
      top: top - h * 0.5,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: SizedBox(
            width: width + width * 0.3,
            height: h * 1.6,
            child: Stack(children: [
              Positioned(left: 0, bottom: 0, child: _blob(width, h)),
              Positioned(
                  left: width * 0.28,
                  top: 0,
                  child: _blob(width * 0.5, h * 1.1)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _blob(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
          color: AppColors.white, borderRadius: BorderRadius.circular(h)));
}

/// 네 갈래 반짝이: [t] 0 ~ 1 로 커지고 밝아진다.
class _Sparkle extends StatelessWidget {
  const _Sparkle(
      {required this.left,
      required this.top,
      required this.size,
      required this.t});
  final double left;
  final double top;
  final double size;
  final double t;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.15 + 0.85 * t,
          child: Transform.rotate(
            angle: t * math.pi / 4,
            child: Transform.scale(
                scale: 0.5 + 0.5 * t,
                child: CustomPaint(
                    size: Size.square(size), painter: _StarPainter())),
          ),
        ),
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.width / 2;
    final k = s.width * 0.1;
    final p = Path()
      ..moveTo(c, 0)
      ..lineTo(c + k, c - k)
      ..lineTo(s.width, c)
      ..lineTo(c + k, c + k)
      ..lineTo(c, s.height)
      ..lineTo(c - k, c + k)
      ..lineTo(0, c)
      ..lineTo(c - k, c - k)
      ..close();
    canvas.drawPath(p, Paint()..color = AppColors.sparkle);
  }

  @override
  bool shouldRepaint(_StarPainter old) => false;
}
