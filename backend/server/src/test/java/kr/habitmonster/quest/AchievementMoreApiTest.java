package kr.habitmonster.quest;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import kr.habitmonster.common.BusinessDates;
import kr.habitmonster.config.BalanceConfig;
import kr.habitmonster.idempotency.IdempotencyFilter;
import kr.habitmonster.support.PostgresTest;

import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * 퀘스트 8단계 — 업적 나머지 19종 · 돌아온 모험가 · 히든 (API 명세 v15 12장, 결정 D-108). 값은 기록에서 다시 세므로 지난 기록은 테이블에 바로 넣어 만든다.
 * 기본 사용자: 필드에 원숭이(1번 종, 운동) · 쥐(6번 종, 공부), 습관 "아침 러닝" 하나.
 *
 * <p>바꿔 끼우는 빈은 {@link AchievementApiTest}와 같은 조합(BusinessDates · BalanceConfig) — Spring 테스트 컨텍스트를 같이 쓴다.
 */
class AchievementMoreApiTest extends PostgresTest {

	static final String E = "m@habit.kr";

	@MockitoSpyBean
	BusinessDates dates;

	@MockitoSpyBean
	BalanceConfig config;

	ResultActions as(String access, MockHttpServletRequestBuilder req) throws Exception {
		return mvc.perform(req.header("Authorization", "Bearer " + access));
	}

