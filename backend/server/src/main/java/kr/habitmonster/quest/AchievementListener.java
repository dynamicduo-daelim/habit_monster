package kr.habitmonster.quest;

import kr.habitmonster.checkin.CheckinSubmitted;
import kr.habitmonster.dex.CategoryUnlocked;
import kr.habitmonster.explore.ExploreDone;
import kr.habitmonster.habit.Attended;
import kr.habitmonster.habit.HabitChanged;
import kr.habitmonster.monster.AffectionGiven;
import kr.habitmonster.monster.CaptureFailed;
import kr.habitmonster.monster.DexAdded;
import kr.habitmonster.monster.MonsterFed;
import kr.habitmonster.monster.MonsterMoved;
import kr.habitmonster.monster.MonsterTalked;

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
		// 체크인 뒤: 체크인 일수 · 기간을 채웠을 수 있음(D7 · D30 · D100) · 카테고리 경험치가 올랐을 수 있음 (D-108)
		achievements.judge(e.userId(), AchievementService.CHECKIN_DAYS, AchievementService.PERIOD_D7,
				AchievementService.PERIOD_D30, AchievementService.PERIOD_D100, AchievementService.CATEGORY_LEVEL);
	}

	@EventListener
	void on(Attended e) {
		achievements.judge(e.userId(), AchievementService.ATTEND_DAYS);
	}

	/** PET · PLAY · DRAG → {@code PET_COUNT} · {@code PLAY_COUNT} · {@code DRAG_COUNT}, 호감도가 올랐으니 절친, 쓰다듬기면 히든 장인. */
	@EventListener
	void on(AffectionGiven e) {
		if ("PET".equals(e.action())) {
			achievements.judge(e.userId(), e.action() + "_COUNT", AchievementService.BEST_FRIEND, AchievementService.HIDDEN_PET_MASTER);
		} else {
			achievements.judge(e.userId(), e.action() + "_COUNT", AchievementService.BEST_FRIEND);
		}
	}

	/** 쿠키(간식 누적 · 호감도 → 절친) · 물약(레벨 → 진화) — 어느 쪽이든 관련 업적만 본다 (D-108). */
	@EventListener
	void on(MonsterFed e) {
		achievements.judge(e.userId(), AchievementService.COOKIE_COUNT, AchievementService.BEST_FRIEND,
				AchievementService.EVOLVE_FIRST, AchievementService.EVOLVE_FINAL);
	}

	@EventListener
	void on(MonsterTalked e) {
		achievements.judge(e.userId(), AchievementService.TALK_COUNT);
	}

	@EventListener
	void on(MonsterMoved e) {
		achievements.judge(e.userId(), AchievementService.HIDDEN_FRIENDS);
	}

	/** 새 종 → 도감 수 · 카테고리 도감 완성. 새로 잡은 몬스터가 필드에 설 수도 있어 히든 "친구들"도 본다. */
	@EventListener
	void on(DexAdded e) {
		achievements.judge(e.userId(), AchievementService.DEX_COUNT, AchievementService.DEX_CATEGORY_DONE,
				AchievementService.HIDDEN_FRIENDS);
	}

	@EventListener
	void on(ExploreDone e) {
		achievements.judge(e.userId(), AchievementService.EXPLORE_COUNT, AchievementService.EXPLORE_MISS);
	}

	@EventListener
	void on(CaptureFailed e) {
		achievements.judge(e.userId(), AchievementService.CAPTURE_ESCAPED);
	}

	/** 습관을 만들거나 기간을 연장했다 → "습관 5개 동시" · "첫 연장". */
	@EventListener
	void on(HabitChanged e) {
		achievements.judge(e.userId(), AchievementService.HABITS_FIVE, AchievementService.FIRST_EXTEND);
	}

	/** 해금권으로 카테고리를 열었다 → "카테고리 전부 열기". */
	@EventListener
	void on(CategoryUnlocked e) {
		achievements.judge(e.userId(), AchievementService.CATEGORIES_OPEN);
	}
}
