import 'package:flutter/material.dart';

import '../../core/state/game_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../shell/game_action.dart';
import 'quest_tab.dart';

/// 필드 아래 퀘스트 바텀시트 (12-07, 사용자 "퀘스트는 가방 말고 예전 필드 바텀시트처럼").
/// 접힌 채로 필드 아래에 손잡이 · "퀘스트" 한 줄이 보이고, 누르거나 위로 밀면 펼쳐져 [QuestTab]이 나온다.
/// 펼칠 때마다 다시 조회한다 (완료 알림이 서버 응답에 없어서). 안 본 깜짝 퀘스트가 있으면 빨간 점.
class QuestSheet extends StatefulWidget {
  const QuestSheet({super.key, required this.openHeight, required this.onGo, this.onOpenChanged});

  /// 펼쳤을 때 높이.
  final double openHeight;

  /// 퀘스트 "가기 ▶" (시트는 스스로 접힌다).
  final ValueChanged<Quest> onGo;

  /// 펼치거나 접혔다 (홈이 뒤로가기로 접을 수 있게, #47).
  final VoidCallback? onOpenChanged;

  /// 접혔을 때 높이 (필드 몬스터가 이 위에서만 돌아다니게 홈이 쓴다).
  static const double closedHeight = 26;

  /// 펼쳤을 때 머리 (손잡이 + 제목 줄) 높이.
  static const double _headOpen = 58;

  @override
  State<QuestSheet> createState() => QuestSheetState();
}

class QuestSheetState extends State<QuestSheet> {
  bool _open = false;
  QuestBoard? _board;
  bool _loading = false;
  double _drag = 0;

  bool get isOpen => _open;

  void close() {
    if (!_open || !mounted) return;
    setState(() => _open = false);
    widget.onOpenChanged?.call();
  }

  void open() {
    if (_open) return;
    setState(() => _open = true);
    widget.onOpenChanged?.call();
    _load();
  }

  Future<void> _load() async {
    if (_loading || !mounted) return;
    setState(() => _loading = true);
    final b = await runGameAction(context, (r) => r.loadQuests(), onError: (_) {});
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (b != null) _board = b;
    });
    if (b != null) GameScope.read(context).markSurpriseSeen(); // 펼쳐서 봤으면 본 것 (못 불러왔으면 아직)
  }

  @override
  Widget build(BuildContext context) {
    final s = GameScope.of(context);
    final dot = s.surprise != null && !s.surpriseSeen;
    final b = _board;
    final summary = b == null
        ? null
        : '일일 ${b.daily.where((q) => q.done).length}/${b.daily.length} · 주간 ${b.weekly.where((q) => q.done).length}/${b.weekly.length}';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      height: _open ? widget.openHeight : QuestSheet.closedHeight,
      decoration: const BoxDecoration(
        // 가방과 같은 종이색 · 갈색 테두리 (12-07 — 흰색으로 바꿨다가 사용자가 원래 노란 테마로 되돌림)
        color: AppColors.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(top: BorderSide(color: AppColors.inkBrown, width: 3)),
        boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, -2))],
      ),
      clipBehavior: Clip.antiAlias,
      // 높이가 움직이는 동안 안쪽은 다 펼친 크기로 그리고 잘라 보인다 (넘침 경고 없이)
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: widget.openHeight,
        child: SizedBox(
        height: _open ? widget.openHeight : QuestSheet.closedHeight,
        child: Column(
        children: [
          // 머리: 손잡이 · 제목 · 요약. 누르면 펼치기/접기, 위아래로 밀어도 된다.
          Semantics(
            button: true,
            expanded: _open,
            label: dot ? '퀘스트, 새 깜짝 퀘스트 있음' : '퀘스트',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open ? close() : open(),
              onVerticalDragStart: (_) => _drag = 0,
              onVerticalDragUpdate: (d) => _drag += d.delta.dy,
              onVerticalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (_drag < -16 || v < -300) open();
                if (_drag > 16 || v > 300) close();
              },
              // 접혔을 땐 손잡이만 (12-07 사용자 "접혀 있을 때 퀘스트라고 안 보여도 됨"), 안 본 깜짝이면 옆에 빨간 점
              child: SizedBox(
                height: _open ? QuestSheet._headOpen : QuestSheet.closedHeight,
                child: Column(
                  children: [
                    const SizedBox(height: 9),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(color: AppColors.brownShadow, borderRadius: BorderRadius.circular(3)),
                        ),
                        if (dot && !_open) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
                          ),
                        ],
                      ],
                    ),
                    if (_open) const SizedBox(height: 8),
                    if (_open)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          const Text('퀘스트',
                              style: TextStyle(
                                  fontFamily: AppTheme.pixelFont,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brownText)),
                          if (dot) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
                            ),
                          ],
                          const Spacer(),
                          if (summary != null)
                            Text(summary, style: const TextStyle(fontSize: 12, color: AppColors.brownText)),
                          const SizedBox(width: 8),
                          Text(_open ? '▼' : '▲', style: const TextStyle(fontSize: 11, color: AppColors.brownText)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                children: [
                  QuestTab(
                    board: _board,
                    loading: _loading,
                    onGo: (q) {
                      close();
                      widget.onGo(q);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
        ),
      ),
    );
  }
}
