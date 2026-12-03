package kr.habitmonster.quest;

import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import kr.habitmonster.common.BusinessDates;
import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.gift.GiftService;
import kr.habitmonster.gift.GiftSource;
import kr.habitmonster.habit.HabitService;
import kr.habitmonster.monster.MonsterService;
import kr.habitmonster.quest.AchievementRepository.AchievedRow;
import kr.habitmonster.quest.AchievementRepository.StageRow;
import kr.habitmonster.wallet.WalletService;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 업적 · 칭호 (API 명세 v12 12장, 결정 D-102, 제안서 {@code docs/제안/2026-11-29-업적-칭호-1차.md}).
 *
 * <ul>
 * <li><b>값은 기록에서 다시 센다</b> — 카운터가 없어서 이 기능 전 기록도 처음 판정 때 한꺼번에 들어간다</li>
 * <li>기준을 넘은 단계는 낮은 것부터 모두 받는다 (유니크 키라 한 번만). 칭호는 바로, 골드는 선물함 (출처 {@code QUEST_ACHIEVEMENT},
 * 출처 번호 = {@code user_achievement.id}, D-89)</li>
 * <li><b>받을 단계가 있을 때만 지갑을 잠근다</b> (잠금 순서 {@code … → wallet → quest}, D-87) — 온보딩 중 스타터 도감 등록 때는
 * 아직 지갑이 없지만, 그때 도감 수는 첫 기준(5)보다 작아서(카테고리 최대 3개) 잠글 일이 없다</li>
 * <li>언제: 이벤트 뒤 관련 업적({@link AchievementListener}) · 퀘스트 완료 · 배지 뒤({@link QuestService}) ·
 * {@code GET /achievements} 때 전부. {@code GET /me/status}는 판정하지 않고 표시 칭호만 읽는다</li>
 * <li>{@code quest_enabled} false면 판정하지 않고, 조회는 빈 목록</li>
 * </ul>
 */
@Service
public class AchievementService {

	static final String CHECKIN_DAYS = "CHECKIN_DAYS";
	static final String ATTEND_DAYS = "ATTEND_DAYS";
	static final String PET_COUNT = "PET_COUNT";
	static final String PLAY_COUNT = "PLAY_COUNT";
	static final String DRAG_COUNT = "DRAG_COUNT";
	static final String DEX_COUNT = "DEX_COUNT";
	static final String QUEST_DONE = "QUEST_DONE";
	static final String MONTHLY_BADGES = "MONTHLY_BADGES";
	static final String PERFECT_DAY = "PERFECT_DAY";
	static final String PERFECT_WEEK = "PERFECT_WEEK";
	// 업적 나머지 (v15, D-108)
	static final String PERIOD_D7 = "PERIOD_D7";
	static final String PERIOD_D30 = "PERIOD_D30";
	static final String PERIOD_D100 = "PERIOD_D100";
	static final String FIRST_EXTEND = "FIRST_EXTEND";
	static final String HABITS_FIVE = "HABITS_FIVE";
	static final String CATEGORY_LEVEL = "CATEGORY_LEVEL";
	static final String CATEGORIES_OPEN = "CATEGORIES_OPEN";
	static final String BEST_FRIEND = "BEST_FRIEND";
	static final String COOKIE_COUNT = "COOKIE_COUNT";
	static final String EVOLVE_FIRST = "EVOLVE_FIRST";
	static final String EVOLVE_FINAL = "EVOLVE_FINAL";
	static final String TALK_COUNT = "TALK_COUNT";
	static final String DEX_CATEGORY_DONE = "DEX_CATEGORY_DONE";
	static final String EXPLORE_COUNT = "EXPLORE_COUNT";
	static final String EXPLORE_MISS = "EXPLORE_MISS";
	static final String CAPTURE_ESCAPED = "CAPTURE_ESCAPED";
	static final String COMEBACK = "COMEBACK";
	static final String HIDDEN_FRIENDS = "HIDDEN_FRIENDS";
	static final String HIDDEN_PET_MASTER = "HIDDEN_PET_MASTER";

	private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

	/** 단계 한 칸. 아직이면 {@code achievedAt}이 null. */
	public record StageView(int stage, int threshold, String title, int gold, OffsetDateTime achievedAt) {
	}

	/** 업적 한 줄. {@code current} = 지금 값 (완벽한 하루 · 한 주는 0 또는 1). {@code hidden} = 히든 (받은 뒤에만 목록에 나온다, v15). */
	public record AchievementView(String code, String name, boolean hidden, int current, List<StageView> stages) {
	}

