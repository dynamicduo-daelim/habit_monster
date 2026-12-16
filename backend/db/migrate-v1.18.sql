-- 이미 만든 DB(스키마 · 시드 v1.17)를 v1.18로 올린다 — 로컬 Docker DB · Supabase에 한 번 실행 (두 번 실행해도 안전)
-- 새로 만드는 DB는 docs/데이터베이스/schema.sql · seed.sql만 적용하면 된다 (이 파일 불필요). 설명: backend/db/README.md v1.18
-- v1.18 = API 명세 v15: 업적 나머지 (D-108). 업적 마스터에 히든 칸 · 복귀 기록 표 · 업적 19종 · 단계 28개 · 설정 2개를 더한다
--         기존 사용자 데이터는 바꾸지 않는다. 새 업적은 서버가 처음 판정할 때 지난 기록으로 한꺼번에 받게 한다 (골드 없음 — 칭호만). 한 트랜잭션으로 실행.
-- 실행 전 확인: quest.achievement_def에 is_hidden 칸이 아직 없는지, quest.comeback_log가 없는지 (있으면 이 SQL은 그대로 둔다).
-- 순서: 이 SQL 먼저 → 그다음 서버 배포 (새 서버는 quest_comeback_* 설정 키 2개가 없으면 뜨지 않는다)
BEGIN;

ALTER TABLE quest.achievement_def ADD COLUMN IF NOT EXISTS is_hidden BOOLEAN NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS quest.comeback_log (
  id           BIGINT       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id      BIGINT       NOT NULL REFERENCES identity.users(id),
  returned_on  DATE         NOT NULL,
  away_days    SMALLINT     NOT NULL CHECK (away_days >= 1),
  created_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT uq_comeback_day UNIQUE (user_id, returned_on)
);

-- 권한: 실행 역할이 다를 수 있으니 직접 준다 (v1.14 ~ v1.17과 같은 이유). app_core 역할이 없는 DB(예: Supabase 기본)면 건너뜀
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_core') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON quest.comeback_log TO app_core;
  END IF;
END $$;

-- 설정 2개 (seed.sql v1.18과 같음)
INSERT INTO config.balance_config (key, value, description) VALUES
 ('quest_comeback_absent_days',    '7'::jsonb,  '돌아온 모험가: 마지막 출석 뒤 접속하지 않은 날이 이 일수 이상 (마지막 출석일과 오늘 사이 날 수 − 1, v1.18, D-108)'),
 ('quest_comeback_cooldown_days',  '30'::jsonb, '돌아온 모험가: 지난 복귀 보상으로부터 이 일수가 지나야 다시 (v1.18, D-108)')
ON CONFLICT (key) DO NOTHING;

-- 업적 19종 · 단계 28개 (seed.sql v1.18과 같음) — 칭호 이름 · 기준값 [가정]
INSERT INTO quest.achievement_def (code, name, sort_order, is_hidden) VALUES
 ('PERIOD_D7', '일주일 기간 완주', 11, false),
 ('PERIOD_D30', '한 달 기간 완주', 12, false),
 ('PERIOD_D100', '백 일 기간 완주', 13, false),
 ('FIRST_EXTEND', '첫 연장', 14, false),
 ('HABITS_FIVE', '습관 5개 동시 진행', 15, false),
 ('CATEGORY_LEVEL', '카테고리 레벨', 16, false),
 ('CATEGORIES_OPEN', '카테고리 전부 열기', 17, false),
 ('BEST_FRIEND', '절친 (호감도 최대)', 18, false),
 ('COOKIE_COUNT', '간식 누적', 19, false),
 ('EVOLVE_FIRST', '첫 진화', 20, false),
 ('EVOLVE_FINAL', '최종 진화', 21, false),
 ('TALK_COUNT', '말 걸기 누적', 22, false),
 ('DEX_CATEGORY_DONE', '카테고리 도감 완성', 23, false),
 ('EXPLORE_COUNT', '탐색 누적', 24, false),
 ('EXPLORE_MISS', '풀숲 단골', 25, false),
 ('CAPTURE_ESCAPED', '아쉬운 이별', 26, false),
 ('COMEBACK', '돌아온 모험가', 27, false),
 ('HIDDEN_FRIENDS', '몬스터 친구들', 28, true),
 ('HIDDEN_PET_MASTER', '쓰다듬기 장인', 29, true)
