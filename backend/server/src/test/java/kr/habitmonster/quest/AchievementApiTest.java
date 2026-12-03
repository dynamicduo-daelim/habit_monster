package kr.habitmonster.quest;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.mockito.Mockito.doReturn;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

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
 * 퀘스트 5단계 — 업적 · 칭호 1차 (API 명세 v12 12장, 결정 D-102). 값은 기록에서 다시 세므로, 지난 기록은 테이블에 바로 넣어 만든다.
 *
 * <p>바꿔 끼우는 빈은 {@code QuestWeeklyApiTest} · {@code QuestMonthlyApiTest}와 같은 조합(BusinessDates · BalanceConfig) —
 * Spring 테스트 컨텍스트를 같이 써서 테스트 DB 연결 한도를 넘지 않게 (backend/CLAUDE.md, 11-26).
 */
class AchievementApiTest extends PostgresTest {

	static final String E = "a@habit.kr";

	/** 시간 습관이 없는 온보딩 — 일일 "타이머" 퀘스트가 잠긴다. */
	static final String NO_TIMER_ONBOARDING = """
		{"categories": ["ex", "st"],
		 "habits": [{"categoryCode": "st", "measureTypeId": 5, "name": "문제집", "dailyTarget": 20, "periodCode": "D30"}],
		 "goals": [{"goalType": "WEEKLY", "title": "헬스장 3번 가기"}]}""";

	@MockitoSpyBean
	BusinessDates dates;

	@MockitoSpyBean
	BalanceConfig config;

	ResultActions as(String access, MockHttpServletRequestBuilder req) throws Exception {
		return mvc.perform(req.header("Authorization", "Bearer " + access));
	}

	ResultActions achievements(String access) throws Exception {
		return as(access, get("/achievements"));
	}

	/** 체크인 첫 제출 (습관 하나를 "했어"로). */
	ResultActions checkin(String access, String habit, int value) throws Exception {
		long id = jdbc.queryForObject("select id from habit.habit where user_id = ? and name = ?", Long.class,
				userIdOf(E), habit);
		return as(access, post("/checkins/today").header(IdempotencyFilter.HEADER, UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"businessDate\": \"" + dates.today() + "\", \"answers\": [{\"habitId\": " + id
					+ ", \"done\": true, \"value\": " + value + "}]}"));
	}

	ResultActions act(String access, String action) throws Exception {
		return as(access, post("/monsters/" + monkey() + "/affection").contentType(MediaType.APPLICATION_JSON)
			.content("{\"action\": \"" + action + "\"}"));
	}

	void talk(String access) throws Exception {
		as(access, get("/monsters/" + monkey() + "/line")).andExpect(status().isOk());
	}

	long monkey() {
		return jdbc.queryForObject("select id from monster.user_monster where user_id = ? and species_id = 1", Long.class,
				userIdOf(E));
	}

	/** 지난 체크인 n일 (어제부터 거꾸로) — 이 기능 전 기록처럼. */
	void pastCheckins(int n) {
		for (int i = 1; i <= n; i++) {
			jdbc.update("""
				insert into habit.daily_checkin (user_id, checkin_date, habit_count, total_score, counted_score)
				values (?, ?, 1, 0, 0)""", userIdOf(E), dates.today().minusDays(i));
		}
	}

	void pastAttendance(int from, int to) {
		for (int i = from; i <= to; i++) {
			jdbc.update("insert into habit.attendance (user_id, attended_on) values (?, ?)", userIdOf(E),
					dates.today().minusDays(i));
		}
	}

	/** 받은 단계 — "코드:단계" 꼴, 받은 순서. */
	List<String> achieved() {
		return jdbc.queryForList("""
			select achievement_code || ':' || stage from quest.user_achievement where user_id = ? order by id""",
				String.class, userIdOf(E));
	}

	/** 업적 선물 — "제목 / 골드". */
	List<String> achievementGifts() {
		return jdbc.queryForList("""
			select title || ' / ' || gold from gift.gift where user_id = ? and source_code = 'QUEST_ACHIEVEMENT' order by id""",
				String.class, userIdOf(E));
	}

	String displayTitle(String access) throws Exception {
		String body = as(access, get("/me/status")).andExpect(status().isOk()).andReturn().getResponse()
			.getContentAsString();
		Object v = com.jayway.jsonpath.JsonPath.read(body, "$.displayTitle");
		return (String) v;
	}

