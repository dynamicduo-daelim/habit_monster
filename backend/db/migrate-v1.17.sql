-- 이미 만든 DB(스키마 · 시드 v1.16)를 v1.17로 올린다 — 로컬 Docker DB · Supabase에 한 번 실행 (두 번 실행해도 안전)
-- 새로 만드는 DB는 docs/데이터베이스/schema.sql · seed.sql만 적용하면 된다 (이 파일 불필요). 설명: backend/db/README.md v1.17
-- v1.17 = API 명세 v14: 조건 깜짝 퀘스트 (D-107). 퀘스트 줄에 대상 칸 2개 · 파트너 이력 · 말 걸기 날짜 표 ·
--         조건 깜짝 10개 · 임계값 설정 5개를 더한다 — 기존 사용자 데이터는 바꾸지 않는다 (지금 파트너인 몬스터만 파트너 이력에 한 줄씩 넣음). 한 트랜잭션으로 실행.
-- 실행 전 확인: quest.user_quest에 target_user_monster_id 칸이 아직 없는지, quest.quest_def에 kind CONDITIONAL이 없는지 (있으면 이 SQL은 그 줄을 건드리지 않는다).
-- 순서: 이 SQL 먼저 → 그다음 서버 배포 (새 서버는 quest_cond_* 설정 키 5개가 없으면 뜨지 않는다)
BEGIN;

-- 대상 지정 퀘스트 칸 (monster 스키마 id라 FK 없음)
ALTER TABLE quest.user_quest ADD COLUMN IF NOT EXISTS target_user_monster_id BIGINT NULL;
ALTER TABLE quest.user_quest ADD COLUMN IF NOT EXISTS target_category_code   TEXT   NULL;

-- 파트너가 된 적 있는 몬스터 · 말 걸기 날짜
CREATE TABLE IF NOT EXISTS monster.partner_log (
  user_monster_id   BIGINT       PRIMARY KEY REFERENCES monster.user_monster(id),
  first_partner_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS monster.talk_log (
  user_monster_id  BIGINT  NOT NULL REFERENCES monster.user_monster(id),
  talk_date        DATE    NOT NULL,
  PRIMARY KEY (user_monster_id, talk_date)
);

-- 지금 파트너인 몬스터는 "써 본" 몬스터로 (두 번 실행해도 안전)
INSERT INTO monster.partner_log (user_monster_id)
SELECT id FROM monster.user_monster WHERE is_partner
ON CONFLICT (user_monster_id) DO NOTHING;

-- 권한: 실행 역할이 다를 수 있으니 직접 준다 (v1.14 ~ v1.16과 같은 이유). app_core 역할이 없는 DB(예: Supabase 기본)면 건너뜀
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_core') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON monster.partner_log, monster.talk_log TO app_core;
  END IF;
END $$;

-- 설정 5개 (seed.sql v1.17과 같음)
INSERT INTO config.balance_config (key, value, description) VALUES
 ('quest_cond_lonely_days',        '3'::jsonb,   '조건 깜짝 "외로운": 쓰다듬기를 이 일수 이상 못 받은 몬스터 (v1.17, D-107)'),
 ('quest_cond_partner_quiet_days', '3'::jsonb,   '조건 깜짝 "파트너의 한마디": 파트너가 이 일수 이상 말 걸기를 못 받음 (v1.17, D-107)'),
 ('quest_cond_gold',               '300'::jsonb, '조건 깜짝 "지갑이 무거워요": 보유 골드가 이 값 이상 (v1.17, D-107)'),
 ('quest_cond_field_below',        '5'::jsonb,   '조건 깜짝 "빈자리가 쓸쓸해요": 필드 몬스터가 이 수 미만 (v1.17, D-107)'),
 ('quest_cond_family_size',        '3'::jsonb,   '조건 깜짝 "한 가족 사진": 같은 카테고리 몬스터가 필드에 이 수 이상 (v1.17, D-107)')
ON CONFLICT (key) DO NOTHING;

-- 조건 깜짝 퀘스트 10개 (seed.sql v1.17과 같음) — 이름 [가정], {name}은 서버가 몬스터 이름으로 바꿈
INSERT INTO quest.quest_def (code, kind, title, target_count, reward_gold, sort_order) VALUES
 ('COND_LONELY',        'CONDITIONAL','외로운 {name}',        1, 3, 31),
 ('COND_GLOOMY',        'CONDITIONAL','시무룩한 {name}',      1, 3, 32),
 ('COND_ONE_STEP',      'CONDITIONAL','{name}, 한 걸음만 더', 1, 3, 33),
 ('COND_HEAVY_WALLET',  'CONDITIONAL','지갑이 무거워요',      1, 3, 34),
 ('COND_EMPTY_SPOT',    'CONDITIONAL','빈자리가 쓸쓸해요',    1, 3, 35),
 ('COND_PARTNER_TODAY', 'CONDITIONAL','오늘의 파트너',        1, 3, 36),
 ('COND_UNKNOWN_SHADOW','CONDITIONAL','미지의 그림자',        1, 3, 37),
 ('COND_PARTNER_WORD',  'CONDITIONAL','{name}의 한마디',      1, 3, 38),
 ('COND_FAMILY',        'CONDITIONAL','한 가족 사진',         3, 3, 39),
 ('COND_UNLOCK',        'CONDITIONAL','새 땅을 열어요',       1, 3, 40)
ON CONFLICT (code) DO NOTHING;

-- 확인 (Supabase SQL 편집기는 마지막 결과 하나만 보여 준다 → 한 줄로 모음)
SELECT
  (SELECT count(*) FROM information_schema.columns WHERE table_schema = 'quest' AND table_name = 'user_quest'
     AND column_name IN ('target_user_monster_id','target_category_code'))                                AS target_cols,    -- 2
  (SELECT count(*) FROM information_schema.tables WHERE table_schema = 'monster'
     AND table_name IN ('partner_log','talk_log'))                                                        AS new_tables,     -- 2
  (SELECT count(*) FROM quest.quest_def WHERE kind = 'CONDITIONAL')                                       AS cond_defs,      -- 10
  (SELECT count(*) FROM config.balance_config WHERE key LIKE 'quest_cond_%')                              AS config_keys,    -- 5
  (SELECT count(*) FROM monster.partner_log)
    - (SELECT count(*) FROM monster.user_monster WHERE is_partner)                                        AS partner_gap;    -- 0 (파트너마다 이력 한 줄)

COMMIT;