ON CONFLICT (code) DO NOTHING;
INSERT INTO quest.achievement_stage (achievement_code, stage, threshold, title, reward_gold) VALUES
 ('PERIOD_D7', 1, 1, '일주일의 약속', 0),
 ('PERIOD_D30', 1, 1, '한 달의 약속', 0),
 ('PERIOD_D100', 1, 1, '백 일의 약속', 0),
 ('FIRST_EXTEND', 1, 1, '다시 한 번', 0),
 ('HABITS_FIVE', 1, 5, '다재다능', 0),
 ('CATEGORY_LEVEL', 1, 10, '카테고리 숙련자', 0),
 ('CATEGORY_LEVEL', 2, 20, '카테고리 달인', 0),
 ('CATEGORIES_OPEN', 1, 6, '모든 땅의 개척자', 0),
 ('BEST_FRIEND', 1, 1, '절친이 생겼어요', 0),
 ('BEST_FRIEND', 2, 3, '절친 셋', 0),
 ('BEST_FRIEND', 3, 5, '절친 부대', 0),
 ('COOKIE_COUNT', 1, 10, '간식 담당', 0),
 ('COOKIE_COUNT', 2, 50, '간식 장인', 0),
 ('EVOLVE_FIRST', 1, 1, '첫 진화', 0),
 ('EVOLVE_FINAL', 1, 1, '최종 진화', 0),
 ('TALK_COUNT', 1, 10, '말동무', 0),
 ('TALK_COUNT', 2, 50, '이야기꾼', 0),
 ('TALK_COUNT', 3, 200, '대화의 달인', 0),
 ('DEX_CATEGORY_DONE', 1, 1, '한 분야 정복', 0),
 ('DEX_CATEGORY_DONE', 2, 3, '세 분야 정복', 0),
 ('DEX_CATEGORY_DONE', 3, 6, '전 분야 정복', 0),
 ('EXPLORE_COUNT', 1, 50, '탐험가 견습', 0),
 ('EXPLORE_COUNT', 2, 200, '노련한 탐험가', 0),
 ('EXPLORE_MISS', 1, 10, '풀숲 단골', 0),
 ('CAPTURE_ESCAPED', 1, 1, '아쉬운 이별', 0),
 ('COMEBACK', 1, 1, '돌아온 모험가', 0),
 ('HIDDEN_FRIENDS', 1, 5, '몬스터 친구들', 0),
 ('HIDDEN_PET_MASTER', 1, 5, '쓰다듬기 장인', 0)
ON CONFLICT (achievement_code, stage) DO NOTHING;

-- 확인 (Supabase SQL 편집기는 마지막 결과 하나만 보여 준다 → 한 줄로 모음)
SELECT
  (SELECT count(*) FROM information_schema.columns WHERE table_schema = 'quest' AND table_name = 'achievement_def'
     AND column_name = 'is_hidden')                                                   AS hidden_col,    -- 1
  (SELECT count(*) FROM information_schema.tables WHERE table_schema = 'quest'
     AND table_name = 'comeback_log')                                                 AS new_table,     -- 1
  (SELECT count(*) FROM quest.achievement_def WHERE is_active)                        AS defs,          -- 29
  (SELECT count(*) FROM quest.achievement_stage)                                      AS stages,        -- 56
  (SELECT count(*) FROM quest.achievement_def WHERE is_hidden)                        AS hidden_defs,   -- 2
  (SELECT count(*) FROM config.balance_config WHERE key LIKE 'quest_comeback_%')      AS config_keys;   -- 2

COMMIT;
