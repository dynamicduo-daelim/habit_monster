import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/models.dart';

/// "가기 ▶"를 눌렀을 때 갈 곳 (기획 2026-12-03-퀘스트-화면 4장).
enum QuestGo { field, feed, partner, bagItems, bagMonsters, shop, explore, dex, habits }

/// 퀘스트 코드 → 목적지. 새 퀘스트가 생기면 여기 한 줄만 더한다.
/// 필드로 가는 퀘스트는 대상 몬스터가 있으면 그 교감 창까지 연다. 모르는 코드도 필드.
/// `feed`는 대상 몬스터의 간식 창, `partner`는 파트너가 아닌 몬스터의 교감 창(파트너 지정 버튼이 거기 있다).
QuestGo questGoOf(Quest q) => switch (q.code) {
      'SURPRISE_COOKIE' => QuestGo.bagItems,
      'SURPRISE_BUY_POTION' || 'COND_HEAVY_WALLET' => QuestGo.shop,
      'SURPRISE_MOVE' || 'COND_EMPTY_SPOT' => QuestGo.bagMonsters,
      'SURPRISE_PARTNER' || 'COND_PARTNER_TODAY' => QuestGo.partner,
      'COND_GLOOMY' || 'COND_ONE_STEP' => QuestGo.feed,
      'SURPRISE_EXPLORE' => QuestGo.explore,
      'SURPRISE_DEX_VIEW' || 'COND_UNKNOWN_SHADOW' || 'COND_UNLOCK' => QuestGo.dex,
      'DAILY_CHECKIN' || 'DAILY_TIMER' => QuestGo.habits,
      _ when q.weekly => QuestGo.habits,
      _ => QuestGo.field,
    };

/// 팝업의 큰 버튼 글자: 목적지에 맞춘 행동.
String questGoLabel(Quest q) {
  final name = q.targetMonsterName;
  return switch (questGoOf(q)) {
    QuestGo.field || QuestGo.feed => name != null ? '$name에게 가기 ▶' : '필드로 가기 ▶',
    QuestGo.partner => '파트너 정하러 가기 ▶',
    QuestGo.bagItems => '가방 열기 ▶',
    QuestGo.bagMonsters => '가방 열기 ▶',
    QuestGo.shop => '상점 가기 ▶',
    QuestGo.explore => '탐색하러 가기 ▶',
    QuestGo.dex => '도감 보러 가기 ▶',
    QuestGo.habits => '습관 보러 가기 ▶',
  };
}

String _lockText(String? reason) => switch (reason) {
      'NO_TIMER_HABIT' => '시간 습관이 있으면 열려요',
      'NOT_ENOUGH_CATEGORIES' => '카테고리가 3개 이상이면 열려요',
      _ => '아직 잠겨 있어요',
    };

/// 가방의 퀘스트 탭: 깜짝(있을 때만) → 일일 → 주간. 구역마다 머리띠 색으로 구분한다.
class QuestTab extends StatelessWidget {
  const QuestTab({super.key, required this.board, required this.loading, required this.onGo});
  final QuestBoard? board;
  final bool loading;
  final ValueChanged<Quest> onGo;

  @override
  Widget build(BuildContext context) {
    final b = board;
    if (b == null) {
      return _Note(loading ? '불러오는 중…' : '퀘스트를 불러오지 못했어요');
    }
    if (!b.enabled) return const _Note('지금은 퀘스트가 쉬는 중이에요');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (b.surprise != null) ...[
          _Section(
            title: '깜짝 퀘스트',
            hint: '오늘만',
            headColor: AppColors.yellowButton,
            bodyColor: AppColors.butter,
            shadowColor: AppColors.yellowShadow,
            textColor: AppColors.brownText,
            quests: [b.surprise!],
            onGo: onGo,
          ),
          const SizedBox(height: 14),
        ],
        _Section(
          title: '일일 퀘스트',
          hint: '${b.daily.where((q) => q.done).length}/${b.daily.length} · 매일 0시',
          headColor: AppColors.leather,
          bodyColor: AppColors.cream,
          shadowColor: AppColors.brownShadow,
          textColor: AppColors.paper,
          quests: b.daily,
          onGo: onGo,
        ),
        const SizedBox(height: 14),
        _Section(
          title: '주간 퀘스트',
          hint: '월요일에 새로',
          headColor: AppColors.woodDeep,
          bodyColor: AppColors.cream,
          shadowColor: AppColors.brownShadow,
          textColor: AppColors.paper,
          quests: b.weekly,
          onGo: onGo,
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text,
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.footnoteBrown)),
      );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.hint,
    required this.headColor,
    required this.bodyColor,
    required this.shadowColor,
    required this.textColor,
    required this.quests,
    required this.onGo,
  });
  final String title;
  final String hint;
  final Color headColor;
  final Color bodyColor;
  final Color shadowColor;
  final Color textColor;
  final List<Quest> quests;
  final ValueChanged<Quest> onGo;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bodyColor,
        border: Border.all(color: AppColors.inkBrown, width: 3),
        boxShadow: [BoxShadow(color: shadowColor, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: headColor,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontFamily: AppTheme.pixelFont, fontSize: 13, fontWeight: FontWeight.w700, color: textColor)),
                ),
                Text(hint, style: TextStyle(fontSize: 10, color: textColor)),
              ],
            ),
          ),
          for (var i = 0; i < quests.length; i++) ...[
            if (i > 0) Container(height: 2, color: AppColors.slotEmpty),
            _QuestRow(quest: quests[i], onGo: () => onGo(quests[i])),
          ],
        ],
      ),
    );
  }
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({required this.quest, required this.onGo});
  final Quest quest;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    final q = quest;
    final locked = q.locked;
    final frac = q.target <= 0 ? 0.0 : (q.progress / q.target).clamp(0.0, 1.0);
    return Opacity(
      opacity: locked ? 0.55 : 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q.title,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.brownText)),
                  const SizedBox(height: 5),
                  if (locked)
                    Text(_lockText(q.lockReason), style: const TextStyle(fontSize: 10, color: AppColors.brownMuted))
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 7,
                            color: AppColors.inkBrown,
                            padding: const EdgeInsets.all(1),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: frac,
                              heightFactor: 1,
                              child: const ColoredBox(color: AppColors.expBlue),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('${q.progress}/${q.target}',
                            style: const TextStyle(fontSize: 10, color: AppColors.brownMuted)),
                        const SizedBox(width: 8),
                        Text('${q.rewardGold}G',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.woodDeep)),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (q.done)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                color: AppColors.slotEmpty,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_rounded, size: 12, color: AppColors.brownMuted), // 체크 글자는 글꼴에 없어서 아이콘
                    SizedBox(width: 3),
                    Text('선물함으로',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.brownMuted)),
                  ],
                ),
              )
            else if (!locked)
              SizedBox(
                width: 72,
                child: PixelButton(
                  label: '가기 ▶',
                  onPressed: onGo,
                  height: 36,
                  depth: 3,
                  fontSize: 11,
                  color: AppColors.yellowButton,
                  shadowColor: AppColors.yellowShadow,
                  textColor: AppColors.brownText,
                  borderColor: AppColors.inkBrown,
                  padding: EdgeInsets.zero,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
