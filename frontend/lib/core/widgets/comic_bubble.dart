import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 만화 말풍선 (11-27 홈 개편): 흰 바탕 · 굵은 남색 외곽선 · 아래 꼬리 · 오른쪽 아래 그림자.
/// 처음 나타날 때와 글이 바뀔 때 튀어나오듯 커진다. [onTap]이 있으면 눌러서 대화로 간다.
class ComicBubble extends StatefulWidget {
  const ComicBubble({super.key, required this.text, this.sub, this.onTap, this.tailAt = 0.62, this.maxWidth = 250});

  /// 큰 글 (한마디).
  final String text;

  /// 작은 둘째 줄 (예: "눌러서 이야기하기 ▸").
  final String? sub;
  final VoidCallback? onTap;

  /// 꼬리 위치 — 말풍선 너비의 몇 % 지점 (0 ~ 1).
  final double tailAt;
  final double maxWidth;

  @override
  State<ComicBubble> createState() => _ComicBubbleState();
}

class _ComicBubbleState extends State<ComicBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..forward();

  @override
  void didUpdateWidget(ComicBubble old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bubble = CustomPaint(
      painter: _BubblePainter(tailAt: widget.tailAt),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Padding(
          // 아래 꼬리(18) · 오른쪽 그림자(5)만큼 비워 둔다
          padding: const EdgeInsets.fromLTRB(16, 11, 21, 29),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.text,
                  style: const TextStyle(
                      fontFamily: AppTheme.pixelFont, fontSize: 14.5, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.purpleDeep)),
              if (widget.sub != null) ...[
                const SizedBox(height: 2),
                Text(widget.sub!,
                    style: const TextStyle(fontFamily: AppTheme.pixelFont, fontSize: 12, height: 1.3, color: AppColors.sheetMuted)),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: widget.onTap != null,
      label: widget.text,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: CurvedAnimation(parent: _pop, curve: Curves.elasticOut),
          alignment: Alignment(widget.tailAt * 2 - 1, 1),
          child: bubble,
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.tailAt});
  final double tailAt;

  static const _stroke = 3.0;
  static const _tail = 18.0;
  static const _shadow = 5.0;

  Path _shape(Size size) {
    final w = size.width - _shadow;
    final h = size.height - _tail - _shadow;
    final body = Path()..addRRect(RRect.fromLTRBR(_stroke / 2, _stroke / 2, w - _stroke / 2, h, const Radius.circular(24)));
    final x = (w * tailAt).clamp(28.0, w - 28.0);
    // 살짝 휜 만화 꼬리: 몸통 아래에서 오른쪽 아래로 뻗는다
    final tail = Path()
      ..moveTo(x - 14, h - 4)
      ..quadraticBezierTo(x - 2, h + 2, x + 4, h + _tail - 2)
      ..quadraticBezierTo(x + 6, h + 6, x + 12, h - 4)
      ..close();
    return Path.combine(PathOperation.union, body, tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = _shape(size);
    canvas.drawPath(p.shift(const Offset(_shadow - 1, _shadow)), Paint()..color = AppColors.purpleDeep.withValues(alpha: 0.9));
    canvas.drawPath(p, Paint()..color = AppColors.white);
    canvas.drawPath(
        p,
        Paint()
          ..color = AppColors.purpleDeep
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.tailAt != tailAt;
}