	/** {@code GET /achievements}. */
	public record Achievements(boolean enabled, String displayTitle, List<AchievementView> achievements) {
	}

	private final AchievementRepository repo;
	private final QuestRepository quests;
	private final QuestLocks locks;
	private final WalletService wallet;
	private final GiftService gifts;
	private final HabitService habits;
	private final MonsterService monsters;
	private final BalanceConfig config;
	private final BusinessDates dates;

	AchievementService(AchievementRepository repo, QuestRepository quests, QuestLocks locks, WalletService wallet,
			GiftService gifts, HabitService habits, MonsterService monsters, BalanceConfig config, BusinessDates dates) {
		this.repo = repo;
		this.quests = quests;
		this.locks = locks;
		this.wallet = wallet;
		this.gifts = gifts;
		this.habits = habits;
		this.monsters = monsters;
		this.config = config;
		this.dates = dates;
	}

	/** 업적 화면 — 29종을 모두 판정한 뒤 보여 준다 (그래서 쓰기 트랜잭션). 못 받은 히든은 뺀다. */
	@Transactional
	public Achievements list(long userId) {
		if (!config.questEnabled()) {
			return new Achievements(false, null, List.of());
		}
		Map<String, List<StageRow>> byCode = group(repo.stages());
		Map<String, Integer> values = new HashMap<>();
		byCode.keySet().forEach(code -> values.put(code, value(userId, code)));
		award(userId, byCode, values);

		Map<String, Long> got = new HashMap<>();
		repo.achieved(userId).forEach(a -> got.put(key(a.code(), a.stage()), a.achievedMs()));
		List<AchievementView> views = new ArrayList<>();
		byCode.forEach((code, rows) -> {
			boolean hidden = rows.get(0).hidden();
			if (hidden && rows.stream().noneMatch(s -> got.containsKey(key(code, s.stage())))) {
				return; // 히든: 하나도 못 받았으면 목록에서 뺀다 (이름 · 기준값도 안 보임)
			}
			views.add(new AchievementView(code, rows.get(0).name(), hidden, values.get(code),
				rows.stream().map(s -> {
					Long ms = got.get(key(code, s.stage()));
					return new StageView(s.stage(), s.threshold(), s.title(), s.rewardGold(),
							ms == null ? null : OffsetDateTime.ofInstant(Instant.ofEpochMilli(ms), SEOUL));
				}).toList()));
		});
		return new Achievements(true, repo.displayTitle(userId).orElse(null), views);
	}

	/** 표시 칭호 ({@code GET /me/status}) — 판정하지 않는다. 꺼져 있거나 받은 게 없으면 null. */
	@Transactional(readOnly = true)
	public String displayTitle(long userId) {
		return config.questEnabled() ? repo.displayTitle(userId).orElse(null) : null;
	}

	/** 몇 개 업적만 판정한다 (부른 쪽 트랜잭션 안 — 리스너 · 퀘스트 서비스). 아직 받지 않은 단계가 남은 업적만 값을 센다. */
	void judge(long userId, String... codes) {
		if (!config.questEnabled()) {
			return;
		}
		Set<String> wanted = Set.of(codes);
		Set<String> got = achievedKeys(userId);
		Map<String, List<StageRow>> byCode = new LinkedHashMap<>();
		Map<String, Integer> values = new HashMap<>();
		group(repo.stages()).forEach((code, rows) -> {
			if (wanted.contains(code) && rows.stream().anyMatch(s -> !got.contains(key(code, s.stage())))) {
				byCode.put(code, rows);
				values.put(code, value(userId, code));
			}
		});
		award(userId, byCode, values);
	}

	/**
	 * 값이 기준 이상인데 아직 받지 않은 단계를 낮은 것부터 받는다. 처음 받을 단계를 만나면 그때 지갑을 잠근다 (D-87).
	 * 넣기는 {@code ON CONFLICT DO NOTHING}이라, 동시에 같은 단계를 판정해도 한 번만 들어가고 선물도 한 번만 간다.
	 */
	private void award(long userId, Map<String, List<StageRow>> byCode, Map<String, Integer> values) {
		Set<String> got = achievedKeys(userId);
		boolean locked = false;
		for (List<StageRow> rows : byCode.values()) {
			for (StageRow s : rows) {
				if (values.get(s.code()) < s.threshold() || got.contains(key(s.code(), s.stage()))) {
					continue;
				}
				if (!locked) {
					wallet.lock(userId);
					locked = true;
				}
				repo.achieve(userId, s.code(), s.stage()).ifPresent(id -> gifts.send(userId,
						GiftSource.QUEST_ACHIEVEMENT, String.valueOf(id), "업적: " + s.title(), s.rewardGold(), null, 0));
			}
		}
	}

