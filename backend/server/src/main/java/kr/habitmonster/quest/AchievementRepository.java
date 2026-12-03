package kr.habitmonster.quest;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/**
 * 업적 (v1.15, D-102) — {@code quest.achievement_def} · {@code quest.achievement_stage} · {@code quest.user_achievement},
 * 그리고 업적 값으로 쓰는 퀘스트 기록({@code user_quest} · {@code user_month})만 읽고 쓴다 (모듈 = 스키마).
 */
@Repository
class AchievementRepository {

	/** 단계 한 줄 (업적 이름을 붙여서). */
	record StageRow(String code, String name, boolean hidden, int stage, int threshold, String title, int rewardGold) {
	}

	/** 받은 단계 — {@code achievedMs} = 받은 시각(밀리초). */
	record AchievedRow(String code, int stage, long achievedMs) {
	}

	private final JdbcClient db;

	AchievementRepository(JdbcClient db) {
		this.db = db;
	}

	/** 켜진 업적의 단계 전부 — 업적 순서, 단계는 낮은 것부터. */
	List<StageRow> stages() {
		return db.sql("""
			select d.code, d.name, d.is_hidden as hidden, s.stage, s.threshold, s.title, s.reward_gold
			  from quest.achievement_def d join quest.achievement_stage s on s.achievement_code = d.code
			 where d.is_active order by d.sort_order, s.stage""")
			.query(StageRow.class).list();
	}

	List<AchievedRow> achieved(long userId) {
		return db.sql("""
			select achievement_code as code, stage, (extract(epoch from achieved_at) * 1000)::bigint as achieved_ms
			  from quest.user_achievement where user_id = ?""")
			.param(userId).query(AchievedRow.class).list();
	}

	/** 단계를 받는다 — 유니크 키라 한 번만. 이번에 들어갔으면 그 줄 id (= 골드 선물의 출처 번호). */
	Optional<Long> achieve(long userId, String code, int stage) {
		return db.sql("""
			insert into quest.user_achievement (user_id, achievement_code, stage) values (?, ?, ?)
			on conflict (user_id, achievement_code, stage) do nothing returning id""")
			.params(userId, code, stage).query(Long.class).optional();
	}

	/** 표시 칭호 = 받은 시각이 가장 늦은 단계의 칭호 (같으면 나중에 기록된 것). */
	Optional<String> displayTitle(long userId) {
		return db.sql("""
			select s.title from quest.user_achievement a
			  join quest.achievement_stage s on s.achievement_code = a.achievement_code and s.stage = a.stage
			 where a.user_id = ? order by a.achieved_at desc, a.id desc limit 1""")
			.param(userId).query(String.class).optional();
	}

	// ---------- 돌아온 모험가 (v1.18, D-108) ----------
	/** 복귀 기록 수 — 업적 {@code COMEBACK}의 값. */
	int comebackCount(long userId) {
		return db.sql("select count(*) from quest.comeback_log where user_id = ?").param(userId).query(Integer.class).single();
	}

	/** 마지막으로 돌아온 날 (없으면 비어 있음) — 쿨다운 판정. */
	Optional<LocalDate> lastComebackDay(long userId) {
		return db.sql("select returned_on from quest.comeback_log where user_id = ? order by returned_on desc limit 1")
			.param(userId).query(LocalDate.class).optional();
	}

	/** 복귀 기록 한 줄 — 같은 날은 한 번만. 이번에 들어갔으면 그 줄 id (= 물약 선물의 출처 번호). */
	Optional<Long> insertComeback(long userId, LocalDate day, int awayDays) {
		return db.sql("""
			insert into quest.comeback_log (user_id, returned_on, away_days) values (?, ?, ?)
			on conflict (user_id, returned_on) do nothing returning id""")
			.params(userId, day, awayDays).query(Long.class).optional();
	}

	/** 완료한 퀘스트 수 (일일 · 주간만 — 깜짝은 세지 않는다, D-105). */
	int doneQuestCount(long userId) {
		return db.sql("""
			select count(*) from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			 where q.user_id = ? and q.status = 'DONE' and d.kind in ('DAILY','WEEKLY')""")
			.param(userId).query(Integer.class).single();
	}

	/** 받은 월간 배지 수. */
	int badgeCount(long userId) {
		return db.sql("select count(*) from quest.user_month where user_id = ? and badge_earned_at is not null")
			.param(userId).query(Integer.class).single();
	}

	/**
	 * 지난 기간 중 그 종류의 퀘스트가 <b>모두</b> 완료된 기간이 있나 — 지난 기간은 잠금 여부가 남아 있지 않아 전부 완료만 인정한다.
	 *
	 * @param current 이번 기간 시작 (이번 기간은 잠긴 퀘스트를 빼고 따로 판정)
	 */
	boolean anyFullyDoneBefore(long userId, String kind, LocalDate current) {
		return db.sql("""
			select exists (
			  select 1 from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			   where q.user_id = ? and d.kind = ? and q.period_start < ?
			   group by q.period_start having bool_and(q.status = 'DONE'))""")
			.params(userId, kind, current).query(Boolean.class).single();
	}
}