	ResultActions send(String access, MockHttpServletRequestBuilder req, String body) throws Exception {
		return as(access, req.header(IdempotencyFilter.HEADER, UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	ResultActions achievements(String access) throws Exception {
		return as(access, get("/achievements")).andExpect(status().isOk());
	}

	long uid() {
		return userIdOf(E);
	}

	long monster(int speciesId) {
		return jdbc.queryForObject("select id from monster.user_monster where user_id = ? and species_id = ?", Long.class, uid(),
				speciesId);
	}

	void own(int speciesId, String location) {
		jdbc.update("""
			insert into monster.user_monster (user_id, species_id, affection, location, acquired_via)
			values (?, ?, 5, ?, 'EXPLORE')""", uid(), speciesId, location);
	}

	/** 받은 단계 — "코드:단계" 꼴. */
	List<String> achieved() {
		return jdbc.queryForList("select achievement_code || ':' || stage from quest.user_achievement where user_id = ? order by id",
				String.class, uid());
	}

	/** 체크인 첫 제출 (습관 하나를 "했어"로). */
	ResultActions checkin(String access) throws Exception {
		long id = jdbc.queryForObject("select id from habit.habit where user_id = ? and name = ?", Long.class, uid(), "아침 러닝");
		return send(access, post("/checkins/today"), "{\"businessDate\": \"" + dates.today() + "\", \"answers\": [{\"habitId\": " + id
				+ ", \"done\": true, \"value\": 30}]}");
	}

	/** 그날의 체크인 + 탐색 기회 줄 (탐색 기록의 바탕). */
	void quota(LocalDate date) {
		long checkin = jdbc.queryForObject("""
			insert into habit.daily_checkin (user_id, checkin_date, habit_count, total_score, counted_score)
			values (?, ?, 1, 0, 0) returning id""", Long.class, uid(), date);
		jdbc.update("""
			insert into monster.daily_explore_quota (user_id, quota_date, base_count, used_count, source_checkin_id)
			values (?, ?, 3, 0, ?)""", uid(), date, checkin);
	}

	/** {@code firstDay}일 전부터 {@code days}일 동안 하루 {@code perDay}번 꽝 (탐색 기록만 — 체크인 일수도 따라 늘어난다). */
	void misses(int firstDay, int days, int perDay) {
		for (int d = firstDay; d < firstDay + days; d++) {
			LocalDate date = dates.today().minusDays(d);
			quota(date);
			for (int seq = 1; seq <= perDay; seq++) {
				jdbc.update("insert into monster.explore_log (user_id, quota_date, seq, idempotency_key, result) values (?, ?, ?, ?, 'MISS')",
						uid(), date, seq, UUID.randomUUID());
			}
		}
	}

	/** 받은 단계 중 이름이 {@code prefix}로 시작하는 것만 (탐색 기록용 체크인이 체크인 일수 업적을 함께 올리므로). */
	List<String> achieved(String prefix) {
		return achieved().stream().filter(a -> a.startsWith(prefix)).toList();
	}

	// ---------- 공개 · 히든 ----------
	@Test
	void 처음엔_29종_중_공개_27종만_보이고_히든은_목록에_없다() throws Exception {
		String access = onboardedUser(E);
		achievements(access).andExpect(jsonPath("$.achievements", hasSize(27)))
			.andExpect(jsonPath("$.achievements[?(@.hidden == true)]", hasSize(0)))
			.andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')]", hasSize(0)))
			.andExpect(jsonPath("$.achievements[10].code").value("PERIOD_D7"))
			.andExpect(jsonPath("$.achievements[10].hidden").value(false))
			.andExpect(jsonPath("$.achievements[10].stages[0].title").value("일주일의 약속"));
		assertThat(achieved()).isEmpty();
	}

	@Test
	void 필드에_5마리가_서면_몬스터_친구들이_나타나고_4마리면_계속_숨는다() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		own(3, "FIELD"); // 필드 4마리
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')]", hasSize(0)));
		own(7, "FIELD"); // 5마리
		achievements(access).andExpect(jsonPath("$.achievements", hasSize(28)))
			.andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')].hidden").value(true))
			.andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')].current").value(5))
			.andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')].stages[0].title").value("몬스터 친구들"));
		assertThat(achieved()).containsExactly("HIDDEN_FRIENDS:1");
		jdbc.update("update monster.user_monster set location = 'BAG' where user_id = ? and species_id = 7", uid()); // 한 번 받으면 유지
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_FRIENDS')]", hasSize(1)));
	}

	@Test
	void 하루에_서로_다른_5마리를_쓰다듬으면_쓰다듬기_장인() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		own(3, "FIELD");
		own(7, "BAG");
		List<Long> ids = jdbc.queryForList("select id from monster.user_monster where user_id = ? order by id", Long.class, uid());
		for (int i = 0; i < 4; i++) { // 4마리 → 아직
			jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PET', 1)",
					ids.get(i), dates.today());
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_PET_MASTER')]", hasSize(0)));
		jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PET', 1)",
				ids.get(4), dates.today());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_PET_MASTER')].stages[0].title").value("쓰다듬기 장인"));
		assertThat(achieved()).contains("HIDDEN_PET_MASTER:1");
	}