	/** 지금 값 — 모두 이미 있는 기록에서 센다. */
	private int value(long userId, String code) {
		return switch (code) {
			case CHECKIN_DAYS -> habits.checkinDayCount(userId);
			case ATTEND_DAYS -> habits.attendanceCount(userId);
			case PET_COUNT -> monsters.affectionCount(userId, "PET");
			case PLAY_COUNT -> monsters.affectionCount(userId, "PLAY");
			case DRAG_COUNT -> monsters.affectionCount(userId, "DRAG");
			case DEX_COUNT -> monsters.dexCount(userId);
			case QUEST_DONE -> repo.doneQuestCount(userId);
			case MONTHLY_BADGES -> repo.badgeCount(userId);
			case PERFECT_DAY -> perfect(userId, QuestService.DAILY, dates.today()) ? 1 : 0;
			case PERFECT_WEEK -> perfect(userId, QuestService.WEEKLY, dates.weekStart()) ? 1 : 0;
			case PERIOD_D7 -> habits.endedPeriodCount(userId, "D7");
			case PERIOD_D30 -> habits.endedPeriodCount(userId, "D30");
			case PERIOD_D100 -> habits.endedPeriodCount(userId, "D100");
			case FIRST_EXTEND -> habits.extendedPeriodCount(userId);
			case HABITS_FIVE -> habits.openHabitCount(userId);
			case CATEGORY_LEVEL -> habits.maxCategoryLevel(userId);
			case CATEGORIES_OPEN -> habits.openedCategories(userId).size();
			case BEST_FRIEND -> monsters.bestFriendCount(userId);
			case COOKIE_COUNT -> monsters.affectionCount(userId, "FEED");
			case EVOLVE_FIRST -> monsters.evolvedCount(userId, 1);
			case EVOLVE_FINAL -> monsters.evolvedCount(userId, 2);
			case TALK_COUNT -> monsters.talkDayCount(userId);
			case DEX_CATEGORY_DONE -> monsters.completedCategoryCount(userId);
			case EXPLORE_COUNT -> monsters.exploreCount(userId);
			case EXPLORE_MISS -> monsters.missCount(userId);
			case CAPTURE_ESCAPED -> monsters.escapedCount(userId);
			case COMEBACK -> repo.comebackCount(userId);
			case HIDDEN_FRIENDS -> monsters.fieldCount(userId);
			case HIDDEN_PET_MASTER -> monsters.maxPetMonstersInDay(userId);
			default -> 0; // 시드에 새 업적을 더했는데 서버가 아직 모르면 받지 않는다
		};
	}

	/**
	 * 완벽한 하루 · 한 주 (D-102 (a)): 이번 기간은 <b>지금 잠긴 퀘스트를 빼고</b> 나머지가 모두 완료(하나 이상).
	 * 지난 기간은 잠금이 남아 있지 않아, 모두 완료한 기간이 있을 때만.
	 */
	private boolean perfect(long userId, String kind, LocalDate current) {
		List<QuestRepository.QuestRow> open = quests.quests(userId, current, kind).stream()
			.filter(q -> locks.reason(userId, q.questCode(), q.status(), q.target()) == null)
			.toList();
		if (!open.isEmpty() && open.stream().allMatch(q -> "DONE".equals(q.status()))) {
			return true;
		}
		return repo.anyFullyDoneBefore(userId, kind, current);
	}

	private Set<String> achievedKeys(long userId) {
		Set<String> keys = new HashSet<>();
		repo.achieved(userId).forEach(a -> keys.add(key(a.code(), a.stage())));
		return keys;
	}

	private static String key(String code, int stage) {
		return code + ":" + stage;
	}

	/** 업적 코드 → 단계들 (업적 순서 유지). */
	private static Map<String, List<StageRow>> group(List<StageRow> stages) {
		Map<String, List<StageRow>> byCode = new LinkedHashMap<>();
		stages.forEach(s -> byCode.computeIfAbsent(s.code(), k -> new ArrayList<>()).add(s));
		return byCode;
	}
}
