package kr.habitmonster.quest;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.Optional;

import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.gift.GiftService;
import kr.habitmonster.gift.GiftSource;
import kr.habitmonster.habit.Attended;
import kr.habitmonster.habit.HabitService;
import kr.habitmonster.shop.ShopService;
import kr.habitmonster.wallet.WalletService;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

/**
 * 「돌아온 모험가」 (API 명세 v15 12장, 결정 D-108) — 오래 쉬었다 돌아온 사용자에게 반복 보상.
 *
 * <ul>
 * <li>언제: 그날 <b>첫 출석</b>({@link Attended}, 앱을 열 때) — 같은 트랜잭션에서 바로 돈다 (D-85). 처음엔 첫 체크인으로 판정했지만
 * 돌아온 날 체크인하지 않고 다음 날 하면 보상이 사라져서 12-03에 출석으로 옮겼다 (D-108)</li>
 * <li>조건: 오늘 앞의 마지막 출석일과 오늘 사이에 접속하지 않은 날이 {@code quest_comeback_absent_days}(7)일 이상,
 * 지난 복귀로부터 {@code quest_comeback_cooldown_days}(30)일 이상. 출석 기록이 없던 사용자는 해당 없음</li>
 * <li>보상: 복귀 기록 한 줄({@code quest.comeback_log}) + 하급 물약 1개 선물(출처 {@code QUEST_ACHIEVEMENT}, 출처 번호
 * {@code COMEBACK-<기록 id>}) + 업적 {@code COMEBACK} 판정 (칭호는 처음 한 번만 — 단계가 1개라)</li>
 * <li>지난 기록으로 소급하지 않는다. 지갑을 먼저 잠근다 (D-87)</li>
 * </ul>
 */
@Component
class ComebackService {

	private final AchievementRepository repo;
	private final AchievementService achievements;
	private final HabitService habits;
	private final WalletService wallet;
	private final GiftService gifts;
	private final BalanceConfig config;

	ComebackService(AchievementRepository repo, AchievementService achievements, HabitService habits, WalletService wallet,
			GiftService gifts, BalanceConfig config) {
		this.repo = repo;
		this.achievements = achievements;
		this.habits = habits;
		this.wallet = wallet;
		this.gifts = gifts;
		this.config = config;
	}

	@EventListener
	void on(Attended e) {
		if (!config.questEnabled()) {
			return;
		}
		long userId = e.userId();
		LocalDate today = e.businessDate();
		Optional<LocalDate> last = habits.lastAttendanceBefore(userId, today);
		if (last.isEmpty()) {
			return;
		}
		int away = (int) ChronoUnit.DAYS.between(last.get(), today) - 1;
		if (away < Math.max(1, config.questComebackAbsentDays())) {
			return;
		}
		wallet.lock(userId); // D-87: 퀘스트 쓰기는 지갑을 먼저 잠근다 — 두 요청이 겹쳐도 쿨다운을 한 줄로 센다
		Optional<LocalDate> previous = repo.lastComebackDay(userId);
		if (previous.isPresent() && ChronoUnit.DAYS.between(previous.get(), today) < config.questComebackCooldownDays()) {
			return;
		}
		repo.insertComeback(userId, today, away).ifPresent(id -> {
			gifts.send(userId, GiftSource.QUEST_ACHIEVEMENT, "COMEBACK-" + id, "돌아온 모험가: 하급 물약", 0, ShopService.POTION_S, 1);
			achievements.judge(userId, AchievementService.COMEBACK);
		});
	}
}
