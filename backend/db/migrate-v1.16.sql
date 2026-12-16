-- 이미 만든 DB(스키마 · 시드 v1.15)를 v1.16으로 올린다 — 로컬 Docker DB · Supabase에 한 번 실행 (두 번 실행해도 안전)
-- 새로 만드는 DB는 docs/데이터베이스/schema.sql · seed.sql만 적용하면 된다 (이 파일 불필요). 설명: backend/db/README.md v1.16
-- v1.16 = API 명세 v13: 쿠키(간식) + 깜짝 퀘스트 (D-105 · D-106). 상점에 쿠키 · 교감 종류 FEED · 센 몬스터 표 · 깜짝 퀘스트 10개 ·
--         원장 사유 · 선물 출처 QUEST_SURPRISE · 설정 2개를 더한다 — 기존 사용자 데이터는 바꾸지 않는다. 한 트랜잭션으로 실행.
-- 실행 전 확인: 제약 이름이 affection_action_action_type_check 인지 (v1.10과 같은 이유 — 이름이 다르면 옛 CHECK가 남아 FEED를 계속 막는다),
--               shop.shop_item에 COOKIE가 이미 있지 않은지 (있으면 이 SQL은 그 줄을 건드리지 않는다).
-- 순서: 이 SQL 먼저 → 그다음 서버 배포 (새 서버는 affection_feed_gain · quest_surprise_chance 키가 없으면 뜨지 않는다)
BEGIN;

-- 쿠키 (상점 순서: 물약 1~3 → 쿠키 4 → 성실볼 5)
INSERT INTO shop.item_effect (code, description) VALUES ('AFFECTION','몬스터 호감도')
ON CONFLICT (code) DO NOTHING;
INSERT INTO shop.shop_item (code, name, short_name, price, effect_type, effect_value, sort_order)
VALUES ('COOKIE','쿠키','쿠키',10,'AFFECTION',2,4)
ON CONFLICT (code) DO NOTHING;
UPDATE shop.shop_item SET sort_order = 5 WHERE code = 'BALL' AND sort_order = 4;   -- 이미 5면 건드리지 않음 (두 번째 실행)

-- 교감 종류 FEED (하루 1회는 기존 기본 키 (몬스터, 날짜, 행동))
ALTER TABLE monster.affection_action DROP CONSTRAINT IF EXISTS affection_action_action_type_check;
ALTER TABLE monster.affection_action ADD  CONSTRAINT affection_action_action_type_check
  CHECK (action_type IN ('PET','PLAY','DRAG','FEED'));

-- 깜짝 퀘스트가 센 몬스터 (서로 다른 몬스터 N마리 — 말 걸기)
CREATE TABLE IF NOT EXISTS quest.user_quest_target (
  user_quest_id    BIGINT  NOT NULL REFERENCES quest.user_quest(id),
  user_monster_id  BIGINT  NOT NULL,
  PRIMARY KEY (user_quest_id, user_monster_id)
);

-- 권한: 실행 역할이 다를 수 있으니 직접 준다 (v1.14 · v1.15와 같은 이유). app_core 역할이 없는 DB(예: Supabase 기본)면 건너뜀
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_core') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON quest.user_quest_target TO app_core;
  END IF;
END $$;

-- 원장 사유 · 선물 출처
INSERT INTO wallet.ledger_reason (code, direction, description)
VALUES ('QUEST_SURPRISE','CREDIT','깜짝 퀘스트 골드')
ON CONFLICT (code, direction) DO NOTHING;
INSERT INTO gift.gift_source (code, description)
VALUES ('QUEST_SURPRISE','깜짝 퀘스트 골드')
ON CONFLICT (code) DO NOTHING;

-- 설정 (seed.sql v1.16과 같음)
INSERT INTO config.balance_config (key, value, description) VALUES
 ('affection_feed_gain',   '2'::jsonb,   '쿠키(간식) 주기 (몬스터마다 하루 1개, D-79 · D-106) (v1.16)'),
 ('quest_surprise_chance', '0.5'::jsonb, '깜짝 퀘스트 하루 등장 확률 [가정] — 하루 최대 1개 · 주 상한 없음 (v1.16, D-105)')
ON CONFLICT (key) DO NOTHING;

-- 깜짝 퀘스트 10개 (seed.sql v1.16과 같음) — 이름 [가정]
INSERT INTO quest.quest_def (code, kind, title, target_count, reward_gold, sort_order) VALUES
 ('SURPRISE_PET_TWO',    'SURPRISE','오늘은 둘이서',   2, 3, 21),
 ('SURPRISE_COOKIE',     'SURPRISE','한 입만',         1, 3, 22),
 ('SURPRISE_EXPLORE',    'SURPRISE','풀숲의 부름',     1, 3, 23),
 ('SURPRISE_MOVE',       'SURPRISE','이사 가는 날',    1, 3, 24),
 ('SURPRISE_PARTNER',    'SURPRISE','새 단짝',         1, 3, 25),
 ('SURPRISE_BUY_POTION', 'SURPRISE','장바구니 구경',   1, 3, 26),
 ('SURPRISE_TALK_THREE', 'SURPRISE','수다 떨기',       3, 3, 27),
 ('SURPRISE_PLAY',       'SURPRISE','놀이 시간',       1, 3, 28),
 ('SURPRISE_DRAG_TWO',   'SURPRISE','번쩍 들어올리기', 2, 3, 29),
 ('SURPRISE_DEX_VIEW',   'SURPRISE','도감 산책',       1, 3, 30)
ON CONFLICT (code) DO NOTHING;

-- 확인 (Supabase SQL 편집기는 마지막 결과 하나만 보여 준다 → 한 줄로 모음)
SELECT
  (SELECT count(*) FROM shop.shop_item WHERE code = 'COOKIE' AND price = 10 AND effect_type = 'AFFECTION') AS cookie,          -- 1
  (SELECT sort_order FROM shop.shop_item WHERE code = 'BALL')                                              AS ball_order,      -- 5
  (SELECT count(*) FROM pg_constraint WHERE conname = 'affection_action_action_type_check'
     AND pg_get_constraintdef(oid) LIKE '%FEED%')                                                          AS feed_check,      -- 1
  (SELECT count(*) FROM quest.quest_def WHERE kind = 'SURPRISE')                                           AS surprise_defs,   -- 10
  (SELECT count(*) FROM config.balance_config WHERE key IN ('affection_feed_gain','quest_surprise_chance')) AS config_keys,     -- 2
  (SELECT count(*) FROM wallet.ledger_reason WHERE code = 'QUEST_SURPRISE')                                AS ledger_reason,   -- 1
  (SELECT count(*) FROM gift.gift_source WHERE code = 'QUEST_SURPRISE')                                    AS gift_source,     -- 1
  (SELECT count(*) FROM quest.user_quest_target)                                                           AS target_rows;     -- 0 (처음 실행)

COMMIT;
