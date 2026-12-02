-- 테스트 DB에만 더하는 설정 (공식 seed.sql 다음에 적용 — PostgresTest).
-- 깜짝 퀘스트 하루 등장 확률 0.5(시드)를 0으로: 퀘스트와 상관없는 테스트(체크인 · 탐색 · 선물 …)가 "오늘 깜짝이 떴나"에 따라
-- 흔들리지 않게, 그리고 탐색 테스트가 순서대로 정해 둔 주사위 값을 깜짝 판정이 가져가지 않게 한다 (확률이 0이면 굴리지 않는다).
-- 깜짝 퀘스트를 시험하는 테스트(SurpriseApiTest)는 BalanceConfig를 스파이로 0.5를 돌려주고 주사위를 고정한다.
UPDATE config.balance_config SET value = '0'::jsonb WHERE key = 'quest_surprise_chance';
