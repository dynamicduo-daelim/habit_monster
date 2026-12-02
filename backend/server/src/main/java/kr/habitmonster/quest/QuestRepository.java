package kr.habitmonster.quest;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/** {@code quest.quest_def} · {@code quest.user_quest} · {@code quest.user_quest_target} · {@code quest.user_month}만 읽고 쓴다 (모듈 = 스키마). */
@Repository
class QuestRepository {

	/** 조회용 한 줄 (마스터의 제목 · 순서를 붙여서). */
	record QuestRow(long id, String questCode, String title, int progress, int target, int rewardGold, String status,
			Long targetUserMonsterId, String targetCategoryCode) {
	}

	/** 진행을 올린 결과. */
	record Advanced(long id, int progress, int target) {
	}

	private final JdbcClient db;

	QuestRepository(JdbcClient db) {
		this.db = db;
	}

	/**
	 * 그 기간의 퀘스트 행을 만든다 (이미 있으면 그대로). 목표 · 보상은 지금 마스터 값으로 고정된다.
	 * 동시에 두 요청이 만들어도 유니크 키 {@code (user_id, period_start, quest_code)}가 한 행만 남긴다.
	 *
	 * @return 이번에 새로 만든 행 수 — 0보다 크면 "그날(그 주) 처음 만든 트랜잭션"이다 (깜짝 퀘스트는 이때만 굴린다, D-84)
	 */
	int createMissing(long userId, LocalDate periodStart, String kind) {
		return db.sql("""
			insert into quest.user_quest (user_id, period_start, quest_code, target, reward_gold)
			select ?, ?, d.code, d.target_count, d.reward_gold
			  from quest.quest_def d
			 where d.kind = ? and d.is_active
			on conflict (user_id, period_start, quest_code) do nothing""")
			.params(userId, periodStart, kind).update();
	}

	// ---------- 깜짝 퀘스트 (v1.16, D-105) ----------
	/** 켜진 깜짝 퀘스트 코드 — 순서대로 (등장 후보 목록의 바탕). */
	List<String> surpriseCodes() {
		return db.sql("select code from quest.quest_def where kind = 'SURPRISE' and is_active order by sort_order")
			.query(String.class).list();
	}

	/** 켜진 조건 깜짝 퀘스트 코드 — 순서대로 (v1.17, D-107). 끄면(is_active false) 후보에서 빠진다. */
	List<String> conditionalCodes() {
		return db.sql("select code from quest.quest_def where kind = 'CONDITIONAL' and is_active order by sort_order")
			.query(String.class).list();
	}

	/**
	 * 오늘의 깜짝 퀘스트 한 줄을 만든다 (목표 · 보상은 지금 마스터 값으로 고정). 이미 있으면 그대로.
	 * 대상 지정 조건 깜짝이면 대상 몬스터 · 카테고리도 적는다 (아니면 null).
	 */
	void createOne(long userId, LocalDate day, String questCode, Long targetMonsterId, String targetCategory) {
		db.sql("""
			insert into quest.user_quest (user_id, period_start, quest_code, target, reward_gold,
			                              target_user_monster_id, target_category_code)
			select ?, ?, d.code, d.target_count, d.reward_gold, ?, ? from quest.quest_def d where d.code = ? and d.is_active
			on conflict (user_id, period_start, quest_code) do nothing""")
			.params(userId, day, targetMonsterId, targetCategory, questCode).update();
	}

	/** 오늘의 깜짝 · 조건 깜짝 줄 (하루 최대 1개). */
	List<QuestRow> surpriseRows(long userId, LocalDate day) {
		return db.sql("""
			select q.id, q.quest_code, d.title, q.progress, q.target, q.reward_gold, q.status,
			       q.target_user_monster_id, q.target_category_code
			  from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			 where q.user_id = ? and q.period_start = ? and d.kind in ('SURPRISE','CONDITIONAL')
			 order by d.sort_order""")
			.params(userId, day).query(QuestRow.class).list();
	}

