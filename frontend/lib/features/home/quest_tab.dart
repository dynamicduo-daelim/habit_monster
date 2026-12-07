import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_widgets.dart';
import '../../data/models.dart';

/// "가기 ▶"를 눌렀을 때 갈 곳 (기획 2026-12-03-퀘스트-화면 4장).
enum QuestGo { field, feed, partner, bagItems, bagMonsters, shop, explore, dex, habits, timer }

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
      'DAILY_CHECKIN' => QuestGo.habits,
      'DAILY_TIMER' => QuestGo.timer,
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
    QuestGo.timer => '타이머 켜러 가기 ▶',
  };
}

/// 깜짝 · 조건 깜짝에서 "무엇을 하면 되는지" 한 줄. 서버는 제목만 보내서 앱이 갖는다 (명세 v14 퀘스트 표와 같아야 한다).
/// 일일 · 주간은 제목에 행동이 드러나서 null (타이머만 완료 기준이 안 보여 적는다).
String? questHint(Quest q) {
  final name = q.targetMonsterName ?? '그 몬스터';
  return switch (q.code) {
    'DAILY_TIMER' => '공부 타이머를 켰다가 끝내기 (몇 분이든 돼요)',
    'SURPRISE_PET_TWO' => '서로 다른 몬스터 2마리 쓰다듬기',
    'SURPRISE_COOKIE' => '몬스터에게 쿠키 주기',
    'SURPRISE_EXPLORE' => '탐색 1번 하기',
    'SURPRISE_MOVE' => '몬스터를 가방과 필드 사이에서 옮기기',
    'SURPRISE_PARTNER' => '대화 상대(파트너)를 다른 몬스터로 바꾸기',
    'SURPRISE_BUY_POTION' => '상점에서 하급 물약 사기',
    'SURPRISE_TALK_THREE' => '서로 다른 몬스터 3마리에게 말 걸기',
    'SURPRISE_PLAY' => '몬스터와 놀아주기',
    'SURPRISE_DRAG_TWO' => '서로 다른 몬스터 2마리 들어올려 옮기기',
    'SURPRISE_DEX_VIEW' => '도감에서 카테고리 하나 열어 보기',
    'COND_LONELY' => '$name 쓰다듬기',
    'COND_GLOOMY' => '$name에게 쿠키 주기',
    'COND_ONE_STEP' => '$name에게 물약 먹이기',
    'COND_HEAVY_WALLET' => '상점에서 물약 1개 사기',
    'COND_EMPTY_SPOT' => '가방의 몬스터를 필드로 꺼내기',
    'COND_PARTNER_TODAY' => '파트너였던 적 없는 몬스터를 파트너로 정하기',
    'COND_UNKNOWN_SHADOW' => '못 만난 종이 있는 도감 카테고리 열어 보기',
    'COND_PARTNER_WORD' => '파트너 $name에게 말 걸기',
    'COND_FAMILY' => '같은 카테고리 몬스터 3마리 쓰다듬기',
    'COND_UNLOCK' => '해금권으로 새 카테고리 열기',
    _ => null,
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
    final hint = questHint(q);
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
                  if (hint != null) ...[
                    const SizedBox(height: 3),
                    Text(hint, style: const TextStyle(fontSize: 10.5, height: 1.35, color: AppColors.brownMuted)),
                  ],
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
