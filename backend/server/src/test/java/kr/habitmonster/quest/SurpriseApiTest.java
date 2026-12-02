package kr.habitmonster.quest;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasKey;
import static org.hamcrest.Matchers.nullValue;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import com.jayway.jsonpath.JsonPath;

import kr.habitmonster.common.BusinessDates;
import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.idempotency.IdempotencyFilter;
import kr.habitmonster.monster.Dice;
import kr.habitmonster.support.PostgresTest;

import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * 퀘스트 6단계 — 깜짝 퀘스트 (API 명세 v13 10장, 결정 D-105 · D-84).
 * 테스트 DB는 등장 확률을 0으로 둔다({@code test-overrides.sql}) — 여기서는 {@code BalanceConfig}를 스파이로 0.5를 돌려주고
 * 주사위를 고정한다. 기본 온보딩이면 필드에 원숭이(1번) · 쥐(6번) 두 마리, 대화 상대는 한 마리.
 * 후보 순서는 시드의 {@code sort_order}: 둘이서 · 한 입만 · 풀숲 · 이사 · 새 단짝 · 장바구니 · 수다 · 놀이 · 번쩍 · 도감 산책.
 */
class SurpriseApiTest extends PostgresTest {

	static final String E = "s@habit.kr";

	/** 카테고리 하나 = 스타터 한 마리 — "둘이서" · "이사" · "새 단짝" · "번쩍"이 빠지는 사용자. */
	static final String ONE_MONSTER = """
		{"categories": ["ex"],
		 "habits": [{"categoryCode": "ex", "measureTypeId": 1, "name": "아침 러닝", "dailyTarget": 30, "periodCode": "D30"}],
		 "goals": [{"goalType": "WEEKLY", "title": "헬스장 3번 가기"}]}""";

	static final String PET_TWO = "SURPRISE_PET_TWO";
	static final String COOKIE = "SURPRISE_COOKIE";
	static final String EXPLORE = "SURPRISE_EXPLORE";
	static final String MOVE = "SURPRISE_MOVE";
	static final String PARTNER = "SURPRISE_PARTNER";
	static final String BUY_POTION = "SURPRISE_BUY_POTION";
	static final String TALK_THREE = "SURPRISE_TALK_THREE";
	static final String PLAY = "SURPRISE_PLAY";
	static final String DRAG_TWO = "SURPRISE_DRAG_TWO";
	static final String DEX_VIEW = "SURPRISE_DEX_VIEW";

	/** 10개 전부 (몬스터 3마리 이상, 필드 2마리 이상, 쿠키를 안 먹은 몬스터가 있을 때). */
	static final List<String> ALL = List.of(PET_TWO, COOKIE, EXPLORE, MOVE, PARTNER, BUY_POTION, TALK_THREE, PLAY, DRAG_TWO,
			DEX_VIEW);

	/** 기본 사용자(몬스터 2마리)의 후보 — 수다 떨기(3마리)만 빠진다. */
	static final List<String> TWO = without(TALK_THREE);

	@MockitoBean
	Dice dice;

	@MockitoSpyBean
	BusinessDates dates;

	@MockitoSpyBean
	BalanceConfig config;

	@MockitoSpyBean
	QuestRepository questRepo;

	static List<String> without(String... codes) {
		List<String> list = new ArrayList<>(ALL);
		list.removeAll(List.of(codes));
		return list;
	}

	/** 후보 목록에서 {@code code}가 뽑히는 주사위 값 (확률 0.5 — 후보 칸의 가운데). */
	static double rollFor(List<String> candidates, String code) {
		return 0.5 * (candidates.indexOf(code) + 0.5) / candidates.size();
	}

	void chance() {
		doReturn(0.5).when(config).questSurpriseChance();
	}

	ResultActions as(String access, MockHttpServletRequestBuilder req) throws Exception {
		return mvc.perform(req.header("Authorization", "Bearer " + access));
	}