	// ---------- 조회 ----------
	@Test
	void 처음엔_공개_27종이_모두_아직이고_표시_칭호는_없다() throws Exception {
		String access = onboardedUser(E);
		achievements(access).andExpect(status().isOk())
			.andExpect(jsonPath("$.enabled").value(true))
			.andExpect(jsonPath("$.displayTitle").doesNotExist())
			.andExpect(jsonPath("$.achievements", hasSize(27)))
			.andExpect(jsonPath("$.achievements[0].code").value("CHECKIN_DAYS"))
			.andExpect(jsonPath("$.achievements[0].name").value("체크인 누적 일수"))
			.andExpect(jsonPath("$.achievements[0].current").value(0))
			.andExpect(jsonPath("$.achievements[0].stages", hasSize(4)))
			.andExpect(jsonPath("$.achievements[0].stages[1].threshold").value(7))
			.andExpect(jsonPath("$.achievements[0].stages[1].title").value("기록하는 모험가"))
			.andExpect(jsonPath("$.achievements[0].stages[1].gold").value(20))
			.andExpect(jsonPath("$.achievements[0].stages[1].achievedAt").doesNotExist())
			.andExpect(jsonPath("$.achievements[5].code").value("DEX_COUNT"))
			.andExpect(jsonPath("$.achievements[5].current").value(2)) // 스타터 2종
			.andExpect(jsonPath("$.achievements[9].code").value("PERFECT_WEEK"));
		assertThat(achieved()).isEmpty();
		assertThat(displayTitle(access)).isNull();
	}

	// ---------- 이벤트로 판정 ----------
	@Test
	void 첫_체크인이면_첫_기록을_받고_상태에_칭호가_보인다_골드_0이라_선물은_없다() throws Exception {
		String access = onboardedUser(E);
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());

