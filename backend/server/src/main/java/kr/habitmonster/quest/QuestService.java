package kr.habitmonster.quest;

import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.IntSupplier;

import com.fasterxml.jackson.annotation.JsonInclude;

import kr.habitmonster.common.BusinessDates;
import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.gift.GiftService;
import kr.habitmonster.gift.GiftSource;
import kr.habitmonster.habit.HabitService;
import kr.habitmonster.habit.HabitService.PeriodRecord;
import kr.habitmonster.monster.Dice;
import kr.habitmonster.quest.ConditionalQuests.Candidate;
import kr.habitmonster.monster.MonsterService;
import kr.habitmonster.quest.QuestRepository.Advanced;
import kr.habitmonster.quest.QuestRepository.MonthRow;
import kr.habitmonster.quest.QuestRepository.QuestRow;
import kr.habitmonster.shop.ShopService;
import kr.habitmonster.wallet.WalletService;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 퀘스트 (API 명세 v8 · v9 10장, 기획 {@code docs/기획/2026-11-12-퀘스트-시스템.md}, 단계 {@code docs/quest/}).
 *
 * <ul>
 * <li>진행은 다른 모듈의 이벤트로 오른다 ({@link QuestListener}, 같은 트랜잭션 — 결정 D-85).
 * 일일은 이벤트마다 +1, 주간은 이번 주 기록에서 다시 계산한다 (D-88 — "서로 다른 카테고리 수"처럼 +1로 셀 수 없는 것이 있고,
 * 퀘스트를 중간에 켜도 그 주 앞부분이 반영되게)</li>
 * <li>기간마다 첫 조회 또는 첫 이벤트 때 행을 만든다 — 스케줄러 없음 (D-64)</li>
 * <li>잠금은 저장하지 않고 그때그때 계산한다 — 하루 중간에 조건을 갖추면 바로 풀린다</li>
 * <li>목표에 닿는 순간 <b>선물함에 선물 한 줄</b> (명세 v10, D-89 — 출처 {@code QUEST_DAILY} · {@code QUEST_WEEKLY}, 출처 번호 =
 * {@code user_quest.id}). 골드는 사용자가 받을 때 지갑에 들어간다 (v8 ~ v9: 완료 즉시 지갑)</li>
 * <li><b>항상 지갑을 먼저 잠근다</b> — 사용자 잠금 순서 {@code … → wallet → quest} (D-87). 선물은 그 뒤 새 행만 넣는다</li>
 * <li>업적 (v12, D-102): 완료 · 배지 뒤 {@link AchievementService#judge}로 퀘스트 누적 · 완벽한 하루/한 주 · 배지 수집을 판정</li>
 * <li>월간 배지 (v11, D-96): 완료할 때마다 그달 수 +1 ({@code quest.user_month}, 처음엔 그달 기존 완료 수로 시작) →
 * 목표에 닿으면 배지 한 번 + 성실볼 선물 ({@code QUEST_MONTHLY})</li>
 * <li>깜짝 퀘스트 (v13, D-105 · D-84): 그날 일일 줄을 <b>처음 만든 트랜잭션에서 주사위를 한 번</b> 굴려
 * (확률 {@code quest_surprise_chance}, 하루 최대 1개, 주 상한 없음) 등장과 후보를 같이 정하고 {@code user_quest}에 한 줄로 저장한다 —
 * 그 뒤엔 다시 굴리지 않는다. 지금 할 수 없는 후보(몬스터 수 등)는 빼고 고른다. 완료 3G는 선물함({@code QUEST_SURPRISE}),
 * <b>월간 배지 · 업적에는 세지 않는다</b></li>
 * </ul>
 */
@Service
public class QuestService {

	static final String DAILY = "DAILY";
	static final String WEEKLY = "WEEKLY";
	static final String DAILY_CHECKIN = "DAILY_CHECKIN";
	static final String DAILY_PET = "DAILY_PET";
	static final String DAILY_TIMER = "DAILY_TIMER";
	static final String DAILY_TALK = "DAILY_TALK";
	static final String WEEKLY_ATTEND = "WEEKLY_ATTEND";
	static final String WEEKLY_GOOD_DAYS = "WEEKLY_GOOD_DAYS";
	static final String WEEKLY_CATEGORIES = "WEEKLY_CATEGORIES";

	static final String SURPRISE = "SURPRISE";
	static final String SURPRISE_PET_TWO = "SURPRISE_PET_TWO";
	static final String SURPRISE_COOKIE = "SURPRISE_COOKIE";
	static final String SURPRISE_EXPLORE = "SURPRISE_EXPLORE";
	static final String SURPRISE_MOVE = "SURPRISE_MOVE";
	static final String SURPRISE_PARTNER = "SURPRISE_PARTNER";
	static final String SURPRISE_BUY_POTION = "SURPRISE_BUY_POTION";
	static final String SURPRISE_TALK_THREE = "SURPRISE_TALK_THREE";
	static final String SURPRISE_PLAY = "SURPRISE_PLAY";
	static final String SURPRISE_DRAG_TWO = "SURPRISE_DRAG_TWO";
	static final String SURPRISE_DEX_VIEW = "SURPRISE_DEX_VIEW";

	private static final Map<String, GiftSource> SOURCE = Map.of(DAILY, GiftSource.QUEST_DAILY, WEEKLY,
			GiftSource.QUEST_WEEKLY, SURPRISE, GiftSource.QUEST_SURPRISE);

	/** 퀘스트 한 칸. {@code lockReason}은 {@code LOCKED}일 때만 내보낸다. */
	public record QuestView(String code, String title, int progress, int target, int rewardGold, String status,
			@JsonInclude(JsonInclude.Include.NON_NULL) String lockReason) {
	}

	/** 오늘의 깜짝 퀘스트에 붙은 대상 몬스터 (조건 깜짝, v14 — 제목의 이름과 같은 몬스터). */
	public record TargetMonster(long monsterId, String name) {
	}

	/**
	 * 오늘의 깜짝 · 조건 깜짝 한 칸 (v13 · v14). {@code QuestView}와 같은 칸에 대상 몬스터({@code targetMonster})가 더해진다 —
	 * 대상이 없는 퀘스트는 null (JSON에도 {@code null}로 나간다). {@code target}은 목표 횟수라 이름이 겹치지 않게 {@code targetMonster}.
	 */
	public record SurpriseView(String code, String title, int progress, int target, int rewardGold, String status,
			TargetMonster targetMonster) {
	}

	/** 이번 달 진행 (v11). {@code completed}는 목표를 넘어도 계속 센다. */
	public record Monthly(LocalDate monthStart, int completed, int target, boolean badgeEarned) {
	}

	/** {@code GET /quests}. 꺼져 있으면 {@code monthly} · {@code surprise}는 null. 오늘 깜짝이 없어도 {@code surprise}는 null (v13). */
	public record Quests(LocalDate businessDate, boolean enabled, List<QuestView> daily, LocalDate weekStart,
			List<QuestView> weekly, Monthly monthly, SurpriseView surprise) {
	}

	/** 배지 보관함의 한 칸 — {@code month}는 "2026-11". */
	public record Badge(String month, OffsetDateTime earnedAt) {
	}

	/** {@code GET /quests/badges} — 받은 달만, 최신순. */
	public record Badges(List<Badge> badges) {
	}

	private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

	private final QuestRepository quests;
	private final WalletService wallet;
	private final GiftService gifts;
	private final QuestLocks locks;
	private final AchievementService achievements;
	private final HabitService habits;
	private final MonsterService monsters;
	private final ConditionalQuests conditions;
	private final Dice dice;
	private final BalanceConfig config;
	private final BusinessDates dates;

	QuestService(QuestRepository quests, WalletService wallet, GiftService gifts, QuestLocks locks,
			AchievementService achievements, HabitService habits, MonsterService monsters, ConditionalQuests conditions,
			Dice dice, BalanceConfig config, BusinessDates dates) {
		this.quests = quests;
		this.wallet = wallet;
		this.gifts = gifts;
		this.locks = locks;
		this.achievements = achievements;
		this.habits = habits;
		this.monsters = monsters;
		this.conditions = conditions;
		this.dice = dice;
		this.config = config;
		this.dates = dates;
	}

	/** 오늘 · 이번 주 퀘스트. 주간은 조회 때도 기록에서 다시 계산하므로, 조회하다 완료 · 지급될 수 있다. */
	@Transactional
	public Quests today(long userId) {
		LocalDate today = dates.today();
		LocalDate week = dates.weekStart();
		if (!config.questEnabled()) {
			return new Quests(today, false, List.of(), week, List.of(), null, null);
		}
		wallet.lock(userId); // D-87: 지갑 → 퀘스트
		ensureDaily(userId, today);
		syncWeekly(userId, today, week);
		return new Quests(today, true, views(userId, today, DAILY), week, views(userId, week, WEEKLY),
				monthly(userId), surpriseView(userId, today));
	}

	/**
	 * 오늘의 일일 줄을 만든다. <b>이번에 새로 만들었을 때만</b> 깜짝 퀘스트 주사위를 한 번 굴린다 (D-84) — 그날 줄이 이미 있으면
	 * "오늘 판정 끝"이라 다시 굴리지 않고, 동시에 두 요청이 와도 지갑 잠금 + 유니크 키라 한 번만 만든다. 지갑을 잠근 뒤 부른다.
	 */
	private void ensureDaily(long userId, LocalDate today) {
		if (quests.createMissing(userId, today, DAILY) > 0) {
			rollSurprise(userId, today);
		}
	}

	/**
	 * 깜짝 퀘스트: {@code r < quest_surprise_chance}면 등장, 후보는 {@code floor(r / 확률 × 후보 수)} — 한 번 굴린 값 하나로 등장과 후보를
	 * 같이 정한다. 후보는 <b>지금 할 수 있는 것</b>만 (몬스터 1마리면 "둘이서" 불가 등). 확률이 0이면 굴리지 않는다.
	 */
	private void rollSurprise(long userId, LocalDate today) {
		double chance = config.questSurpriseChance();
		if (chance <= 0) {
			return;
		}
		double r = dice.roll();
		if (r >= chance) {
			return;
		}
		// 한 풀 (D-107): 지금 할 수 있는 일반 깜짝 + 지금 조건이 맞는 조건 깜짝 — 일반 먼저, 조건은 sort_order 순
		List<Candidate> pool = new ArrayList<>();
		quests.surpriseCodes().stream().filter(code -> possible(userId, today, code)).forEach(c -> pool.add(Candidate.plain(c)));
		pool.addAll(conditions.eligible(userId, today));
		if (pool.isEmpty()) {
			return;
		}
		Candidate pick = pool.get(Math.min(pool.size() - 1, (int) (r / chance * pool.size())));
		quests.createOne(userId, today, pick.code(), pick.monsterId(), pick.category());
	}

	/** 지금 이 깜짝 퀘스트를 할 수 있나 (등장 조건, 명세 v13 10장 표). */
	private boolean possible(long userId, LocalDate today, String code) {
		return switch (code) {
			case SURPRISE_PET_TWO, SURPRISE_MOVE, SURPRISE_PARTNER -> monsters.monsterCount(userId) >= 2;
			case SURPRISE_TALK_THREE -> monsters.monsterCount(userId) >= 3;
			case SURPRISE_DRAG_TWO -> monsters.fieldCount(userId) >= 2;
			case SURPRISE_COOKIE -> monsters.unfedCount(userId, today) > 0; // 모두 먹었으면 못 깨니 뺀다
			default -> true;
		};
	}

	/** 배지 보관함 — 받은 달만, 최신순 (퀘스트를 꺼도 지난 배지는 보인다). */
	@Transactional(readOnly = true)
	public Badges badges(long userId) {
		return new Badges(quests.badges(userId).stream()
			.map(b -> new Badge(YearMonth.from(b.monthStart()).toString(),
					OffsetDateTime.ofInstant(Instant.ofEpochMilli(b.earnedMs()), SEOUL)))
			.toList());
	}

	/**
	 * 조회 때 이번 달 진행. 그달 줄이 없으면 그달 기존 완료 수로 만들고, 이미 목표를 넘었으면 배지도 여기서 준다
	 * (이 기능 배포 전에 20개를 채운 경우). 지갑을 잠근 뒤 부른다.
	 */
	private Monthly monthly(long userId) {
		LocalDate month = dates.monthStart();
		MonthRow m = quests.ensureMonth(userId, month, dates.startOf(month), dates.startOf(month.plusMonths(1)));
		boolean earned = m.badgeEarned() || badgeIfReached(userId, m);
		return new Monthly(month, m.completedCount(), config.questMonthlyTarget(), earned);
	}

	/** 퀘스트 하나를 완료했을 때: 그달 수 +1 → 목표에 닿으면 배지 (D-96). 지갑을 잠근 뒤 부른다. */
	private void countMonthly(long userId, long completedQuestId) {
		LocalDate month = dates.monthStart();
		MonthRow m = quests.countCompletion(userId, month, dates.startOf(month), dates.startOf(month.plusMonths(1)),
				completedQuestId);
		badgeIfReached(userId, m);
	}

	/** 목표에 닿았으면 배지 시각을 조건부로 채우고(한 번만) 성실볼을 선물함으로 보낸다. 이번에 받았으면 true. */
	private boolean badgeIfReached(long userId, MonthRow m) {
		int target = config.questMonthlyTarget();
		if (m.badgeEarned() || m.completedCount() < target) {
			return false;
		}
		return quests.earnBadge(m.id(), target).map(id -> {
			int balls = config.questMonthlyBallReward();
			gifts.send(userId, GiftSource.QUEST_MONTHLY, String.valueOf(id), badgeTitle(m.monthStart()), 0,
					balls > 0 ? ShopService.BALL : null, balls);
			achievements.judge(userId, AchievementService.MONTHLY_BADGES); // D-102
			return true;
		}).orElse(false);
	}

	/** 선물 제목 — "2026년 11월 배지". */
	static String badgeTitle(LocalDate month) {
		return month.getYear() + "년 " + month.getMonthValue() + "월 배지";
	}

	/**
	 * 오늘의 일일 퀘스트 하나를 +1 한다 ({@link QuestListener}가 부른다 — 부른 쪽 트랜잭션 안).
	 * 꺼져 있거나 · 오늘이 아닌 날의 일이거나(늦게 정리된 타이머 자동 종료) · 잠겨 있거나 · 이미 끝났으면 아무것도 안 한다.
	 */
	void progressDaily(long userId, LocalDate day, String questCode) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		if (lockReason(userId, questCode, "IN_PROGRESS", 0) != null) {
			return;
		}
		quests.advance(userId, today, questCode).ifPresent(a -> completeIfReached(userId, a, DAILY));
	}

	/**
	 * 오늘의 깜짝 퀘스트를 +1 한다 ({@link QuestListener}). 오늘 그 퀘스트가 안 나왔거나 · 이미 끝났거나 · 오늘이 아닌 날의 일이면
	 * 아무것도 안 한다. 그날 첫 행동이면 여기서 일일 줄을 만들며 주사위를 굴린다 (그 행동 자체로 깜짝이 시작될 수도 있다).
	 */
	void progressSurprise(long userId, LocalDate day, String questCode) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		quests.advance(userId, today, questCode).ifPresent(a -> completeIfReached(userId, a, SURPRISE));
	}

	/**
	 * 대상 지정 조건 깜짝 진행 +1 — 그 몬스터({@code monsterId}) · 그 카테고리({@code category})에 한 것만 센다 (D-107).
	 * 둘 중 안 쓰는 쪽은 null. 오늘 그 퀘스트가 안 나왔거나 대상이 다르면 아무것도 안 한다.
	 */
	void progressTargeted(long userId, LocalDate day, String questCode, Long monsterId, String category) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		quests.advanceOn(userId, today, questCode, monsterId, category).ifPresent(a -> completeIfReached(userId, a, SURPRISE));
	}

	/** "한 가족 사진": 대상 카테고리 몬스터 중 오늘 쓰다듬기를 받은 서로 다른 몬스터 수로 진행을 맞춘다 (기록에서 다시 셈). */
	void raiseFamily(long userId, LocalDate day) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		quests.openCategory(userId, today, ConditionalQuests.FAMILY).ifPresent(cat ->
			quests.raise(userId, today, ConditionalQuests.FAMILY, monsters.petCountInCategory(userId, today, cat))
				.ifPresent(a -> completeIfReached(userId, a, SURPRISE)));
	}

	/**
	 * "서로 다른 몬스터 N마리" 깜짝 퀘스트 — 진행을 +1이 아니라 {@code value}(그날 기록에서 센 몬스터 수)로 맞춘다.
	 * 오늘 그 퀘스트가 안 나왔으면 값을 세지도 않는다 ({@code value}는 그때만 계산).
	 */
	void raiseSurprise(long userId, LocalDate day, String questCode, IntSupplier value) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		quests.openId(userId, today, questCode).ifPresent(id -> quests.raise(userId, today, questCode, value.getAsInt())
			.ifPresent(a -> completeIfReached(userId, a, SURPRISE)));
	}

	/**
	 * 말 걸기 3마리: 기록이 없어 센 몬스터를 {@code quest.user_quest_target}에 적고 그 수로 진행을 맞춘다 (같은 몬스터는 한 번만).
	 * 오늘 "수다 떨기"가 안 나왔으면 아무것도 안 한다.
	 */
	void talkedTo(long userId, long userMonsterId, LocalDate day) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		ensureDaily(userId, today);
		quests.openId(userId, today, SURPRISE_TALK_THREE).ifPresent(id -> {
			quests.addTarget(id, userMonsterId);
			quests.raise(userId, today, SURPRISE_TALK_THREE, quests.targetCount(id))
				.ifPresent(a -> completeIfReached(userId, a, SURPRISE));
		});
	}

	/** 이번 주 기록이 바뀌었을 때(출석 · 체크인 첫 제출) 주간 퀘스트를 다시 계산한다 ({@link QuestListener}). */
	void refreshWeekly(long userId, LocalDate day) {
		LocalDate today = dates.today();
		if (!config.questEnabled() || !today.equals(day)) {
			return;
		}
		wallet.lock(userId); // D-87
		syncWeekly(userId, today, dates.weekStart());
	}

	/**
	 * 이번 주(월요일 ~ 오늘) 기록에서 진행도를 계산해 맞춘다 — 내려가지 않고, 목표에 닿으면 완료 · 지급.
	 * 잠긴 퀘스트는 계산하지 않는다. 지갑을 잠근 뒤 부른다.
	 */
	private void syncWeekly(long userId, LocalDate today, LocalDate week) {
		quests.createMissing(userId, week, WEEKLY);
		PeriodRecord rec = habits.periodRecord(userId, week, today, config.questWeeklyRateThreshold());
		for (QuestRow q : quests.quests(userId, week, WEEKLY)) {
			if (!"IN_PROGRESS".equals(q.status()) || lockReason(userId, q.questCode(), q.status(), q.target()) != null) {
				continue;
			}
			int value = switch (q.questCode()) {
				case WEEKLY_ATTEND -> rec.attendedDays();
				case WEEKLY_GOOD_DAYS -> rec.goodDays();
				case WEEKLY_CATEGORIES -> rec.filledCategories();
				default -> 0;
			};
			quests.raise(userId, week, q.questCode(), value).ifPresent(a -> completeIfReached(userId, a, WEEKLY));
		}
	}

	/**
	 * 목표에 닿았으면 조건부로 완료하고(한 번만 성공) 그 행의 보상을 선물함으로 보낸다 (D-89).
	 * 완료했으면 그달 완료 수도 센다 (월간 배지, D-96).
	 */
	private void completeIfReached(long userId, Advanced a, String kind) {
		if (a.progress() < a.target()) {
			return;
		}
		quests.complete(a.id()).ifPresent(c -> {
			gifts.send(userId, SOURCE.get(kind), String.valueOf(a.id()), nameIn(userId, c.title(), c.targetUserMonsterId()),
					c.rewardGold(), null, 0);
			if (SURPRISE.equals(kind)) {
				return; // 월간 배지 · 업적(퀘스트 누적)에는 깜짝을 세지 않는다 (D-105)
			}
			countMonthly(userId, a.id());
			achievements.judge(userId, AchievementService.QUEST_DONE,
					DAILY.equals(kind) ? AchievementService.PERFECT_DAY : AchievementService.PERFECT_WEEK); // D-102
		});
	}

	/** 오늘의 깜짝 · 조건 깜짝 한 칸 (없으면 null). 제목의 {@code {name}}은 대상 몬스터 이름으로 채운다. */
	private SurpriseView surpriseView(long userId, LocalDate today) {
		return quests.surpriseRows(userId, today).stream().findFirst().map(q -> {
			TargetMonster target = q.targetUserMonsterId() == null ? null
					: monsters.speciesName(userId, q.targetUserMonsterId())
						.map(n -> new TargetMonster(q.targetUserMonsterId(), n)).orElse(null);
			return new SurpriseView(q.questCode(), nameIn(userId, q.title(), q.targetUserMonsterId()), q.progress(), q.target(),
					q.rewardGold(), q.status(), target);
		}).orElse(null);
	}

	/** 제목의 {@code {name}}을 대상 몬스터 이름으로 (대상이 없으면 그 자리를 비운다). */
	private String nameIn(long userId, String title, Long monsterId) {
		if (!title.contains("{name}")) {
			return title;
		}
		String name = monsterId == null ? "" : monsters.speciesName(userId, monsterId).orElse("");
		return title.replace("{name}", name);
	}

	private List<QuestView> views(long userId, LocalDate period, String kind) {
		return quests.quests(userId, period, kind).stream().map(q -> {
			String lock = lockReason(userId, q.questCode(), q.status(), q.target());
			return new QuestView(q.questCode(), q.title(), q.progress(), q.target(), q.rewardGold(),
					lock != null ? "LOCKED" : q.status(), lock);
		}).toList();
	}

	private String lockReason(long userId, String questCode, String status, int target) {
		return locks.reason(userId, questCode, status, target);
	}
}
