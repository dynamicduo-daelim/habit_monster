package kr.habitmonster.quest;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.UUID;

import com.jayway.jsonpath.JsonPath;

import kr.habitmonster.common.BusinessDates;
import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.idempotency.IdempotencyFilter;
import kr.habitmonster.monster.Dice;
import kr.habitmonster.support.PostgresTest;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * 퀘스트 7단계 — 조건 깜짝 퀘스트 10종 (API 명세 v14 10장, 결정 D-107).
 * 테스트 DB는 조건 깜짝을 전부 꺼 둔다({@code test-overrides.sql}) — 여기서는 시험할 퀘스트 하나만 켠다. 조건 깜짝은 후보 풀의
 * <b>맨 뒤</b>에 붙으므로 주사위를 확률 바로 아래({@link #LAST})로 두면 그 퀘스트가 뽑힌다 (일반 후보 수와 무관).
 * 기본 사용자: 필드에 원숭이(1번, 운동) · 쥐(6번, 공부) 두 마리, 대화 상대는 원숭이.
 */
class ConditionalQuestApiTest extends PostgresTest {

	static final String E = "c@habit.kr";

	/** 확률(0.5) 바로 아래 — 후보 풀의 맨 마지막 칸 (floor(0.49999 ÷ 0.5 × n) = n − 1). */
	static final double LAST = 0.49999;

	@MockitoBean
	Dice dice;

	@MockitoSpyBean
	BusinessDates dates;

	@MockitoSpyBean
	BalanceConfig config;

	@MockitoSpyBean
	QuestRepository questRepo;

	@AfterEach
	void offAgain() {
		jdbc.update("update quest.quest_def set is_active = false where kind = 'CONDITIONAL'");
	}

	void enable(String code) {
		jdbc.update("update quest.quest_def set is_active = true where code = ?", code);
		doReturn(0.5).when(config).questSurpriseChance();
		when(dice.roll()).thenReturn(LAST);
	}

	ResultActions as(String access, MockHttpServletRequestBuilder req) throws Exception {
		return mvc.perform(req.header("Authorization", "Bearer " + access));
	}

	ResultActions send(String access, MockHttpServletRequestBuilder req, String body) throws Exception {
		return as(access, req.header(IdempotencyFilter.HEADER, UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	ResultActions quests(String access) throws Exception {
		return as(access, get("/quests")).andExpect(status().isOk());
	}

	ResultActions act(String access, long monster, String action) throws Exception {
		return as(access, post("/monsters/" + monster + "/affection").contentType(MediaType.APPLICATION_JSON)
			.content("{\"action\": \"" + action + "\"}"));
	}

	long monster(int speciesId) {
		return jdbc.queryForObject("select id from monster.user_monster where user_id = ? and species_id = ?", Long.class,
				userIdOf(E), speciesId);
	}

	String speciesName(int speciesId) {
		return jdbc.queryForObject("select name from monster.monster_species where id = ?", String.class, speciesId);
	}

	void own(int speciesId, String location) {
		jdbc.update("""
			insert into monster.user_monster (user_id, species_id, affection, location, acquired_via)
			values (?, ?, 5, ?, 'EXPLORE')""", userIdOf(E), speciesId, location);
	}

	void items(String item, int n) {
		jdbc.update("insert into shop.inventory (user_id, item_code, quantity) values (?, ?, ?)", userIdOf(E), item, n);
	}

	void days(long monster, int ago) {
		jdbc.update("update monster.user_monster set acquired_at = now() - make_interval(days => ?) where id = ?", ago, monster);
	}

	List<Integer> surpriseGold() {
		return jdbc.queryForList("select gold from gift.gift where user_id = ? and source_code = 'QUEST_SURPRISE'",
				Integer.class, userIdOf(E));
	}

	/** 오늘의 깜짝 코드 (없으면 null). */
	String today(String access) throws Exception {
		String body = quests(access).andReturn().getResponse().getContentAsString();
		return JsonPath.read(body, "$.surprise") == null ? null : JsonPath.read(body, "$.surprise.code");
	}

	/** 오늘의 깜짝이 없거나 조건 깜짝이 아니다. */
	boolean notConditional(String access) throws Exception {
		String code = today(access);
		return code == null || !code.startsWith("COND_");
	}

	// ---------- 외로운 ○○ ----------
	@Test
	void 외로운_몬스터_3일_못_쓰다듬으면_뜨고_그_몬스터를_쓰다듬어야_센다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		days(monkey, 5);
		enable("COND_LONELY");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_LONELY"))
			.andExpect(jsonPath("$.surprise.title").value("외로운 " + speciesName(1)))
			.andExpect(jsonPath("$.surprise.targetMonster.monsterId").value(monkey))
			.andExpect(jsonPath("$.surprise.targetMonster.name").value(speciesName(1)))
			.andExpect(jsonPath("$.surprise.target").value(1))
			.andExpect(jsonPath("$.surprise.rewardGold").value(3));

		act(access, monster(6), "PET").andExpect(status().isOk()); // 다른 몬스터 — 일일 퀘스트만 오른다
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		act(access, monkey, "PET").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
		assertThat(jdbc.queryForObject("select title from gift.gift where user_id = ? and source_code = 'QUEST_SURPRISE'",
				String.class, userIdOf(E))).isEqualTo("외로운 " + speciesName(1)); // 선물 제목에도 이름
	}

	@Test
	void 새로_얻은_몬스터는_외롭지_않다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_LONELY");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다) // 방금 얻었으니 3일 못 받은 몬스터가 없다 — 후보가 하나도 안 늘어남
	}

	@Test
	void 어제_쓰다듬은_몬스터는_외롭지_않고_사흘_전이면_외롭다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		long rat = monster(6);
		days(monkey, 10);
		days(rat, 10);
		jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PET', 1)",
				monkey, dates.today().minusDays(1));
		jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PET', 1)",
				rat, dates.today().minusDays(3));
		enable("COND_LONELY");
		quests(access).andExpect(jsonPath("$.surprise.targetMonster.monsterId").value(rat)); // 사흘 전(경계 포함)만
	}

	// ---------- 시무룩한 ○○ ----------
	@Test
	void 호감도_LOW인_몬스터가_있으면_뜨고_그_몬스터에게_쿠키를_줘야_센다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		long rat = monster(6);
		jdbc.update("update monster.user_monster set affection = 1 where id = ?", rat); // 가장 낮은 쪽이 대상
		items("COOKIE", 2);
		enable("COND_GLOOMY");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_GLOOMY"))
			.andExpect(jsonPath("$.surprise.title").value("시무룩한 " + speciesName(6)))
			.andExpect(jsonPath("$.surprise.targetMonster.monsterId").value(rat));

		send(access, post("/monsters/" + monkey + "/feed"), "{\"itemCode\": \"COOKIE\"}").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/monsters/" + rat + "/feed"), "{\"itemCode\": \"COOKIE\"}").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 호감도가_모두_LOW가_아니면_시무룩하지_않다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update monster.user_monster set affection = 40 where user_id = ?", userIdOf(E));
		enable("COND_GLOOMY");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 한 걸음만 더 ----------
	@Test
	void 진화_1레벨_전이면_뜨고_그_몬스터에게_물약을_먹여야_센다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		jdbc.update("update monster.user_monster set level = 9, exp_total = 1100 where id = ?", monkey);
		items("POTION_S", 2);
		enable("COND_ONE_STEP");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_ONE_STEP"))
			.andExpect(jsonPath("$.surprise.title").value(speciesName(1) + ", 한 걸음만 더"))
			.andExpect(jsonPath("$.surprise.targetMonster.monsterId").value(monkey));

		send(access, post("/monsters/" + monster(6) + "/feed"), "{\"itemCode\": \"POTION_S\"}").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/monsters/" + monkey + "/feed"), "{\"itemCode\": \"POTION_S\"}").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
	}

	@Test
	void 레벨_9가_아니면_한_걸음만_더는_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_ONE_STEP");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다) // 기본은 Lv.1
	}

	// ---------- 지갑이 무거워요 ----------
	@Test
	void 골드_300_이상이면_뜨고_물약을_사야_센다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update wallet.wallet set balance = 300 where user_id = ?", userIdOf(E));
		enable("COND_HEAVY_WALLET");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_HEAVY_WALLET"))
			.andExpect(jsonPath("$.surprise.targetMonster").value(org.hamcrest.Matchers.nullValue()));
		send(access, post("/shop/purchases"), "{\"itemCode\": \"BALL\", \"quantity\": 1}").andExpect(status().isCreated());
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		send(access, post("/shop/purchases"), "{\"itemCode\": \"POTION_M\", \"quantity\": 1}").andExpect(status().isCreated());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE")); // 하급이 아니어도 물약이면
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 골드가_300_미만이면_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update wallet.wallet set balance = 299 where user_id = ?", userIdOf(E));
		enable("COND_HEAVY_WALLET");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 빈자리가 쓸쓸해요 ----------
	@Test
	void 필드_5마리_미만이고_가방에_몬스터가_있으면_뜨고_필드로_꺼내야_센다() throws Exception {
		String access = onboardedUser(E);
		own(7, "BAG");
		enable("COND_EMPTY_SPOT");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_EMPTY_SPOT"));
		as(access, patch("/monsters/" + monster(6) + "/location").contentType(MediaType.APPLICATION_JSON)
			.content("{\"location\": \"BAG\"}")).andExpect(status().isOk()); // 필드 → 가방은 안 센다
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, patch("/monsters/" + monster(7) + "/location").contentType(MediaType.APPLICATION_JSON)
			.content("{\"location\": \"FIELD\"}")).andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
	}

	@Test
	void 가방이_비어_있으면_빈자리_퀘스트는_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_EMPTY_SPOT");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 오늘의 파트너 ----------
	@Test
	void 파트너가_된_적_없는_몬스터를_파트너로_지정해야_센다() throws Exception {
		String access = onboardedUser(E);
		own(7, "BAG"); // 3마리 — 쥐 · 새 몬스터는 파트너가 된 적 없음, 원숭이는 시작 파트너
		long rat = monster(6);
		jdbc.update("insert into monster.partner_log (user_monster_id) values (?)", rat); // 쥐는 써 본 몬스터
		enable("COND_PARTNER_TODAY");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_PARTNER_TODAY"));
		as(access, put("/me/partner").contentType(MediaType.APPLICATION_JSON).content("{\"userMonsterId\": " + rat + "}"))
			.andExpect(status().isOk()); // 써 본 몬스터 — 안 센다
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, put("/me/partner").contentType(MediaType.APPLICATION_JSON).content("{\"userMonsterId\": " + monster(7) + "}"))
			.andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(jdbc.queryForObject("select count(*) from monster.partner_log pl join monster.user_monster m on m.id = pl.user_monster_id where m.user_id = ?",
				Integer.class, userIdOf(E))).isEqualTo(3); // 시작 파트너 + 쥐 + 새 몬스터
	}

	@Test
	void 몬스터가_2마리면_오늘의_파트너는_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_PARTNER_TODAY");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 미지의 그림자 ----------
	@Test
	void 못_만난_종이_있는_카테고리를_열어야_센다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_UNKNOWN_SHADOW");
		assertThat(today(access)).isEqualTo("COND_UNKNOWN_SHADOW");
		String target = jdbc.queryForObject(
				"select target_category_code from quest.user_quest where user_id = ? and quest_code = 'COND_UNKNOWN_SHADOW'",
				String.class, userIdOf(E));
		assertThat(target).isIn("ex", "st");
		String other = target.equals("ex") ? "st" : "ex";
		as(access, get("/dex/categories/" + other)).andExpect(status().isOk()); // 다른 카테고리는 안 센다
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, get("/dex/categories/" + target)).andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
	}

	// ---------- 파트너의 한마디 ----------
	@Test
	void 파트너가_3일_말_걸기를_못_받았으면_뜨고_파트너에게_말_걸어야_센다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		days(monkey, 5);
		enable("COND_PARTNER_WORD");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_PARTNER_WORD"))
			.andExpect(jsonPath("$.surprise.title").value(speciesName(1) + "의 한마디"))
			.andExpect(jsonPath("$.surprise.targetMonster.monsterId").value(monkey));
		as(access, get("/monsters/" + monster(6) + "/line")).andExpect(status().isOk()); // 파트너가 아닌 몬스터
		quests(access).andExpect(jsonPath("$.surprise.status").value("IN_PROGRESS"));
		as(access, get("/monsters/" + monkey + "/line")).andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(jdbc.queryForObject("select count(*) from monster.talk_log where user_monster_id = ?", Integer.class, monkey))
			.isEqualTo(1);
	}

	@Test
	void 파트너에게_어제_말을_걸었으면_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		days(monkey, 5);
		jdbc.update("insert into monster.talk_log (user_monster_id, talk_date) values (?, ?)", monkey, dates.today().minusDays(1));
		enable("COND_PARTNER_WORD");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	@Test
	void 말_걸기는_하루_한_줄만_남는다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		as(access, get("/monsters/" + monkey + "/line")).andExpect(status().isOk());
		as(access, get("/monsters/" + monkey + "/line")).andExpect(status().isOk());
		assertThat(jdbc.queryForObject("select count(*) from monster.talk_log where user_monster_id = ?", Integer.class, monkey))
			.isEqualTo(1);
	}

	// ---------- 한 가족 사진 ----------
	@Test
	void 같은_카테고리_3마리가_필드에_있으면_뜨고_서로_다른_3마리를_쓰다듬어야_센다() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		own(3, "FIELD"); // 운동 카테고리 3마리 (1 · 2 · 3) + 공부 1마리
		enable("COND_FAMILY");
		assertThat(today(access)).isEqualTo("COND_FAMILY");
		assertThat(jdbc.queryForObject(
				"select target_category_code from quest.user_quest where user_id = ? and quest_code = 'COND_FAMILY'",
				String.class, userIdOf(E))).isEqualTo("ex");

		act(access, monster(6), "PET").andExpect(status().isOk()); // 공부 몬스터 — 안 센다
		quests(access).andExpect(jsonPath("$.surprise.progress").value(0));
		act(access, monster(1), "PET").andExpect(status().isOk());
		act(access, monster(2), "PET").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.progress").value(2)).andExpect(jsonPath("$.surprise.target").value(3));
		act(access, monster(1), "PET").andExpect(status().isConflict()); // 같은 몬스터 두 번은 안 센다
		quests(access).andExpect(jsonPath("$.surprise.progress").value(2));
		act(access, monster(3), "PET").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 필드에_같은_카테고리가_3마리_미만이면_가족_사진은_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		enable("COND_FAMILY");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 새 땅을 열어요 ----------
	@Test
	void 해금권이_있으면_뜨고_새_카테고리를_열어야_센다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("insert into habit.category_unlock_ticket (user_id, milestone) values (?, 5)", userIdOf(E));
		enable("COND_UNLOCK");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_UNLOCK"));
		send(access, post("/categories/fd/unlock"), "{}").andExpect(status().isCreated());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"));
		assertThat(surpriseGold()).containsExactly(3);
	}

	@Test
	void 해금권이_없으면_새_땅은_안_뜬다() throws Exception {
		String access = onboardedUser(E);
		enable("COND_UNLOCK");
		assertThat(notConditional(access)).isTrue(); // 조건이 안 맞으면 후보에 안 들어간다 (일반 깜짝이 대신 뜰 수는 있다)
	}

	// ---------- 공통 규칙 ----------
	@Test
	void 한_풀_하루_최대_1개이고_다시_조회해도_같고_월간_업적에는_안_센다() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		days(monkey, 5);
		enable("COND_LONELY");
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_LONELY"));
		when(dice.roll()).thenReturn(0.99); // 다시 굴렸다면 사라졌을 값
		quests(access).andExpect(jsonPath("$.surprise.code").value("COND_LONELY"));
		assertThat(jdbc.queryForObject(
				"select count(*) from quest.user_quest where user_id = ? and (quest_code like 'SURPRISE%' or quest_code like 'COND%')",
				Integer.class, userIdOf(E))).isEqualTo(1);

		act(access, monkey, "PET").andExpect(status().isOk());
		quests(access).andExpect(jsonPath("$.surprise.status").value("DONE"))
			.andExpect(jsonPath("$.monthly.completed").value(1)); // 일일 "쓰다듬기"만 — 조건 깜짝은 안 센다
		String body = as(access, get("/achievements")).andReturn().getResponse().getContentAsString();
		List<Integer> current = JsonPath.read(body, "$.achievements[?(@.code=='QUEST_DONE')].current");
		assertThat(current).containsExactly(1);
	}

	@Test
	void 꺼둔_조건_깜짝은_조건이_맞아도_후보에_안_들어간다() throws Exception {
		String access = onboardedUser(E);
		days(monster(1), 5); // 외로움 조건은 맞지만 COND_LONELY가 꺼져 있다 (is_active false)
		doReturn(0.5).when(config).questSurpriseChance();
		when(dice.roll()).thenReturn(LAST);
		String code = today(access);
		assertThat(code).isNotNull().doesNotStartWith("COND_"); // 일반 깜짝의 마지막 후보
	}
}
