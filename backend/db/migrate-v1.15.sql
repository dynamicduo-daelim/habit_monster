-- 이미 만든 DB(스키마 · 시드 v1.14)를 v1.15로 올린다 — 로컬 Docker DB · Supabase에 한 번 실행 (두 번 실행해도 안전)
-- 새로 만드는 DB는 docs/데이터베이스/schema.sql · seed.sql만 적용하면 된다 (이 파일 불필요). 설명: backend/db/README.md v1.15
-- v1.15 = API 명세 v12: 업적 · 칭호 1차 (D-102). 테이블 3개 · 트리거 · 원장 사유 · 선물 출처 · 업적 시드만 더한다 — 기존 데이터는 바꾸지 않는다
--         (받은 단계는 새 서버가 판정할 때 지난 기록으로 넣는다). 한 트랜잭션으로 실행.
-- 순서: v1.14(migrate-v1.14.sql)가 먼저 → 이 SQL → 그다음 서버 배포 (새 서버는 업적 테이블이 없으면 판정에서 실패)
BEGIN;

CREATE TABLE IF NOT EXISTS quest.achievement_def (
  code        TEXT         PRIMARY KEY,
  name        VARCHAR(30)  NOT NULL,
  sort_order  SMALLINT     NOT NULL UNIQUE,
  is_active   BOOLEAN      NOT NULL DEFAULT true     -- 지우지 않고 끈다 (원칙 7)
);
CREATE TABLE IF NOT EXISTS quest.achievement_stage (
  achievement_code  TEXT         NOT NULL REFERENCES quest.achievement_def(code),
  stage             SMALLINT     NOT NULL CHECK (stage >= 1),
  threshold         INT          NOT NULL CHECK (threshold >= 1),
  title             VARCHAR(20)  NOT NULL UNIQUE,            -- 칭호는 서로 다르게
  reward_gold       INT          NOT NULL DEFAULT 0 CHECK (reward_gold >= 0),
  PRIMARY KEY (achievement_code, stage)
);
CREATE TABLE IF NOT EXISTS quest.user_achievement (
  id                BIGINT       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id           BIGINT       NOT NULL REFERENCES identity.users(id),
  achievement_code  TEXT         NOT NULL,
  stage             SMALLINT     NOT NULL,
  achieved_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT uq_user_achievement UNIQUE (user_id, achievement_code, stage),   -- 같은 단계는 한 번만
  CONSTRAINT fk_user_achievement_stage FOREIGN KEY (achievement_code, stage)
    REFERENCES quest.achievement_stage (achievement_code, stage)
);
CREATE INDEX IF NOT EXISTS ix_user_achievement_recent ON quest.user_achievement (user_id, achieved_at DESC, id DESC);   -- 표시 칭호

CREATE OR REPLACE FUNCTION quest.forbid_achievement_change() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'user_achievement % cannot change', OLD.id USING ERRCODE = 'check_violation';
END $$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS tg_user_achievement_fixed ON quest.user_achievement;
CREATE TRIGGER tg_user_achievement_fixed BEFORE UPDATE ON quest.user_achievement
  FOR EACH ROW EXECUTE FUNCTION quest.forbid_achievement_change();

-- 권한: 실행 역할이 다를 수 있으니 직접 준다 (v1.14와 같은 이유). app_core 역할이 없는 DB(예: Supabase 기본)면 건너뜀
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_core') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON quest.achievement_def, quest.achievement_stage, quest.user_achievement TO app_core;
    GRANT USAGE ON ALL SEQUENCES IN SCHEMA quest TO app_core;
  END IF;
END $$;

INSERT INTO wallet.ledger_reason (code, direction, description)
VALUES ('QUEST_ACHIEVEMENT','CREDIT','업적 달성 골드')
ON CONFLICT (code, direction) DO NOTHING;
INSERT INTO gift.gift_source (code, description)
VALUES ('QUEST_ACHIEVEMENT','업적 달성 골드')
ON CONFLICT (code) DO NOTHING;