	/**
	 * 진행 +1 — 대상이 있으면 그 몬스터 · 카테고리에 한 것만. {@code monsterId} · {@code category}가 null이면 그 조건은 안 본다
	 * (일반 깜짝은 둘 다 null).
	 */
	Optional<Advanced> advanceOn(long userId, LocalDate day, String questCode, Long monsterId, String category) {
		return db.sql("""
			update quest.user_quest set progress = progress + 1
			 where user_id = ? and period_start = ? and quest_code = ? and status = 'IN_PROGRESS' and progress < target
			   and (cast(? as bigint) is null or target_user_monster_id = ?)
			   and (cast(? as text) is null or target_category_code = ?)
			returning id, progress, target""")
			.params(userId, day, questCode, monsterId, monsterId, category, category).query(Advanced.class).optional();
	}

	/** 그날 진행 중인 그 퀘스트의 대상 카테고리 (없으면 비어 있다). */
	Optional<String> openCategory(long userId, LocalDate day, String questCode) {
		return db.sql("""
			select target_category_code from quest.user_quest
			 where user_id = ? and period_start = ? and quest_code = ? and status = 'IN_PROGRESS'
			   and target_category_code is not null""")
			.params(userId, day, questCode).query(String.class).optional();
	}

	/** 그날 아직 진행 중인 그 퀘스트의 줄 id — 없으면(오늘 안 나왔거나 이미 완료) 비어 있다. */
	Optional<Long> openId(long userId, LocalDate day, String questCode) {
		return db.sql("""
			select id from quest.user_quest where user_id = ? and period_start = ? and quest_code = ? and status = 'IN_PROGRESS'""")
			.params(userId, day, questCode).query(Long.class).optional();
	}

	/** 센 몬스터를 적는다 — 같은 몬스터는 한 번만 (기본 키). */
	void addTarget(long userQuestId, long userMonsterId) {
		db.sql("insert into quest.user_quest_target (user_quest_id, user_monster_id) values (?, ?) on conflict do nothing")
			.params(userQuestId, userMonsterId).update();
	}

	int targetCount(long userQuestId) {
		return db.sql("select count(*) from quest.user_quest_target where user_quest_id = ?").param(userQuestId)
			.query(Integer.class).single();
	}

	List<QuestRow> quests(long userId, LocalDate periodStart, String kind) {
		return db.sql("""
			select q.id, q.quest_code, d.title, q.progress, q.target, q.reward_gold, q.status,
			       q.target_user_monster_id, q.target_category_code
			  from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			 where q.user_id = ? and q.period_start = ? and d.kind = ?
			 order by d.sort_order""")
			.params(userId, periodStart, kind).query(QuestRow.class).list();
	}

	/** 진행 +1 (목표까지만, 진행 중인 것만). 이미 끝났거나 목표에 닿았으면 비어 있다. */
	Optional<Advanced> advance(long userId, LocalDate periodStart, String questCode) {
		return db.sql("""
			update quest.user_quest set progress = progress + 1
			 where user_id = ? and period_start = ? and quest_code = ? and status = 'IN_PROGRESS' and progress < target
			returning id, progress, target""")
			.params(userId, periodStart, questCode).query(Advanced.class).optional();
	}

	/**
	 * 진행도를 계산값으로 맞춘다 (주간 — 기록에서 계산). {@code GREATEST}라 내려가지 않고, 목표에서 멈춘다.
	 * 진행 중인 행만 — 이미 끝났으면 비어 있다.
	 */
	Optional<Advanced> raise(long userId, LocalDate periodStart, String questCode, int value) {
		return db.sql("""
			update quest.user_quest set progress = greatest(progress, least(?, target))
			 where user_id = ? and period_start = ? and quest_code = ? and status = 'IN_PROGRESS'
			returning id, progress, target""")
			.params(value, userId, periodStart, questCode).query(Advanced.class).optional();
	}

	/** 완료한 퀘스트의 보상(만들 때 고정한 값)과 제목 — 선물 한 줄이 된다. */
	record Completed(int rewardGold, String title, Long targetUserMonsterId) {
	}

	/**
	 * 목표에 닿은 행을 완료로 바꾼다 — 조건부 UPDATE라 한 번만 성공한다. 바꿨으면 그 행의 보상 · 제목,
	 * 이미 완료였으면 비어 있다.
	 */
	Optional<Completed> complete(long userQuestId) {
		return db.sql("""
			update quest.user_quest q set status = 'DONE', completed_at = now()
			  from quest.quest_def d
			 where d.code = q.quest_code and q.id = ? and q.status = 'IN_PROGRESS' and q.progress >= q.target
			returning q.reward_gold, d.title, q.target_user_monster_id""")
			.param(userQuestId).query(Completed.class).optional();
	}

