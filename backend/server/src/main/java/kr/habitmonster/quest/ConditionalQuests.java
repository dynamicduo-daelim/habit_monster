package kr.habitmonster.quest;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.habit.HabitService;
import kr.habitmonster.monster.MonsterService;
import kr.habitmonster.wallet.WalletService;

import org.springframework.stereotype.Component;

/**
 * 조건 깜짝 퀘스트 10종의 "지금 이 사용자에게 맞는가" 판정 (v1.17, D-107, 명세 v14 10장). 판정만 하고 쓰지 않는다 —
 * 하루 줄을 처음 만드는 순간 {@link QuestService}가 이 후보를 일반 깜짝 후보와 한 풀에 넣어 주사위로 고른다.
 * 켜 둔 퀘스트만 본다 ({@code quest_def.is_active}).
 * 못 한 것을 벌하는 조건은 없고, 모두 "소원해진 몬스터를 챙기는" 방향이다 (기획서 4-5).
 */
@Component
class ConditionalQuests {

	static final String LONELY = "COND_LONELY";
	static final String GLOOMY = "COND_GLOOMY";
	static final String ONE_STEP = "COND_ONE_STEP";
	static final String HEAVY_WALLET = "COND_HEAVY_WALLET";
	static final String EMPTY_SPOT = "COND_EMPTY_SPOT";
	static final String PARTNER_TODAY = "COND_PARTNER_TODAY";
	static final String UNKNOWN_SHADOW = "COND_UNKNOWN_SHADOW";
	static final String PARTNER_WORD = "COND_PARTNER_WORD";
	static final String FAMILY = "COND_FAMILY";
	static final String UNLOCK = "COND_UNLOCK";

	/** 후보 하나: 퀘스트 코드 + 대상(없으면 null). 일반 깜짝도 같은 모양으로 풀에 들어간다. */
	record Candidate(String code, Long monsterId, String category) {
		static Candidate plain(String code) {
			return new Candidate(code, null, null);
		}
	}

	private final QuestRepository quests;
	private final MonsterService monsters;
	private final HabitService habits;
	private final WalletService wallet;
	private final BalanceConfig config;

	ConditionalQuests(QuestRepository quests, MonsterService monsters, HabitService habits, WalletService wallet,
			BalanceConfig config) {
		this.quests = quests;
		this.monsters = monsters;
		this.habits = habits;
		this.wallet = wallet;
		this.config = config;
	}

	/** 지금 조건이 맞는 조건 깜짝 후보 — 시드 순서(sort_order). */
	List<Candidate> eligible(long userId, LocalDate today) {
		List<Candidate> list = new ArrayList<>();
		for (String code : quests.conditionalCodes()) {
			eval(userId, today, code).ifPresent(list::add);
		}
		return list;
	}

	private Optional<Candidate> eval(long userId, LocalDate today, String code) {
		return switch (code) {
			case LONELY -> monsters.lonelyMonster(userId, today, config.questCondLonelyDays()).map(m -> forMonster(code, m));
			case GLOOMY -> monsters.gloomyMonster(userId).map(m -> forMonster(code, m));
			case ONE_STEP -> monsters.oneStepMonster(userId).map(m -> forMonster(code, m));
			case PARTNER_WORD -> monsters.quietPartner(userId, today, config.questCondPartnerQuietDays())
				.map(m -> forMonster(code, m));
			case HEAVY_WALLET -> when(wallet.balance(userId) >= config.questCondGold(), code);
			case EMPTY_SPOT -> when(monsters.fieldCount(userId) < config.questCondFieldBelow() && monsters.hasBagMonster(userId),
					code);
			case PARTNER_TODAY -> when(monsters.monsterCount(userId) >= 3 && monsters.neverPartnerCount(userId) > 0, code);
			case UNKNOWN_SHADOW -> monsters.mostUnknownCategory(userId, habits.openedCategories(userId))
				.map(c -> new Candidate(code, null, c));
			case FAMILY -> monsters.familyCategory(userId, config.questCondFamilySize()).map(c -> new Candidate(code, null, c));
			case UNLOCK -> when(habits.availableTickets(userId) > 0, code);
			default -> Optional.empty(); // 코드는 있는데 판정이 없는 줄은 후보로 안 낸다
		};
	}

	private static Candidate forMonster(String code, MonsterService.MonsterRef m) {
		return new Candidate(code, m.userMonsterId(), null);
	}

	private static Optional<Candidate> when(boolean ok, String code) {
		return ok ? Optional.of(Candidate.plain(code)) : Optional.empty();
	}
}
