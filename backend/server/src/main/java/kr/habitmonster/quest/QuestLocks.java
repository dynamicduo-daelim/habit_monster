package kr.habitmonster.quest;

import kr.habitmonster.habit.HabitService;
import kr.habitmonster.habit.TimerService;

import org.springframework.stereotype.Component;

/**
 * 퀘스트 잠금 이유 — 저장하지 않고 그때그때 계산한다. 퀘스트 목록({@link QuestService})과
 * 업적의 완벽한 하루 · 한 주({@link AchievementService}, D-102)가 같은 규칙을 쓰도록 따로 뺐다.
 */
@Component
class QuestLocks {

	static final String NO_TIMER_HABIT = "NO_TIMER_HABIT";
	static final String NOT_ENOUGH_CATEGORIES = "NOT_ENOUGH_CATEGORIES";

	private final TimerService timers;
	private final HabitService habits;

	QuestLocks(TimerService timers, HabitService habits) {
		this.timers = timers;
		this.habits = habits;
	}

	/**
	 * 잠금 이유 — 이미 끝난 퀘스트는 잠그지 않는다 (완료한 뒤 조건이 바뀌어도 "완료"로 보인다).
	 * 타이머: 시간 습관이 없음. 카테고리: 연 카테고리가 목표 수보다 적음 (자동으로 목표를 낮추지 않음 — 기획 4-2).
	 */
	String reason(long userId, String questCode, String status, int target) {
		if ("DONE".equals(status)) {
			return null;
		}
		if (QuestService.DAILY_TIMER.equals(questCode) && !timers.hasTimerHabit(userId)) {
			return NO_TIMER_HABIT;
		}
		if (QuestService.WEEKLY_CATEGORIES.equals(questCode) && habits.openedCategories(userId).size() < target) {
			return NOT_ENOUGH_CATEGORIES;
		}
		return null;
	}
}