	@Test
	void 며칠에_나눠_쓰다듬은_것은_하루_5마리가_아니다() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		own(3, "FIELD");
		own(7, "BAG");
		List<Long> ids = jdbc.queryForList("select id from monster.user_monster where user_id = ? order by id", Long.class, uid());
		for (int i = 0; i < 5; i++) {
			jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PET', 1)",
					ids.get(i), dates.today().minusDays(i));
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'HIDDEN_PET_MASTER')]", hasSize(0)));
	}

	// ---------- B 습관 ----------
	@Test
	void 기간을_채운_기록이_있으면_완주_업적과_첫_연장을_받는다() throws Exception {
		String access = onboardedUser(E);
		long habit = jdbc.queryForObject("select id from habit.habit where user_id = ?", Long.class, uid());
		String[][] periods = { { "2", "D7", "7" }, { "3", "D30", "30" }, { "4", "D100", "100" } };
		for (String[] p : periods) {
			jdbc.update("""
				insert into habit.habit_period (habit_id, seq, period_code, period_days, daily_target, started_on, filled_days, ended_on, period_bonus)
				values (?, ?, ?, ?, 30, ?, ?, ?, 0)""", habit, Integer.parseInt(p[0]), p[1], Integer.parseInt(p[2]),
					dates.today().minusDays(200), Integer.parseInt(p[2]), dates.today().minusDays(10));
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'PERIOD_D7')].stages[0].achievedAt").isNotEmpty());
		assertThat(achieved()).contains("PERIOD_D7:1", "PERIOD_D30:1", "PERIOD_D100:1", "FIRST_EXTEND:1");
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'PERIOD_D100')].stages[0].title").value("백 일의 약속"))
			.andExpect(jsonPath("$.achievements[?(@.code == 'FIRST_EXTEND')].current").value(3));
	}

	@Test
	void 아직_채우지_않은_기간은_완주가_아니다() throws Exception {
		String access = onboardedUser(E);
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'PERIOD_D30')].current").value(0))
			.andExpect(jsonPath("$.achievements[?(@.code == 'FIRST_EXTEND')].current").value(0));
		assertThat(achieved()).isEmpty();
	}

	@Test
	void 습관을_다섯째로_만들면_바로_습관_5개_동시를_받는다() throws Exception {
		String access = onboardedUser(E);
		for (int i = 1; i <= 3; i++) { // 이미 있는 1개 + 3개 = 4개
			jdbc.update("insert into habit.habit (user_id, category_code, measure_type_id, name) values (?, 'st', 5, ?)", uid(), "공부" + i);
		}
		assertThat(achieved()).isEmpty();
		send(access, post("/habits"), "{\"categoryCode\": \"st\", \"measureTypeId\": 5, \"name\": \"문제집\", \"dailyTarget\": 20, \"periodCode\": \"D30\"}")
			.andExpect(status().isCreated());
		assertThat(achieved()).containsExactly("HABITS_FIVE:1"); // 조회 없이 이벤트로
	}

	@Test
	void 카테고리_레벨_10과_20을_단계로_받는다() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update habit.user_category set level = 9 where user_id = ?", uid());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CATEGORY_LEVEL')].current").value(9));
		assertThat(achieved()).isEmpty();
		jdbc.update("update habit.user_category set level = 10 where user_id = ? and category_code = 'ex'", uid());
		achievements(access);
		assertThat(achieved()).containsExactly("CATEGORY_LEVEL:1");
		jdbc.update("update habit.user_category set level = 20 where user_id = ? and category_code = 'st'", uid());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CATEGORY_LEVEL')].stages[1].title").value("카테고리 달인"));
		assertThat(achieved()).containsExactly("CATEGORY_LEVEL:1", "CATEGORY_LEVEL:2");
	}

	@Test
	void 카테고리를_여섯_개_다_열면_모든_땅의_개척자() throws Exception {
		String access = onboardedUser(E);
		for (String c : new String[] { "fd", "md", "sl" }) {
			jdbc.update("insert into habit.user_category (user_id, category_code, opened_via) values (?, ?, 'TICKET')", uid(), c);
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CATEGORIES_OPEN')].current").value(5));
		assertThat(achieved()).isEmpty();
		jdbc.update("insert into habit.user_category (user_id, category_code, opened_via) values (?, 'mn', 'TICKET')", uid());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CATEGORIES_OPEN')].stages[0].title").value("모든 땅의 개척자"));
		assertThat(achieved()).containsExactly("CATEGORIES_OPEN:1");
	}

	// ---------- C 교감 ----------
	@Test
	void 쿠키로_호감도_100이_되면_바로_절친이_생겼어요() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update monster.user_monster set affection = 98 where id = ?", monster(1));
		jdbc.update("insert into shop.inventory (user_id, item_code, quantity) values (?, 'COOKIE', 1)", uid());
		send(access, post("/monsters/" + monster(1) + "/feed"), "{\"itemCode\": \"COOKIE\"}").andExpect(status().isOk());
		assertThat(achieved()).containsExactly("BEST_FRIEND:1"); // 조회 없이 이벤트로
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'BEST_FRIEND')].stages[0].title").value("절친이 생겼어요"));
	}

	@Test
	void 절친_1_3_5마리_경계() throws Exception {
		String access = onboardedUser(E);
		own(2, "FIELD");
		own(3, "BAG");
		jdbc.update("update monster.user_monster set affection = 100 where user_id = ? and species_id in (1, 6)", uid());
		achievements(access);
		assertThat(achieved()).containsExactly("BEST_FRIEND:1"); // 2마리 → 1단계만
		jdbc.update("update monster.user_monster set affection = 100 where user_id = ? and species_id = 2", uid());
		achievements(access);
		assertThat(achieved()).containsExactly("BEST_FRIEND:1", "BEST_FRIEND:2"); // 3마리
	}

	@Test
	void 간식_10번이면_간식_담당_9번은_아직() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		for (int i = 1; i <= 9; i++) {
			jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'FEED', 2)",
					monkey, dates.today().minusDays(i));
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'COOKIE_COUNT')].current").value(9));
		assertThat(achieved()).isEmpty();
		jdbc.update("insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'FEED', 2)",
				monkey, dates.today());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'COOKIE_COUNT')].stages[0].title").value("간식 담당"));
		assertThat(achieved()).containsExactly("COOKIE_COUNT:1");
	}

	@Test
	void 레벨_10이면_첫_진화_20이면_최종_진화도() throws Exception {
		String access = onboardedUser(E);
		jdbc.update("update monster.user_monster set level = 9, exp_total = 1000 where id = ?", monster(1));
		achievements(access);
		assertThat(achieved()).isEmpty();
		jdbc.update("update monster.user_monster set level = 10, exp_total = 1125 where id = ?", monster(1));
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EVOLVE_FIRST')].stages[0].title").value("첫 진화"));
		assertThat(achieved()).containsExactly("EVOLVE_FIRST:1");
		jdbc.update("update monster.user_monster set level = 20, exp_total = 2375 where id = ?", monster(1));
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EVOLVE_FINAL')].stages[0].title").value("최종 진화"));
		assertThat(achieved()).containsExactly("EVOLVE_FIRST:1", "EVOLVE_FINAL:1");
	}

	@Test
	void 말_건_날이_10이면_말동무_같은_날은_한_번() throws Exception {
		String access = onboardedUser(E);
		long monkey = monster(1);
		for (int i = 1; i <= 9; i++) {
			jdbc.update("insert into monster.talk_log (user_monster_id, talk_date) values (?, ?)", monkey, dates.today().minusDays(i));
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'TALK_COUNT')].current").value(9));
		assertThat(achieved()).isEmpty();
		as(access, get("/monsters/" + monkey + "/line")).andExpect(status().isOk()); // 오늘 한 번 (이벤트)
		assertThat(achieved()).containsExactly("TALK_COUNT:1");
		as(access, get("/monsters/" + monkey + "/line")).andExpect(status().isOk()); // 같은 날 또 → 늘지 않음
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'TALK_COUNT')].current").value(10));
	}

	// ---------- D 탐색 ----------
	@Test
	void 카테고리의_종을_모두_가지면_한_분야_정복() throws Exception {
		String access = onboardedUser(E);
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'DEX_CATEGORY_DONE')].current").value(0));
		for (int s = 2; s <= 4; s++) { // 운동 카테고리 5종 중 1 · 2 · 3 · 4번 — 아직 5번이 없다
			jdbc.update("insert into monster.dex_entry (user_id, species_id) values (?, ?)", uid(), s);
		}
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'DEX_CATEGORY_DONE')].current").value(0));
		jdbc.update("insert into monster.dex_entry (user_id, species_id) values (?, 5)", uid());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'DEX_CATEGORY_DONE')].current").value(1))
			.andExpect(jsonPath("$.achievements[?(@.code == 'DEX_CATEGORY_DONE')].stages[0].title").value("한 분야 정복"));
		assertThat(achieved()).containsExactly("DEX_CATEGORY_DONE:1");
	}

	@Test
	void 탐색_51회는_탐험가_견습이고_꽝_51회면_풀숲_단골도_받는다() throws Exception {
		String access = onboardedUser(E);
		misses(1, 16, 3); // 48회
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EXPLORE_COUNT')].current").value(48));
		assertThat(achieved("EXPLORE")).containsExactly("EXPLORE_MISS:1"); // 꽝 10회는 넘었고 탐색 50회는 아직
		misses(17, 1, 3); // 17번째 날 — 51회
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EXPLORE_COUNT')].stages[0].title").value("탐험가 견습"));
		assertThat(achieved("EXPLORE")).containsExactly("EXPLORE_MISS:1", "EXPLORE_COUNT:1");
	}

	@Test
	void 꽝_9회는_아직_10회면_풀숲_단골() throws Exception {
		String access = onboardedUser(E);
		misses(1, 3, 3); // 9회
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EXPLORE_MISS')].current").value(9));
		assertThat(achieved("EXPLORE")).isEmpty();
		jdbc.update("insert into monster.explore_log (user_id, quota_date, seq, idempotency_key, result) values (?, ?, 4, ?, 'MISS')",
				uid(), dates.today().minusDays(1), UUID.randomUUID());
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'EXPLORE_MISS')].stages[0].title").value("풀숲 단골"));
		assertThat(achieved("EXPLORE")).containsExactly("EXPLORE_MISS:1");
	}

	@Test
	void 볼을_던졌다_놓치면_아쉬운_이별_잡은_것은_세지_않는다() throws Exception {
		String access = onboardedUser(E);
		LocalDate day = dates.today().minusDays(1);
		quota(day);
		long consumption = jdbc.queryForObject("""
			insert into shop.item_consumption (user_id, item_code, quantity, consumer_key) values (?, 'BALL', 1, ?) returning id""",
				Long.class, uid(), "CAPTURE:" + UUID.randomUUID());
		long captured = jdbc.queryForObject("""
			insert into shop.item_consumption (user_id, item_code, quantity, consumer_key) values (?, 'BALL', 1, ?) returning id""",
				Long.class, uid(), "CAPTURE:" + UUID.randomUUID());
		own(7, "BAG");
		jdbc.update("""
			insert into monster.explore_log (user_id, quota_date, seq, idempotency_key, result, species_id, outcome, consumption_id, user_monster_id, resolved_at)
			values (?, ?, 1, ?, 'ENCOUNTER', 7, 'CAPTURED', ?, ?, now())""", uid(), day, UUID.randomUUID(), captured, monster(7));
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CAPTURE_ESCAPED')].current").value(0));
		assertThat(achieved("CAPTURE")).isEmpty();
		jdbc.update("""
			insert into monster.explore_log (user_id, quota_date, seq, idempotency_key, result, species_id, outcome, consumption_id, resolved_at)
			values (?, ?, 2, ?, 'ENCOUNTER', 8, 'ESCAPED', ?, now())""", uid(), day, UUID.randomUUID(), consumption);
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'CAPTURE_ESCAPED')].stages[0].title").value("아쉬운 이별"));
		assertThat(achieved("CAPTURE")).containsExactly("CAPTURE_ESCAPED:1");
	}

	// ---------- 돌아온 모험가 ----------
	/** 출석 기록을 이 날들로만 (온보딩 때 생긴 오늘 출석도 지운다). */
	void attendedAgo(int... daysAgo) {
		jdbc.update("delete from habit.attendance where user_id = ?", uid());
		for (int d : daysAgo) {
			jdbc.update("insert into habit.attendance (user_id, attended_on) values (?, ?)", uid(), dates.today().minusDays(d));
		}
	}

	/** 앱을 연 것처럼 출석 (그날 첫 출석이면 복귀 판정). */
	void attend(String access) throws Exception {
		as(access, post("/me/attendance")).andExpect(status().isOk());
	}

	int comebacks() {
		return jdbc.queryForObject("select count(*) from quest.comeback_log where user_id = ?", Integer.class, uid());
	}

	@Test
	void 마지막_출석이_8일_전이면_복귀_보상_칭호와_하급_물약_선물() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(8); // 사이에 접속하지 않은 날 7일
		attend(access);

		assertThat(jdbc.queryForList("select away_days || '/' || returned_on from quest.comeback_log where user_id = ?", String.class, uid()))
			.containsExactly("7/" + dates.today());
		long log = jdbc.queryForObject("select id from quest.comeback_log where user_id = ?", Long.class, uid());
		assertThat(jdbc.queryForList("""
			select title || '/' || item_code || '/' || item_quantity || '/' || gold || '/' || source_ref
			  from gift.gift where user_id = ? and source_code = 'QUEST_ACHIEVEMENT'""", String.class, uid()))
			.containsExactly("돌아온 모험가: 하급 물약/POTION_S/1/0/COMEBACK-" + log);
		assertThat(achieved()).contains("COMEBACK:1");
		achievements(access).andExpect(jsonPath("$.achievements[?(@.code == 'COMEBACK')].stages[0].title").value("돌아온 모험가"));
	}

	@Test
	void 마지막_출석이_7일_전이면_접속하지_않은_날_6일이라_아직() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(7);
		attend(access);
		assertThat(comebacks()).isZero();
		assertThat(achieved()).doesNotContain("COMEBACK:1");
	}

	@Test
	void 출석_기록이_없던_사람은_복귀가_아니다() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(); // 이전 출석 없음
		attend(access);
		assertThat(comebacks()).isZero();
	}

	@Test
	void 지난_복귀로부터_29일이면_쿨다운_중이라_아직() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(9);
		jdbc.update("insert into quest.comeback_log (user_id, returned_on, away_days) values (?, ?, 9)", uid(), dates.today().minusDays(29));
		attend(access);
		assertThat(comebacks()).isEqualTo(1); // 새로 안 생김
	}

	@Test
	void 지난_복귀로부터_30일이면_다시_물약만_받는다() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(9);
		jdbc.update("insert into quest.comeback_log (user_id, returned_on, away_days) values (?, ?, 9)", uid(), dates.today().minusDays(30));
		attend(access);
		assertThat(comebacks()).isEqualTo(2);
		assertThat(jdbc.queryForObject("select count(*) from gift.gift where user_id = ? and source_code = 'QUEST_ACHIEVEMENT' and item_code = 'POTION_S'",
				Integer.class, uid())).isEqualTo(1);
		assertThat(achieved()).contains("COMEBACK:1"); // 칭호는 단계 하나라 처음 한 번
	}

	@Test
	void 같은_날_출석을_또_해도_복귀는_한_번이고_체크인을_안_해도_받는다() throws Exception {
		String access = onboardedUser(E);
		attendedAgo(8);
		attend(access);
		attend(access); // 같은 날 두 번째 — 이벤트 없음
		assertThat(comebacks()).isEqualTo(1);
		assertThat(jdbc.queryForObject("select count(*) from habit.daily_checkin where user_id = ? and checkin_date = ?", Integer.class,
				uid(), dates.today())).isZero(); // 체크인은 안 했는데도
		assertThat(achieved()).contains("COMEBACK:1");
	}

	@Test
	void 퀘스트를_끄면_복귀_보상도_없다() throws Exception {
		String access = onboardedUser(E);
		org.mockito.Mockito.doReturn(false).when(config).questEnabled();
		attendedAgo(10);
		attend(access);
		assertThat(comebacks()).isZero();
	}
}