	ResultActions send(String access, MockHttpServletRequestBuilder req, String body) throws Exception {
		return as(access, req.header(IdempotencyFilter.HEADER, UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	ResultActions quests(String access) throws Exception {
		return as(access, get("/quests"));
	}

	/** 오늘의 깜짝 코드 (없으면 null). */
	String surprise(String access) throws Exception {
		String body = quests(access).andExpect(status().isOk()).andExpect(jsonPath("$", hasKey("surprise")))
			.andReturn().getResponse().getContentAsString();
		Object s = JsonPath.read(body, "$.surprise");
		return s == null ? null : JsonPath.read(body, "$.surprise.code");
	}

	/** 후보 목록에서 {@code code}가 뽑히게 굴려서 첫 조회로 깜짝을 만든다. */
	void appear(String access, List<String> candidates, String code) throws Exception {
		when(dice.roll()).thenReturn(rollFor(candidates, code));
		assertThat(surprise(access)).isEqualTo(code);
	}

	ResultActions action(String access, long monster, String action) throws Exception {
		return as(access, post("/monsters/" + monster + "/affection").contentType(MediaType.APPLICATION_JSON)
			.content("{\"action\": \"" + action + "\"}"));
	}

	long monster(int speciesId) {
		return jdbc.queryForObject("select id from monster.user_monster where user_id = ? and species_id = ?", Long.class,
				userIdOf(E), speciesId);
	}

	long habit(String name) {
		return jdbc.queryForObject("select id from habit.habit where user_id = ? and name = ?", Long.class, userIdOf(E),
				name);
	}

	/** 탐색 없이 종을 가진 것으로. */
	void own(int speciesId, String location) {
		jdbc.update("""
			insert into monster.user_monster (user_id, species_id, affection, location, acquired_via)
			values (?, ?, 0, ?, 'EXPLORE')""", userIdOf(E), speciesId, location);
	}

	void items(String item, int n) {
		jdbc.update("insert into shop.inventory (user_id, item_code, quantity) values (?, ?, ?)", userIdOf(E), item, n);
	}

	List<Integer> surpriseGold() {
		return jdbc.queryForList("select gold from gift.gift where user_id = ? and source_code = 'QUEST_SURPRISE'",
				Integer.class, userIdOf(E));
	}

	int surpriseRows() {
		return jdbc.queryForObject("select count(*) from quest.user_quest where user_id = ? and quest_code like 'SURPRISE%'",
				Integer.class, userIdOf(E));
	}

	/** 오늘의 깜짝 한 칸 (JSON). */
	ResultActions todaySurprise(String access) throws Exception {
		return quests(access).andExpect(status().isOk());
	}

	// ---------- 등장 ----------
	@Test
	void 주사위가_확률_이상이면_깜짝이_없고_칸은_null로_온다() throws Exception {
		String access = onboardedUser(E);
		chance();
		when(dice.roll()).thenReturn(0.5); // 0.5 < 0.5 가 아니다
		assertThat(surprise(access)).isNull();
		assertThat(surpriseRows()).isZero();
	}

	@Test
	void 확률_미만이면_등장하고_한_번_정해지면_다시_굴리지_않는다() throws Exception {
		String access = onboardedUser(E);
		chance();
		when(dice.roll()).thenReturn(rollFor(TWO, PET_TWO));
		todaySurprise(access).andExpect(jsonPath("$.surprise.code").value(PET_TWO))
			.andExpect(jsonPath("$.surprise.title").value("오늘은 둘이서"))
			.andExpect(jsonPath("$.surprise.progress").value(0))
			.andExpect(jsonPath("$.surprise.target").value(2))
			.andExpect(jsonPath("$.surprise.rewardGold").value(3))
			.andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));

		when(dice.roll()).thenReturn(0.99); // 다시 굴렸다면 사라졌을 값
		todaySurprise(access).andExpect(jsonPath("$.surprise.code").value(PET_TWO));
		assertThat(surpriseRows()).isEqualTo(1);
		verify(dice, times(1)).roll(); // 그날 줄을 처음 만든 트랜잭션에서 한 번 (D-84)
	}

	@Test
	void 하루_최대_1개이고_주_상한은_없다() throws Exception {
		String access = onboardedUser(E);
		chance();
		when(dice.roll()).thenReturn(0.0); // 매일 등장
		LocalDate base = dates.today();
		for (int i = 0; i < 7; i++) {
			doReturn(base.plusDays(i)).when(dates).today();
			assertThat(surprise(access)).as("%d일째", i + 1).isNotNull();
		}
		assertThat(surpriseRows()).isEqualTo(7); // 한 주(월~일)에 3개를 넘어도 계속 나온다
		assertThat(jdbc.queryForObject("""
			select max(c) from (select count(*) c from quest.user_quest where user_id = ? and quest_code like 'SURPRISE%'
			 group by period_start) t""", Integer.class, userIdOf(E))).isEqualTo(1);
	}

	@Test
	void 날짜가_바뀌면_깜짝이_사라지고_지난_줄은_남는다() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PLAY);
		doReturn(dates.today().plusDays(1)).when(dates).today();
		when(dice.roll()).thenReturn(0.9);
		assertThat(surprise(access)).isNull();
		assertThat(surpriseRows()).isEqualTo(1);
	}

	// ---------- 후보 고르기 (지금 할 수 있는 것만) ----------
	@Test
	void 몬스터_2마리면_수다_떨기를_빼고_3마리면_넣는다() throws Exception {
		String access = onboardedUser(E);
		chance();
		own(7, "BAG"); // 3마리
		appear(access, ALL, TALK_THREE);
	}

	@Test
	void 몬스터가_1마리면_둘이서_이사_새_단짝_번쩍_수다가_빠진다() throws Exception {
		String access = signUp(E);
		onboard(access, ONE_MONSTER).andExpect(status().isCreated());
		chance();
		List<String> expected = List.of(COOKIE, EXPLORE, BUY_POTION, PLAY, DEX_VIEW);
		List<String> seen = new ArrayList<>();
		LocalDate base = dates.today();
		for (int i = 0; i < expected.size(); i++) {
			doReturn(base.plusDays(i)).when(dates).today();
			when(dice.roll()).thenReturn(rollFor(expected, expected.get(i)));
			seen.add(surprise(access));
		}
		assertThat(seen).containsExactlyElementsOf(expected);
	}

	@Test
	void 필드에_1마리뿐이면_번쩍_들어올리기가_빠진다() throws Exception {
		String access = onboardedUser(E);
		action(access, monster(1), "PLAY").andExpect(status().isOk()); // 오늘 줄을 만든다 (확률 0 — 깜짝 없음)
		as(access, patch("/monsters/" + monster(6) + "/location")
			.contentType(MediaType.APPLICATION_JSON).content("{\"location\": \"BAG\"}")).andExpect(status().isOk());
		chance();
		doReturn(dates.today().plusDays(1)).when(dates).today(); // 새 날 — 필드 1마리 · 가방 1마리
		List<String> candidates = without(TALK_THREE, DRAG_TWO);
		appear(access, candidates, DEX_VIEW); // 마지막 칸 — DRAG_TWO가 끼어 있으면 한 칸 앞이 된다
	}

	@Test
	void 첫_행동이_쿠키면_먹은_몬스터를_센_채로_고른다() throws Exception {
		String access = signUp(E);
		onboard(access, ONE_MONSTER).andExpect(status().isCreated());
		items("COOKIE", 1);
		chance();
		when(dice.roll()).thenReturn(0.0); // 첫 칸을 뽑는다 — 쿠키를 먹기 전이면 "한 입만", 먹은 뒤라면 그다음 후보
		send(access, post("/monsters/" + monster(1) + "/feed"), "{\"itemCode\": \"COOKIE\"}").andExpect(status().isOk());
		// 몬스터가 한 마리뿐이고 방금 먹었으니 "한 입만"은 깰 수 없다 → 빠지고 풀숲의 부름
		assertThat(surprise(access)).isEqualTo(EXPLORE);
		verify(dice, times(1)).roll();
	}

	@Test
	void 첫_행동_자체가_깜짝이면_바로_완료된다() throws Exception {
		String access = onboardedUser(E);
		chance();
		when(dice.roll()).thenReturn(rollFor(TWO, PLAY));
		action(access, monster(1), "PLAY").andExpect(status().isOk()); // 이 행동이 그날 첫 행동 — 줄을 만들고 바로 +1
		todaySurprise(access).andExpect(jsonPath("$.surprise.code").value(PLAY))
			.andExpect(jsonPath("$.surprise.status").value("DONE"))
			.andExpect(jsonPath("$.surprise.progress").value(1));
		assertThat(surpriseGold()).containsExactly(3);
	}

	// ---------- 후보 10개 완료 ----------
	@Test
	void 오늘은_둘이서_서로_다른_몬스터_2마리_쓰다듬기() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PET_TWO);
		action(access, monster(1), "PET").andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(1))
			.andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		action(access, monster(1), "PET").andExpect(status().isConflict()); // 같은 몬스터 · 거절된 쓰다듬기는 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(1));
		assertThat(surpriseGold()).isEmpty();

		action(access, monster(6), "PET").andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(2))
			.andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 한_입만_쿠키_주기() throws Exception {
		String access = onboardedUser(E);
		items("COOKIE", 2);
		chance();
		appear(access, TWO, COOKIE);
		send(access, post("/monsters/" + monster(1) + "/feed"), "{\"itemCode\": \"POTION_S\"}"); // 물약(없음 422)은 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/monsters/" + monster(1) + "/feed"), "{\"itemCode\": \"COOKIE\"}").andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 풀숲의_부름_탐색_한_번_결과와_무관() throws Exception {
		String access = onboardedUser(E);
		chance();
		when(dice.roll()).thenReturn(rollFor(TWO, EXPLORE), 0.9); // 깜짝 판정 한 번, 그다음은 탐색
		assertThat(surprise(access)).isEqualTo(EXPLORE);
		send(access, post("/checkins/today"), "{\"businessDate\": \"" + dates.today() + "\", \"answers\": [{\"habitId\": "
				+ habit("아침 러닝") + ", \"done\": true, \"value\": 30}]}").andExpect(status().isCreated());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/explores"), "{\"businessDate\": \"" + dates.today() + "\"}")
			.andExpect(status().is2xxSuccessful());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 이사_가는_날_가방_필드_이동() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, MOVE);
		as(access, patch("/monsters/" + monster(6) + "/location")
			.contentType(MediaType.APPLICATION_JSON).content("{\"location\": \"FIELD\"}")).andExpect(status().isOk()); // 이미 필드 — 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, patch("/monsters/" + monster(6) + "/location")
			.contentType(MediaType.APPLICATION_JSON).content("{\"location\": \"BAG\"}")).andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 새_단짝_대화_상대_바꾸기() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PARTNER);
		long current = jdbc.queryForObject("select id from monster.user_monster where user_id = ? and is_partner", Long.class,
				userIdOf(E));
		long other = jdbc.queryForObject("select id from monster.user_monster where user_id = ? and not is_partner",
				Long.class, userIdOf(E));
		as(access, put("/me/partner").contentType(MediaType.APPLICATION_JSON).content("{\"userMonsterId\": " + current + "}"))
			.andExpect(status().isOk()); // 이미 그 몬스터 — 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, put("/me/partner").contentType(MediaType.APPLICATION_JSON).content("{\"userMonsterId\": " + other + "}"))
			.andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 장바구니_구경_하급_물약_구매만_센다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update wallet.wallet set balance = 1000 where user_id = ?", userIdOf(E));
		chance();
		appear(access, TWO, BUY_POTION);
		send(access, post("/shop/purchases"), "{\"itemCode\": \"BALL\", \"quantity\": 1}").andExpect(status().isCreated());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/shop/purchases"), "{\"itemCode\": \"POTION_S\", \"quantity\": 1}").andExpect(status().isCreated());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 수다_떨기_서로_다른_몬스터_3마리에게_말_걸기() throws Exception {
		String access = onboardedUser(E);
		own(7, "BAG"); // 3마리
		chance();
		appear(access, ALL, TALK_THREE);
		long third = monster(7);
		as(access, get("/monsters/" + monster(1) + "/line")).andExpect(status().isOk());
		as(access, get("/monsters/" + monster(1) + "/line")).andExpect(status().isOk()); // 같은 몬스터는 한 번만
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(1));
		as(access, get("/monsters/" + monster(6) + "/line")).andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(2))
			.andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		assertThat(surpriseGold()).isEmpty();
		as(access, get("/monsters/" + third + "/line")).andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(3))
			.andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
		assertThat(jdbc.queryForObject("select count(*) from quest.user_quest_target", Integer.class)).isEqualTo(3);
	}

	@Test
	void 놀이_시간_놀아주기() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PLAY);
		action(access, monster(1), "PET").andExpect(status().isOk()); // 쓰다듬기는 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		action(access, monster(1), "PLAY").andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 번쩍_들어올리기_서로_다른_필드_몬스터_2마리_끌기() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, DRAG_TWO);
		action(access, monster(1), "DRAG").andExpect(status().isOk());
		action(access, monster(1), "DRAG").andExpect(status().isOk()); // 이미 끌었음 — 200 gain 0, 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.progress").value(1));
		action(access, monster(6), "DRAG").andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 도감_산책_카테고리_상세_열기() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, DEX_VIEW);
		as(access, get("/dex")).andExpect(status().isOk()); // 요약은 안 센다
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, get("/dex/categories/ex")).andExpect(status().isOk());
		todaySurprise(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	// ---------- 보상 · 세는 곳 ----------
	@Test
	void 완료하면_선물함에_3G_받으면_원장_QUEST_SURPRISE() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PLAY);
		action(access, monster(1), "PLAY").andExpect(status().isOk());

		as(access, get("/gifts")).andExpect(status().isOk())
			.andExpect(jsonPath("$.gifts[0].source").value("QUEST_SURPRISE"))
			.andExpect(jsonPath("$.gifts[0].title").value("놀이 시간"))
			.andExpect(jsonPath("$.gifts[0].gold").value(3));
		long gift = jdbc.queryForObject("select id from gift.gift where user_id = ? and source_code = 'QUEST_SURPRISE'",
				Long.class, userIdOf(E));
		long before = jdbc.queryForObject("select balance from wallet.wallet where user_id = ?", Long.class, userIdOf(E));
		as(access, post("/gifts/" + gift + "/claim").header(IdempotencyFilter.HEADER, UUID.randomUUID().toString()))
			.andExpect(status().isOk());
		assertThat(jdbc.queryForObject("select balance from wallet.wallet where user_id = ?", Long.class, userIdOf(E)))
			.isEqualTo(before + 3);
		assertThat(jdbc.queryForObject(
				"select count(*) from wallet.wallet_ledger where user_id = ? and reason_code = 'QUEST_SURPRISE' and ref_id = ?",
				Integer.class, userIdOf(E), String.valueOf(gift))).isEqualTo(1);
	}

	@Test
	void 깜짝_완료는_월간_배지와_업적_퀘스트_누적에_세지_않는다() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PLAY);
		action(access, monster(1), "PLAY").andExpect(status().isOk());
		assertThat(surpriseGold()).containsExactly(3);

		// 월간: 줄이 없거나 0 (깜짝은 시작값에도 안 센다)
		quests(access).andExpect(jsonPath("$.monthly.completed").value(0));
		assertThat(jdbc.queryForObject("select coalesce(sum(completed_count), 0) from quest.user_month where user_id = ?",
				Integer.class, userIdOf(E))).isZero();
		// 업적 QUEST_DONE
		String body = as(access, get("/achievements")).andExpect(status().isOk()).andReturn().getResponse()
			.getContentAsString();
		List<Integer> current = JsonPath.read(body, "$.achievements[?(@.code=='QUEST_DONE')].current");
		assertThat(current).containsExactly(0);

		// 일일 퀘스트를 완료하면 그것만 센다
		action(access, monster(1), "PET").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.monthly.completed").value(1));
		body = as(access, get("/achievements")).andReturn().getResponse().getContentAsString();
		current = JsonPath.read(body, "$.achievements[?(@.code=='QUEST_DONE')].current");
		assertThat(current).containsExactly(1);
	}

	@Test
	void 완벽한_하루는_일일_퀘스트만_본다() throws Exception {
		String access = onboardedUser(E);
		chance();
		appear(access, TWO, PLAY);
		action(access, monster(1), "PLAY").andExpect(status().isOk());
		// 깜짝만 끝냈다고 일일이 "모두 완료"가 되지 않는다 — 완벽한 하루 업적이 열리지 않는다
		String body = as(access, get("/achievements")).andReturn().getResponse().getContentAsString();
		List<Integer> perfect = JsonPath.read(body, "$.achievements[?(@.code=='PERFECT_DAY')].current");
		assertThat(perfect).containsExactly(0);
	}

	@Test
	void 퀘스트를_끄면_깜짝도_없고_줄도_안_만든다() throws Exception {
		String access = onboardedUser(E);
		chance();
		doReturn(false).when(config).questEnabled();
		when(dice.roll()).thenReturn(0.0);
		quests(access).andExpect(status().isOk()).andExpect(jsonPath("$.enabled").value(false))
			.andExpect(jsonPath("$", hasKey("surprise"))).andExpect(jsonPath("$.surprise").value(nullValue()));
		action(access, monster(1), "PLAY").andExpect(status().isOk()); // 원래 행동은 그대로
		assertThat(surpriseRows()).isZero();
		assertThat(surpriseGold()).isEmpty();
	}
}