	// ---------- 월간 배지 (v1.14, D-96) ----------
	/** 이번 달 한 줄 ({@code quest.user_month}). */
	record MonthRow(long id, LocalDate monthStart, int completedCount, boolean badgeEarned) {
	}

	/** 받은 배지 한 줄 — {@code earnedMs} = 받은 시각(밀리초). */
	record BadgeRow(LocalDate monthStart, long earnedMs) {
	}

	private static final String MONTH_COLUMNS = "id, month_start, completed_count, badge_earned_at is not null as badge_earned";

	/**
	 * 퀘스트 하나를 완료했을 때 그달 수를 센다 — 한 문장이라 두 번 세지 않는다.
	 * <ul>
	 * <li>그달 줄이 없으면 만들면서 시작값 = 1(방금 것) + 그달 이미 완료한 다른 퀘스트 수 — 이 기능 전 완료분도 들어간다.
	 * <b>일일 · 주간만</b> 센다 — 깜짝 퀘스트는 월간 배지에 넣지 않는다 (D-105)</li>
	 * <li>있으면 +1</li>
	 * </ul>
	 * 방금 것을 기록에서 세지 않고 1로 더하는 이유: 완료 시각은 DB 시계, 그달 범위는 업무 날짜라 둘이 어긋나도(테스트의 날짜 흉내 등)
	 * 방금 완료한 것은 반드시 1개로 들어가게.
	 *
	 * @param from 그달 1일 00시 · @param to 다음 달 1일 00시 (업무 시간대)
	 */
	MonthRow countCompletion(long userId, LocalDate monthStart, Instant from, Instant to, long completedQuestId) {
		return db.sql("""
			insert into quest.user_month (user_id, month_start, completed_count)
			select ?, ?, 1 + count(*) from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			 where q.user_id = ? and q.status = 'DONE' and q.id <> ? and q.completed_at >= ? and q.completed_at < ?
			   and d.kind in ('DAILY','WEEKLY')
			on conflict (user_id, month_start) do update set completed_count = quest.user_month.completed_count + 1
			returning\s""" + MONTH_COLUMNS) // \s: 텍스트 블록은 줄 끝 공백을 지운다 ("returningid"가 됐었다)
			.params(userId, monthStart, userId, completedQuestId, Timestamp.from(from), Timestamp.from(to))
			.query(MonthRow.class).single();
	}

	/** 조회 때: 그달 줄이 없으면 그달 이미 완료한 수로 만든다 (+1 없음). 있으면 그대로. 그 줄을 돌려준다. */
	MonthRow ensureMonth(long userId, LocalDate monthStart, Instant from, Instant to) {
		db.sql("""
			insert into quest.user_month (user_id, month_start, completed_count)
			select ?, ?, count(*) from quest.user_quest q join quest.quest_def d on d.code = q.quest_code
			 where q.user_id = ? and q.status = 'DONE' and q.completed_at >= ? and q.completed_at < ?
			   and d.kind in ('DAILY','WEEKLY')
			on conflict (user_id, month_start) do nothing""")
			.params(userId, monthStart, userId, Timestamp.from(from), Timestamp.from(to)).update();
		return db.sql("select " + MONTH_COLUMNS + " from quest.user_month where user_id = ? and month_start = ?")
			.params(userId, monthStart).query(MonthRow.class).single();
	}

	/** 목표에 닿았으면 배지 시각을 채운다 — 조건부라 한 번만 성공. 성공하면 그 줄 id (= 볼 선물의 출처 번호). */
	Optional<Long> earnBadge(long monthId, int target) {
		return db.sql("""
			update quest.user_month set badge_earned_at = now()
			 where id = ? and badge_earned_at is null and completed_count >= ? returning id""")
			.params(monthId, target).query(Long.class).optional();
	}

	/** 받은 배지만, 최신 달부터. */
	List<BadgeRow> badges(long userId) {
		return db.sql("""
			select month_start, (extract(epoch from badge_earned_at) * 1000)::bigint as earned_ms from quest.user_month
			 where user_id = ? and badge_earned_at is not null order by month_start desc""")
			.param(userId).query(BadgeRow.class).list();
	}
}