-- 업적 시드 (seed.sql v1.15와 같음) — 칭호 이름 [가정]
INSERT INTO quest.achievement_def (code, name, sort_order) VALUES
 ('CHECKIN_DAYS',   '체크인 누적 일수',  1),
 ('ATTEND_DAYS',    '출석 누적 일수',    2),
 ('PET_COUNT',      '쓰다듬기 누적',     3),
 ('PLAY_COUNT',     '놀아주기 누적',     4),
 ('DRAG_COUNT',     '끌어 옮기기 누적',  5),
 ('DEX_COUNT',      '도감 수집',         6),
 ('QUEST_DONE',     '퀘스트 누적 완료',  7),
 ('MONTHLY_BADGES', '월간 배지 수집',    8),
 ('PERFECT_DAY',    '완벽한 하루',       9),
 ('PERFECT_WEEK',   '완벽한 한 주',     10)
ON CONFLICT (code) DO NOTHING;
INSERT INTO quest.achievement_stage (achievement_code, stage, threshold, title, reward_gold) VALUES
 ('CHECKIN_DAYS',  1,   1, '첫 기록',          0),
 ('CHECKIN_DAYS',  2,   7, '기록하는 모험가', 20),
 ('CHECKIN_DAYS',  3,  30, '꾸준한 기록가',   40),
 ('CHECKIN_DAYS',  4, 100, '기록의 달인',    100),
 ('ATTEND_DAYS',   1,   7, '단골 손님',        0),
 ('ATTEND_DAYS',   2,  30, '필드 지킴이',      0),
 ('ATTEND_DAYS',   3, 100, '필드의 주인',      0),
 ('ATTEND_DAYS',   4, 365, '일 년의 동반자',   0),
 ('PET_COUNT',     1,  10, '다정한 손길',      0),
 ('PET_COUNT',     2,  50, '쓰다듬기 전문가',  0),
 ('PET_COUNT',     3, 200, '쓰다듬기 명인',    0),
 ('PLAY_COUNT',    1,  10, '놀이 친구',        0),
 ('PLAY_COUNT',    2,  50, '놀이 대장',        0),
 ('PLAY_COUNT',    3, 200, '놀이의 달인',      0),
 ('DRAG_COUNT',    1,  20, '필드 정리꾼',      0),
 ('DRAG_COUNT',    2, 100, '필드 설계사',      0),
 ('DEX_COUNT',     1,   5, '새내기 수집가',   20),
 ('DEX_COUNT',     2,  10, '열정 수집가',     30),
 ('DEX_COUNT',     3,  20, '베테랑 수집가',   60),
 ('DEX_COUNT',     4,  28, '도감 마스터',    100),
 ('QUEST_DONE',    1,  50, '퀘스트 해결사',    0),
 ('QUEST_DONE',    2, 200, '퀘스트 마스터',    0),
 ('MONTHLY_BADGES',1,   1, '첫 배지',          0),
 ('MONTHLY_BADGES',2,   3, '배지 수집가',      0),
 ('MONTHLY_BADGES',3,   6, '반년의 성실',      0),
 ('MONTHLY_BADGES',4,  12, '일 년의 성실',     0),
 ('PERFECT_DAY',   1,   1, '완벽한 하루',      0),
 ('PERFECT_WEEK',  1,   1, '완벽한 한 주',     0)
ON CONFLICT (achievement_code, stage) DO NOTHING;

-- 확인 (Supabase SQL 편집기는 마지막 결과 하나만 보여 준다 → 한 줄로 모음)
SELECT
  (SELECT count(*) FROM quest.achievement_def)                                        AS achievements,     -- 10
  (SELECT count(*) FROM quest.achievement_stage)                                      AS stages,           -- 28
  (SELECT sum(reward_gold) FROM quest.achievement_stage)                              AS total_gold,       -- 370
  (SELECT count(*) FROM pg_trigger WHERE tgname = 'tg_user_achievement_fixed')        AS fixed_trigger,    -- 1
  (SELECT count(*) FROM wallet.ledger_reason WHERE code = 'QUEST_ACHIEVEMENT')        AS ledger_reason,    -- 1
  (SELECT count(*) FROM gift.gift_source WHERE code = 'QUEST_ACHIEVEMENT')            AS gift_source,      -- 1
  (SELECT count(*) FROM quest.user_achievement)                                       AS achieved_rows;    -- 0 (처음 실행)

COMMIT;
