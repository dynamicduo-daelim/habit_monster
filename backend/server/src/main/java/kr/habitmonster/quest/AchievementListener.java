package kr.habitmonster.quest;

import kr.habitmonster.checkin.CheckinSubmitted;
import kr.habitmonster.habit.Attended;
import kr.habitmonster.monster.AffectionGiven;
import kr.habitmonster.monster.DexAdded;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

/**
 * 다른 모듈의 이벤트 → 관련 업적 판정 (D-102). {@link QuestListener}처럼 보낸 쪽과 같은 트랜잭션에서 바로 돈다 (D-85).
 * 퀘스트 완료 · 월간 배지 뒤 판정은 {@link QuestService} 안에서 한다.
 */
@Component
class AchievementListener {

	private final AchievementService achievements;

	AchievementListener(AchievementService achievements) {
		this.achievements = achievements;
	}

	@EventListener
	void on(CheckinSubmitted e) {
		achievements.judge(e.userId(), AchievementService.CHECKIN_DAYS);
	}

	@EventListener
	void on(Attended e) {
		achievements.judge(e.userId(), AchievementService.ATTEND_DAYS);
	}

	/** PET · PLAY · DRAG → {@code PET_COUNT} · {@code PLAY_COUNT} · {@code DRAG_COUNT}. */
	@EventListener
	void on(AffectionGiven e) {
		achievements.judge(e.userId(), e.action() + "_COUNT");
	}

	@EventListener
	void on(DexAdded e) {
		achievements.judge(e.userId(), AchievementService.DEX_COUNT);
	}
}