		assertThat(achieved()).containsExactly("CHECKIN_DAYS:1");
		assertThat(achievementGifts()).isEmpty();
		assertThat(displayTitle(access)).isEqualTo("첫 기록");
		achievements(access).andExpect(jsonPath("$.displayTitle").value("첫 기록"))
			.andExpect(jsonPath("$.achievements[0].current").value(1))
			.andExpect(jsonPath("$.achievements[0].stages[0].achievedAt").isNotEmpty());
	}

	@Test
	void 지난_기록도_세서_넘은_단계를_한꺼번에_받고_높은_단계가_표시된다() throws Exception {
		String access = onboardedUser(E);
		pastCheckins(6); // 이 기능 전 6일
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated()); // 7일째

		assertThat(achieved()).containsExactly("CHECKIN_DAYS:1", "CHECKIN_DAYS:2");
		assertThat(achievementGifts()).containsExactly("업적: 기록하는 모험가 / 20");
		assertThat(displayTitle(access)).isEqualTo("기록하는 모험가");
	}

	@Test
	void 경계값_6일은_아직_7일이면_받는다() throws Exception {
		String access = onboardedUser(E);
		pastAttendance(1, 6);
		achievements(access).andExpect(jsonPath("$.achievements[1].code").value("ATTEND_DAYS"))
			.andExpect(jsonPath("$.achievements[1].current").value(6))
			.andExpect(jsonPath("$.achievements[1].stages[0].achievedAt").doesNotExist());
		assertThat(achieved()).isEmpty();

		as(access, post("/me/attendance")).andExpect(status().isOk()); // 7일째 — 출석 이벤트로 판정
		assertThat(achieved()).containsExactly("ATTEND_DAYS:1");
		assertThat(displayTitle(access)).isEqualTo("단골 손님");
	}

	@Test
	void 같은_단계는_두_번_주지_않는다() throws Exception {
		String access = onboardedUser(E);
		pastCheckins(6);
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());
		achievements(access).andExpect(status().isOk());
		achievements(access).andExpect(status().isOk());

		assertThat(achieved()).containsExactly("CHECKIN_DAYS:1", "CHECKIN_DAYS:2");
		assertThat(achievementGifts()).hasSize(1);
	}

	@Test
	void 나중에_받은_칭호로_표시가_바뀐다() throws Exception {
		String access = onboardedUser(E);
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());
		assertThat(displayTitle(access)).isEqualTo("첫 기록");

		pastAttendance(1, 6);
		as(access, post("/me/attendance")).andExpect(status().isOk());
		assertThat(displayTitle(access)).isEqualTo("단골 손님");
	}

	@Test
	void 놀아주기_10번째에_놀이_친구() throws Exception {
		String access = onboardedUser(E);
		for (int i = 1; i <= 9; i++) {
			jdbc.update("""
				insert into monster.affection_action (user_monster_id, action_date, action_type, gain) values (?, ?, 'PLAY', 0)""",
					monkey(), dates.today().minusDays(i));
		}
		act(access, "PLAY").andExpect(status().isOk());
		assertThat(achieved()).containsExactly("PLAY_COUNT:1");
		assertThat(displayTitle(access)).isEqualTo("놀이 친구");
	}

	@Test
	void 도감_5종이면_조회_때_받고_골드_선물을_받으면_원장에_업적_사유로_적립된다() throws Exception {
		String access = onboardedUser(E);
		long user = userIdOf(E);
		for (int species : new int[] { 2, 3, 4 }) {
			jdbc.update("insert into monster.dex_entry (user_id, species_id) values (?, ?)", user, species);
		}
		jdbc.update("update monster.monster_user set dex_count = dex_count + 3 where user_id = ?", user);

		achievements(access).andExpect(jsonPath("$.achievements[5].current").value(5))
			.andExpect(jsonPath("$.displayTitle").value("새내기 수집가"));
		assertThat(achievementGifts()).containsExactly("업적: 새내기 수집가 / 20");

		long gift = jdbc.queryForObject("select id from gift.gift where user_id = ? and source_code = 'QUEST_ACHIEVEMENT'",
				Long.class, user);
		as(access, post("/gifts/" + gift + "/claim").header(IdempotencyFilter.HEADER, UUID.randomUUID().toString()))
			.andExpect(status().isOk());
		assertThat(jdbc.queryForObject("""
			select amount from wallet.wallet_ledger where user_id = ? and reason_code = 'QUEST_ACHIEVEMENT' and ref_id = ?""",
				Integer.class, user, String.valueOf(gift))).isEqualTo(20);
	}

	// ---------- 퀘스트 · 배지 뒤 판정 ----------
	@Test
	void 잠긴_타이머_퀘스트를_빼고_일일_퀘스트를_모두_끝내면_완벽한_하루() throws Exception {
		String access = signUp(E);
		onboard(access, NO_TIMER_ONBOARDING).andExpect(status().isCreated());
		checkin(access, "문제집", 20).andExpect(status().isCreated());
		act(access, "PET").andExpect(status().isOk());
		assertThat(achieved()).doesNotContain("PERFECT_DAY:1");

		talk(access); // 남은 하나 (타이머는 잠김)
		assertThat(achieved()).contains("PERFECT_DAY:1");
		achievements(access).andExpect(jsonPath("$.achievements[8].code").value("PERFECT_DAY"))
			.andExpect(jsonPath("$.achievements[8].current").value(1));
	}

	@Test
	void 타이머_퀘스트가_열려_있으면_셋만_끝내서는_완벽한_하루가_아니다() throws Exception {
		String access = onboardedUser(E); // 아침 러닝 = 시간 습관
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());
		act(access, "PET").andExpect(status().isOk());
		talk(access);
		achievements(access).andExpect(jsonPath("$.achievements[8].current").value(0));
		assertThat(achieved()).doesNotContain("PERFECT_DAY:1");
	}

	@Test
	void 월간_배지를_받으면_첫_배지() throws Exception {
		String access = onboardedUser(E);
		doReturn(1).when(config).questMonthlyTarget();
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated()); // 퀘스트 1개 완료 → 배지
		assertThat(achieved()).contains("MONTHLY_BADGES:1");
	}

	// ---------- 끄기 ----------
	@Test
	void 퀘스트를_끄면_빈_목록이고_판정하지_않으며_켜면_그대로_보인다() throws Exception {
		String access = onboardedUser(E);
		pastAttendance(1, 6);
		as(access, post("/me/attendance")).andExpect(status().isOk());
		assertThat(achieved()).containsExactly("ATTEND_DAYS:1");

		doReturn(false).when(config).questEnabled();
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());
		achievements(access).andExpect(status().isOk())
			.andExpect(jsonPath("$.enabled").value(false))
			.andExpect(jsonPath("$.displayTitle").doesNotExist())
			.andExpect(jsonPath("$.achievements", hasSize(0)));
		assertThat(displayTitle(access)).isNull();
		assertThat(achieved()).containsExactly("ATTEND_DAYS:1"); // 체크인은 판정하지 않음

		doReturn(true).when(config).questEnabled();
		assertThat(displayTitle(access)).isEqualTo("단골 손님");
		achievements(access).andExpect(jsonPath("$.enabled").value(true));
		assertThat(achieved()).containsExactly("ATTEND_DAYS:1", "CHECKIN_DAYS:1"); // 켠 뒤 조회 때 지난 체크인도 셈
	}

	@Test
	void 업적_수정은_트리거가_막는다() throws Exception {
		String access = onboardedUser(E);
		checkin(access, "아침 러닝", 30).andExpect(status().isCreated());
		org.assertj.core.api.Assertions.assertThatThrownBy(() -> jdbc.update(
				"update quest.user_achievement set achieved_at = now() - interval '1 day' where user_id = ?", userIdOf(E)))
			.hasMessageContaining("cannot change");
	}
}
