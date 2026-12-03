# 습관 몬스터 API 명세

Dec 3, 2026 · @윤서 · v15 (v6 ~ v15 개정분은 Claude가 작성, 윤서 요청 11-02 · 11-25 · 11-26 · 11-29 · 12-02 · 12-03 · 결정 D-62 · D-86 · D-87 · D-88 · D-89 · D-96 · D-102 · D-105 · D-106 · D-107 · D-108)

API 목록 문서의 요청을 HTTP 메서드, 경로, 요청·응답 필드로 풀어 쓴 명세입니다. 필드 이름과 값은 schema.sql v1.18 기준이며, 이번 변경으로 DB·시드에 반영해야 할 것은 맨 끝에 모았습니다. 검토 후 보류한 항목은 별도 문서 「API 명세 보류 항목」에 정리했습니다.

## 변경 요약 (v1 → v15)

**v15 (Dec 3, 2026) — 업적 나머지** (결정 D-108, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-6, 제안서 `docs/제안/2026-12-03-업적-나머지.md`, 퀘스트 8단계)
- **`GET /achievements`가 10종 → 29종** (12장): 습관 7종(기간 완주 D7 · D30 · D100, 첫 연장, 습관 5개 동시, 카테고리 레벨, 카테고리 전부 열기) · 교감 5종(절친 · 간식 · 첫 진화 · 최종 진화 · 말 걸기) · 탐색 4종(카테고리 도감 완성 · 탐색 누적 · 풀숲 단골 · 아쉬운 이별) · 복귀 1종 · 히든 2종. 새 업적은 **골드 없이 칭호만** (집중 · 목표 · 경제 업적은 이번에 제외)
- **업적 한 줄에 `hidden` 칸** 추가: 히든 업적(몬스터 친구들 · 쓰다듬기 장인)은 **아직 못 받았으면 목록에서 빠지고**, 받으면 `hidden: true`로 나타납니다. 그 밖의 칸은 그대로
- **복귀 「돌아온 모험가」**: 그날 **첫 출석**(`POST /me/attendance`, 앱을 열 때)에서 마지막 출석 뒤 접속하지 않은 날이 7일 이상이고 지난 복귀 보상으로부터 30일이 지났으면, 칭호(처음 한 번)와 **하급 물약 1개(복귀할 때마다, 선물함)**. 응답이 바뀌지는 않고 `GET /gifts`에 선물이 생깁니다
- 새 엔드포인트 없음 (53개 그대로)
- DB: 스키마 v1.18(`quest.achievement_def.is_hidden`, `quest.comeback_log`) · 시드 v1.18(업적 19종 · 단계 28개, 설정 `quest_comeback_absent_days` 7 · `quest_comeback_cooldown_days` 30)


**v14 (Dec 2, 2026) — 조건 깜짝 퀘스트** (결정 D-107, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-5, 제안서 `docs/제안/2026-12-02-조건깜짝퀘스트.md`, 퀘스트 7단계)
- **`GET /quests`의 `surprise`에 `targetMonster` 칸** (10장): 대상 몬스터가 있는 조건 깜짝이면 `{monsterId, name}`, 아니면 `null` (`target`은 이미 목표 횟수라 이름을 `targetMonster`로). 제목에 몬스터 이름이 들어갑니다 (예: "외로운 불토끼"). 새 필드는 이것 하나 — 응답 모양은 v13 그대로
- **조건 깜짝 10종이 같은 후보 풀에 들어감**: 주사위는 여전히 하루 한 번(50%), 후보 = 지금 할 수 있는 일반 깜짝 + **지금 조건이 맞는 조건 깜짝**. 하루 최대 1개 · 3G · 선물 `QUEST_SURPRISE` · 월간 배지 · 업적에는 안 셈 (D-105와 같음)
- `GET /monsters/{id}/line`(말 걸기)이 날짜를 기록하고, `PUT /me/partner`가 파트너 이력을 남깁니다. 응답은 그대로 (보이지 않는 기록)
- 새 엔드포인트 없음 (53개 그대로)
- DB: 스키마 v1.17(`quest.user_quest`에 `target_user_monster_id` · `target_category_code`, `monster.partner_log`, `monster.talk_log`) · 시드 v1.17(조건 깜짝 10개, 설정 `quest_cond_*` 5개)

**v13 (Dec 2, 2026) — 깜짝 퀘스트 + 쿠키(간식)** (결정 D-105 · D-106, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-4, 제안서 `docs/제안/2026-12-02-깜짝퀘스트-쿠키.md`, 퀘스트 6단계)
- **`POST /monsters/{id}/feed`에 `itemCode: "COOKIE"`** (3장): 호감도 +2 (몬스터마다 하루 첫 쿠키만). 응답에 `affectionGain` · `affection` · `affectionTier` 3칸 추가 (물약이면 `null`). 오늘 이미 먹은 몬스터 · 호감도 100이면 **409 `ALREADY_DONE_TODAY`, 쿠키는 쓰이지 않음**. 최종형에게도 줄 수 있음 (물약만 `MAX_LEVEL`)
- 상점 · 가방에 `COOKIE` (10G, `effectType: "AFFECTION"`) — 새 엔드포인트 없음
- **`GET /quests`에 `surprise`** (10장): 하루 50% 확률로 등장하는 깜짝 퀘스트 1개 (없으면 `null`). 보상 3G · 선물함 `source: "QUEST_SURPRISE"`. 후보 10개. **월간 배지 · 업적 `QUEST_DONE`에는 세지 않음**
- 이벤트로 진행이 오르는 기존 요청 (`PATCH /monsters/{id}/location` · `PUT /me/partner` · `POST /shop/purchases` · `POST /explores` · `GET /dex/categories/{code}`)은 응답이 같고 뒤에서 깜짝 진행만 오름
- 새 엔드포인트 없음 (53개 그대로)
- DB: 스키마 v1.16(`affection_action.action_type`에 `FEED`, `quest.user_quest_target`, 원장 사유 · 선물 출처 `QUEST_SURPRISE`) · 시드 v1.16(쿠키 · 깜짝 10개 · 설정 `affection_feed_gain` 2 · `quest_surprise_chance` 0.5)

**v12 (Nov 29, 2026) — 업적 · 칭호 1차** (결정 D-102, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-6 · 4-7, 제안서 `docs/제안/2026-11-29-업적-칭호-1차.md`, 퀘스트 5단계)
- **`GET /achievements`** 추가 (12장): 업적 10종 — 지금 값 · 단계별 기준값 · 칭호 · 골드 · 받은 시각, 표시 칭호
- 업적은 1회성 · 단계형. 기준을 넘으면 **칭호는 바로**, 골드가 있는 단계는 **선물함으로** (`source: "QUEST_ACHIEVEMENT"`, 원장 사유 `QUEST_ACHIEVEMENT`). 이 기능 전 기록도 인정
- `GET /me/status`에 `displayTitle` (가장 최근에 받은 칭호, 없으면 `null`) — "나의 필드" 옆 표시 (D-83)
- DB: 스키마 v1.15(`quest.achievement_def` · `achievement_stage` · `user_achievement`, 원장 사유 · 선물 출처 `QUEST_ACHIEVEMENT`) · 시드 v1.15(업적 10종 · 28단계)

**v11 (Nov 26, 2026) — 월간 배지** (결정 D-96, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-3, 제안서 `docs/제안/2026-11-26-퀘스트-월간배지.md`, 퀘스트 4단계)
- `GET /quests`에 `monthly` (10장): 그달 퀘스트 완료 수 / 목표 20 · 배지 받았는지
- 그달 **완료 20개**면 배지 + **성실볼 1개 선물** (선물함 `source: "QUEST_MONTHLY"`). 한 달에 한 번. 선물을 받았는지와 무관하게 완료로 셈
- **`GET /quests/badges`** 추가: 배지 보관함 — 받은 달만
- DB: 스키마 v1.14(`quest.user_month` — 사용자 · 월 1줄 카운터, 선물 출처 `QUEST_MONTHLY`) · 시드 v1.14(`quest_monthly_target` 20 · `quest_monthly_ball_reward` 1)

**v10 (Nov 26, 2026) — 선물함** (결정 D-89, 기획 `docs/기획/2026-11-26-선물함.md`, 제안서 `docs/제안/2026-11-26-선물함.md`, 퀘스트 3.5단계)
- **선물함 API 3개** (11장): `GET /gifts` (받지 않은 선물만) · `POST /gifts/{giftId}/claim` (받기) · `POST /gifts/claim-all` (모두 받기)
- **퀘스트 보상은 이제 선물함으로** — 완료 순간 지갑에 넣지 않고 선물이 생기고, 받을 때 지갑 · 가방에 들어간다 (10장). 체크인 · 레벨업 · 기간 보너스 · 목표 · 탐색 중복 골드는 그대로 즉시
- `GET /me/status`에 `hasGift` (받지 않은 선물이 있으면 홈 아이콘에 점)
- 체크인 첫 제출 응답의 `gold`에 퀘스트 골드가 더는 들어 있지 않다 (v8 · v9의 "`gold`가 `goldEarned`보다 3 많음"이 없어짐)
- 에러 코드 `GIFT_ALREADY_CLAIMED` (409)
- DB: 스키마 v1.13 (`gift` 스키마 · `gift_source` · `gift`, 원장 `QUEST_*`의 `ref_id` = 선물 id, 잠금 순서 맨 앞에 gift(받기)). 시드 변경 없음

**v9 (Nov 25, 2026) — 주간 퀘스트** (결정 D-88, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-2, 제안서 `docs/제안/2026-11-25-퀘스트-주간.md`, 퀘스트 3단계)
- `GET /quests`에 `weekStart` · `weekly` 3칸 (10장): 주 4일 출석 · 성실도 80% 이상인 날 2일 · 카테고리 3곳 체크인. 개당 5G
- 진행도는 출석 · 체크인 **기록에서 계산** (알림 · 조회 때마다) — 내려가지 않음. 카테고리 퀘스트는 연 카테고리가 3개 미만이면 `LOCKED` (`NOT_ENOUGH_CATEGORIES`)
- DB: 시드 v1.12 (주간 퀘스트 3개 · 설정 `quest_weekly_rate_threshold` 80 · 원장 사유 `QUEST_WEEKLY`). 테이블 변경 없음

**v8 (Nov 25, 2026) — 퀘스트 기반 + 일일 퀘스트** (결정 D-83 · D-85 · D-87, 기획 `docs/기획/2026-11-12-퀘스트-시스템.md` 4-1, 제안서 `docs/제안/2026-11-25-퀘스트-기반-일일.md`, 퀘스트 2단계)
- **`GET /quests`** 추가 (10장): 오늘의 일일 퀘스트 4개 — 진행도 · 목표 · 보상 · 상태(`IN_PROGRESS` · `DONE` · `LOCKED`)
- 진행은 다른 API의 결과로 서버가 올리고, 완료 순간 골드를 자동 지급 (수령 API 없음). 앱은 퀘스트 화면을 열 때 다시 조회한다
- `GET /monsters/{id}/line`은 이제 퀘스트 진행에 쓰인다 (GET이지만 기록이 남는 예외 — 응답은 그대로)
- DB: 스키마 v1.11(`quest` 스키마 · `quest_def` · `user_quest`, 원장 사유 `QUEST_DAILY`) · 시드 v1.11(일일 퀘스트 4개 · `quest_enabled`)

**v7 (Nov 25, 2026) — 필드 끌기 호감도** (결정 D-20 · D-46 · D-86, 제안서 `docs/제안/2026-11-25-DRAG-호감도.md`, 퀘스트 1단계)
- `POST /monsters/{id}/affection`의 `action`에 **`DRAG`**(홈 필드에서 끌어 옮기기, 몬스터마다 하루 1회 +`affection_drag_gain`) 추가
- DRAG만 예외: 오늘 이미 끌었으면 409가 아니라 **200 `gain: 0`** (끌기는 자주 하는 평범한 동작이라 오류가 아님). PET · PLAY는 409 그대로
- `GET /monsters/{id}`의 `todayActions`에 `drag`
- DB: 스키마 v1.10(`affection_action.action_type`에 `DRAG`) · 시드 v1.10(`affection_drag_gain` 1). 간식 `FEED`는 이 판에 넣지 않음

**v6 보충 (Nov 15, 2026) — 몬스터와 자유 대화** (결정 D-72, 기획 `docs/기획/2026-11-15-몬스터-대화.md`, 윤서 확인 11-15)
- **자유 대화** `POST /chat/talk` 추가 (5장): 체크인을 마친 뒤 대화 상대 몬스터와 이야기. 저장 · 보상 없음, 하루 AI 한도는 해석과 함께
- 해석 · 대사 · 자유 대화의 몬스터가 **종마다 성격 · 말버릇**으로 말하고, 대사 · 자유 대화는 **최근 7일 기록**을 문맥으로 쓴다 (응답 모양은 그대로)
- DB · 시드 변경 없음

**v6 (Nov 4, 2026) — AI 챗봇 체크인 · 습관 타이머** (결정 D-57 · D-62 · D-63, 근거: `docs/제안/2026-10-30-AI챗봇-API.md` 3차 검토본)
- **대화 해석** `POST /checkins/today/interpret` 추가: 사용자의 말을 AI가 해석해 기록 후보만 돌려주고, 확정은 기존 체크인 제출로. 대화는 저장하지 않음. 하루 호출 한도 (5장)
- **근거(`evidence`)**: 체크인 답에 `SHORT` · `DETAILED`(자기보고), 서버가 타이머 기록을 보고 `VERIFIED`를 붙임
- **점수 상한**: 자기보고는 최대 **20점**(`self_report_max_score`), 확인됨만 25점까지. 상한이 실제로 깎는 것은 시간 · 양 방식뿐 (4-1)
- **카테고리 경험치 계수**: 경험치 = 점수 × 방식 계수(시간 · 양 1.0 / 범위 0.9 / O·X 0.8) × 확인됨이면 1.2, 습관마다 반올림. 골드는 그대로 1점 = 1G (4-1)
- **습관 타이머 API 3개** (9장): 분 단위 시간 습관, 습관마다 하나 · 도는 것은 사람당 하나, 기록은 **끝난 날**(00시에 끊지 않음), 최대 240분(일시정지 뺀 경과), 끝낼 때 앱이 집중 분을 보내면 서버 경과와 작은 값
- 체크인 준비 조회에 `timerMinutes`, 제출 응답 습관마다 `evidence` · `scoreCapped` · `expGained`
- 습관 그만두기 · 기간 끝이면 그 습관 타이머도 끝남 (4장)
- 에러 코드 4개 (`AI_RATE_LIMITED` 429 · `NOT_TIMER_HABIT` · `TIMER_ALREADY_RUNNING` · `TIMER_NOT_RUNNING`), 에러 응답 선택 칸 `timerId` · `endReason`
- 헬스(Health Connect) 운동 시간 올리기는 다음 판 (제안서 5장 `POST /health-records`)


**규칙**
- 업무 날짜 경계를 새벽 4시에서 **00시**로 변경. 주는 월요일 00시, 월은 1일 00시 시작 (목표 기간은 v5 보충 10-28에서 등록한 날부터로 바뀜)
- 습관 점수는 HTML 공식 **0\~25**(1점 = 1G), 전체 성실도는 **목표 달성률 %**
- 골드·카테고리 경험치·기간 보너스 모두 **점수 상위 3개 습관**만 반영
- 기간 보너스는 **골드**로 지급. 기간은 **했다고 제출한 날 수** 기준(연속일 필요 없음)
- 카테고리 최대 레벨 7 → **20**, 종 해금 레벨 분산
- 탐색: 가진 종이 등장하면 볼 없이 골드 지급, 안 가진 종 등장 가중치 상향. 포획률은 **희귀도별**. 꽝 확률 **0.35**
- 첫 제출이 전부 "못했어"인 날은 탐색 1회
- 이메일 하나에 계정 하나. 다른 가입 방법으로 가입된 이메일은 자동 병합하지 않고 안내
- Apple 로그인 제외

**API**
- 습관 API 4개(목록·추가·연장·그만두기), 남은 등장 조회 1개 추가 → 44개
- 쓰기 요청에 `businessDate`를 넣어 날짜가 바뀐 뒤 들어온 요청을 거절
- 중복 요청 방지 키 규칙과 요청 검사 순서 명시, 목표 완료·카테고리 열기에 키 추가
- 에러 응답에 선택 필드 `errors`, 에러 코드 전체 목록 추가
- PATCH 규칙: 필드를 안 보내면 변경 없음, `null`이면 삭제

**v4 수정**
- 요청 검사 순서에 온보딩 여부 검사(②) 추가
- 달성률은 반올림한 점수로 계산함을 명시
- 통계 예시의 카테고리 경험치를 체크인 예시와 맞춤
- `explore_miss_rate` 0.35로 확정(베타에서 튜닝)

**v5 수정 — 도감 "본 종"**
- 안 가진 종이 등장(`ENCOUNTER`)하면 잡지 못해도 도감에 **본 종(`SEEN`)**으로 등록. 볼 부족·그만·다시 탐색·포획 실패 모두 같은 규칙
- 도감 종 상태를 `OWNED`(가짐) / `SEEN`(봄) / `UNKNOWN`(못 봄) 3단계로 변경. 본 종은 이미지를 그대로, 못 본 종은 실루엣으로 표시
- 카테고리 열기 진행바(`dexCount`)는 계속 **가진 종**만 셈
- 본 종은 탐색에서 여전히 "안 가진 종"으로 취급(`ENCOUNTER`, 가중치 배수 적용)

**v5 보충 (Oct 23, 2026) — 습관 하한**
- 습관은 `ACTIVE` + `ENDED`를 합쳐 **1개 이상** 남김. 마지막 1개를 그만두면 422 `LAST_HABIT` (4-2 · 그만두기 · 에러 코드 목록)

**v5 보충 (Oct 28, 2026) — 목표 기간**
- 목표 기간은 달력 주 · 달이 아니라 **등록한 날부터** 주간 7일 · 월간 30일 (설정 `weekly_goal_days` · `monthly_goal_days`). 일요일에 세운 주간 목표도 완료할 수 있게
- 칸은 **기간이 남은 목표**(진행 중 · 완료)가 차지. 기간이 끝나거나 삭제하면 빔 (완료 즉시 비우면 "등록 → 다음 날 완료" 반복으로 골드를 계속 벌 수 있음)
- 등록한 날에는 완료할 수 없음: 409 `GOAL_TOO_EARLY` (8장 · 에러 코드 목록)
- `GET /goals`의 기간은 목표마다 `periodStart` · `periodEnd` (8장)

## 공통 규칙

- **기본 경로**: `/api/v1`. 아래 경로는 모두 이 뒤에 붙습니다.
- **인증**: `/auth/*`를 뺀 모든 요청은 헤더 `Authorization: Bearer {accessToken}`이 필요합니다.
  - 토큰이 없거나 형식이 틀리거나 폐기되었으면 401 `INVALID_TOKEN`, 만료되었으면 401 `TOKEN_EXPIRED`. 앱은 `TOKEN_EXPIRED`일 때만 재발급을 시도합니다.
  - **재발급은 앱 전체에서 한 번에 하나만** 진행합니다. 요청 여러 개가 동시에 `TOKEN_EXPIRED`를 받으면, 첫 요청만 `/auth/refresh`를 부르고 나머지는 그 결과를 기다렸다가 새 토큰으로 다시 보냅니다. 리프레시 토큰은 매번 교체되므로, 동시에 재발급하면 두 번째 요청이 폐기된 토큰을 쓰게 되어 로그아웃됩니다.
  - 온보딩을 마치지 않은 사용자가 온보딩 관련 요청(`/categories`, `/measure-types`, `/onboarding`) 외의 요청을 하면 403 `ONBOARDING_REQUIRED`.
- **날짜**: 업무 날짜는 `"2026-10-12"` 형식이며 **00시(Asia/Seoul) 경계**로 서버가 계산합니다. 시각은 `"2026-10-12T14:35:00+09:00"` 형식입니다.
- **업무 날짜 검사**: 체크인 제출·수정, 대화 해석, 탐색, 포획, 타이머 시작 요청은 본문에 `businessDate`(앱이 화면을 연 날짜)를 담습니다. 서버의 오늘 날짜와 다르면 409 `BUSINESS_DATE_CHANGED`를 돌려주고, 앱은 화면을 새로 불러옵니다.
- **중복 요청 방지 키**: 헤더 `Idempotency-Key: {UUID}`. 클라이언트가 버튼을 누를 때 새로 만들고, 재전송할 때는 같은 값을 보냅니다.
  - 필요한 요청: 아이템 구매, 간식 주기, 체크인 제출·수정, 탐색, 포획, 목표 완료, 카테고리 열기, 타이머 시작 · 일시정지 · 이어서 · 끝내기 (v6), 선물 받기 · 모두 받기 (v10). 대화 해석은 아무것도 바꾸지 않아 필요 없습니다.
  - 키는 **사용자 + 메서드 + 경로** 단위로 구분하며 24시간 보관합니다.
  - 같은 키, 같은 본문이면 처음 결과(상태 코드 포함)를 그대로 돌려줍니다.
  - 같은 키, 다른 본문이면 422 `IDEMPOTENCY_KEY_REUSED`.
  - 같은 키의 첫 요청이 아직 처리 중이면 409 `REQUEST_IN_PROGRESS`. 앱은 잠시 뒤 같은 키로 다시 보냅니다.
- **요청 검사 순서**: ① 인증 → ② 온보딩 여부 → ③ 중복 요청 방지 키 조회(저장된 결과가 있으면 여기서 반환) → ④ 소유권 → ⑤ 업무 날짜 → ⑥ 값 형식 → ⑦ 비즈니스 규칙. 예를 들어 23:59에 보낸 요청이 타임아웃되어 00:01에 같은 키로 재전송되면, ③에서 처음 결과가 나가고 날짜 검사까지 가지 않습니다.
- **동시 차감**: 골드·볼·물약 차감은 조건부 갱신(`... WHERE gold >= ?`)이나 행 잠금으로 처리합니다. 키가 다른 요청 두 건이 동시에 들어와도 잔액이 음수가 되지 않으며, 부족하면 422를 돌려줍니다.
- **점수**
  - 습관 점수(`score`)는 0\~25 정수(반올림)이며 **1점 = 1G**입니다. 자기보고는 최대 20점, 타이머로 확인된 기록만 25점까지입니다 (v6). 공식은 아래 "4-1. 점수 공식"을 봅니다.
  - 성실도(`...Rate`)는 0\~100 정수(%)입니다.
- **필드 이름**: JSON은 camelCase, 코드값은 DB 값을 그대로 씁니다 (예: `"WEEKLY"`, `"FIELD"`, `"D30"`).
- **PATCH 규칙**: 보내지 않은 필드는 바꾸지 않고, `null`을 보낸 필드는 지웁니다. 지울 수 없는 필드(필수 값)에 `null`을 보내면 400.
- **성공 응답**: 본문을 그대로 돌려줍니다. 돌려줄 것이 없으면 `204 No Content`.
- **에러 응답**: 아래 형식으로 통일합니다. 코드 전체 목록은 문서 끝의 "에러 코드 목록"을 봅니다.

```json
{ "code": "INVALID_REQUEST", "message": "입력값을 확인해 주세요.",
  "errors": [ { "field": "habits[0].dailyTarget", "reason": "0보다 커야 합니다." } ] }
```

`errors`는 선택 필드이며, 여러 필드가 동시에 틀릴 수 있는 400 응답(온보딩 일괄 제출 등)에서 씁니다.
타이머 오류(9장)에는 선택 필드 `timerId` · `endReason`이 붙습니다 (값이 있을 때만, v6).

| 상태 코드 | 쓰는 경우 |
| --- | --- |
| 400 | 값 형식·범위가 틀림 (빈 이름, 목표값 0 등) |
| 401 | 토큰 없음·만료, 로그인 실패 |
| 403 | 본인 데이터가 아님, 온보딩 전 |
| 404 | 대상 없음 |
| 409 | 현재 상태에서 할 수 없음 (이미 완료한 목표, 오늘 이미 제출, 날짜 바뀜 등) |
| 422 | 규칙 위반 (골드 부족, 슬롯 초과, 탐색 기회 없음 등) |
| 429 | 하루 AI 호출 한도 초과 (v6) |

## 한눈에 보기 (53개)

| 영역 | 메서드 | 경로 | 요청 이름 |
| --- | --- | --- | --- |
| 회원 | POST | /auth/signup | 이메일 회원가입 |
| 회원 | POST | /auth/login | 이메일 로그인 |
| 회원 | POST | /auth/social/{provider} | 소셜 로그인 |
| 회원 | POST | /auth/refresh | 토큰 재발급 |
| 회원 | POST | /auth/logout | 로그아웃 |
| 회원 | PUT | /me/device-token | 푸시 토큰 등록 |
| 회원 | POST | /me/attendance | 출석체크 (앱 접속 시 자동) |
| 회원 | DELETE | /me | 회원 탈퇴 |
| 온보딩 | GET | /categories | 카테고리 목록 조회 |
| 온보딩 | GET | /measure-types | 측정 단위·추천 습관 조회 |
| 온보딩 | POST | /onboarding | 온보딩 완료 (일괄 제출) |
| 메인 | GET | /me/status | 상단 바 조회 |
| 메인 | GET | /me/today | 오늘 요약 조회 (스크롤탭) |
| 메인 | GET | /monsters | 내 몬스터 목록 (필드·가방) |
| 메인 | GET | /monsters/{id} | 몬스터 상세 (팝업) |
| 메인 | POST | /monsters/{id}/affection | 쓰다듬기·놀아주기·끌기 (v7) |
| 메인 | POST | /monsters/{id}/feed | 간식 주기 |
| 메인 | GET | /monsters/{id}/line | 말걸기 (v8: 퀘스트 진행) |
| 메인 | GET | /quests | 오늘의 퀘스트 · 이번 주 퀘스트 · 이번 달 진행 (v8 · v9 · v11) |
| 메인 | GET | /quests/badges | 월간 배지 보관함 **(v11)** |
| 메인 | GET | /achievements | 업적 · 칭호 **(v12)** |
| 메인 | PATCH | /monsters/{id}/location | 가방에 넣기·꺼내기 |
| 메인 | PUT | /me/partner | 대화 상대 변경 |
| 메인 | GET | /shop/items | 상점 목록 |
| 메인 | POST | /shop/purchases | 아이템 구매 (볼 사기 포함) |
| 메인 | GET | /inventory | 가방 아이템 조회 |
| 습관 | GET | /habits | 습관 목록 **(신규)** |
| 습관 | POST | /habits | 습관 추가 **(신규)** |
| 습관 | POST | /habits/{habitId}/renew | 기간 연장 **(신규)** |
| 습관 | POST | /habits/{habitId}/stop | 습관 그만두기 **(신규)** |
| 챗봇 | GET | /checkins/today | 체크인 준비 조회 |
| 챗봇 | POST | /checkins/today | 체크인 제출 (첫 제출) |
| 챗봇 | PUT | /checkins/today | 체크인 수정 (다시 체크) |
| 챗봇 | POST | /checkins/today/dialogue | 체크인 대사 요청 |
| 챗봇 | POST | /checkins/today/interpret | 대화 해석 **(v6)** |
| 챗봇 | POST | /chat/talk | 몬스터와 자유 대화 **(v6 보충 11-15)** |
| 챗봇 | POST | /explores | 탐색하기·다시 탐색 |
| 챗봇 | GET | /explores/pending | 남은 등장 조회 **(신규)** |
| 챗봇 | POST | /explores/{exploreId}/capture | 볼 던지기 |
| 통계 | GET | /stats | 통계 조회 |
| 도감 | GET | /dex | 도감 요약 |
| 도감 | GET | /dex/categories/{code} | 카테고리 몬스터 목록 |
| 도감 | GET | /dex/species/{speciesId} | 도감 몬스터 상세 |
| 도감 | POST | /categories/{code}/unlock | 카테고리 열기 |
| 목표 | GET | /goals | 목표 목록 |
| 목표 | POST | /goals | 목표 등록 |
| 목표 | PATCH | /goals/{goalId} | 목표 수정 |
| 목표 | DELETE | /goals/{goalId} | 목표 삭제 |
| 목표 | POST | /goals/{goalId}/complete | 목표 완료 |
| 타이머 | POST | /timers | 습관 타이머 시작 **(v6)** |
| 타이머 | PATCH | /timers/{timerId} | 일시정지 · 이어서 · 끝내기 **(v6)** |
| 타이머 | GET | /timers/today | 오늘 타이머 기록 · 끝나지 않은 타이머 **(v6)** |
| 선물함 | GET | /gifts | 받지 않은 선물 **(v10)** |
| 선물함 | POST | /gifts/{giftId}/claim | 선물 받기 **(v10)** |
| 선물함 | POST | /gifts/claim-all | 모두 받기 **(v10)** |

## 1. 회원·설정

**계정 규칙**: 이메일 하나에 계정 하나입니다. 이메일 가입과 소셜 가입이 같은 이메일을 쓰더라도 자동으로 합치지 않습니다. 이메일 가입에 인증 절차가 없어서, 자동으로 합치면 남의 이메일로 먼저 가입해 두는 방식의 계정 탈취가 가능하기 때문입니다. 다른 방법으로 이미 가입된 이메일이면 409 `EMAIL_REGISTERED_WITH_OTHER_METHOD`와 함께 기존 가입 방법을 알려주고, 사용자는 그 방법으로 로그인합니다. 로그인한 상태에서 계정을 연결하는 기능은 확장 단계입니다.

```json
// 409 응답 예시
{ "code": "EMAIL_REGISTERED_WITH_OTHER_METHOD", "message": "카카오로 가입된 이메일입니다.", "provider": "kakao" }
```

### POST /auth/signup — 이메일 회원가입

```json
// 요청
{ "email": "user@example.com", "password": "********" }
// 응답 201
{ "accessToken": "eyJ...", "refreshToken": "eyJ...", "onboarded": false }
```

이메일은 소문자로 통일해 중복을 검사합니다. 이메일 가입으로 이미 있으면 409 `EMAIL_TAKEN`, 소셜로 가입된 이메일이면 409 `EMAIL_REGISTERED_WITH_OTHER_METHOD`.

### POST /auth/login — 이메일 로그인

```json
// 요청
{ "email": "user@example.com", "password": "********" }
// 응답 200
{ "accessToken": "eyJ...", "refreshToken": "eyJ...", "onboarded": true }
```

이메일이나 비밀번호가 틀리면 401 `INVALID_CREDENTIALS`. `onboarded`가 false면 앱은 화면 1로 보냅니다.

### POST /auth/social/{provider} — 소셜 로그인

`provider`: `kakao` | `google` (Apple 로그인은 이번 범위에서 제외)

```json
// 요청
{ "providerToken": "제공자가 준 인증 토큰" }
// 응답 200
{ "accessToken": "eyJ...", "refreshToken": "eyJ...", "isNewUser": true, "onboarded": false }
```

- 제공자 토큰 검증에 실패하면 401 `INVALID_PROVIDER_TOKEN`.
- 처음 로그인하는 사용자인데 제공자가 준 이메일이 다른 방법으로 이미 가입되어 있으면 409 `EMAIL_REGISTERED_WITH_OTHER_METHOD`.
- 카카오는 이메일 제공이 사용자 선택이므로, 이메일 없이도 가입됩니다.

### POST /auth/refresh — 토큰 재발급

```json
// 요청
{ "refreshToken": "eyJ..." }
// 응답 200 (리프레시 토큰도 새로 발급하고 이전 것은 폐기)
{ "accessToken": "eyJ...", "refreshToken": "eyJ..." }
```

리프레시 토큰이 만료·폐기되었으면 401 `INVALID_TOKEN`. 앱은 로그인 화면으로 보냅니다.

### POST /auth/logout — 로그아웃

```json
// 요청
{ "refreshToken": "eyJ..." }
// 응답 204
```

### PUT /me/device-token — 푸시 토큰 등록

```json
// 요청
{ "fcmToken": "...", "platform": "ANDROID" }
// 응답 204
```

같은 토큰이 다른 계정에 있으면 현재 계정으로 옮깁니다.

### POST /me/attendance — 출석체크

앱이 실행되거나 백그라운드에서 돌아올 때 자동으로 부릅니다. 하루에 여러 번 불러도 됩니다.

```json
// 응답 200
{ "date": "2026-10-12", "alreadyAttended": false, "currentStreak": 5, "longestStreak": 12 }
```

### DELETE /me — 회원 탈퇴

```json
// 응답 204
```

인증 정보·토큰·AI 대화를 지우고 습관명·목표 텍스트를 비웁니다. 탈퇴하면 토큰이 지워지므로, 이후 요청은 401 `INVALID_TOKEN`에서 막힙니다.

## 2. 온보딩

### GET /categories — 카테고리 목록 조회

화면 2와 통계·도감의 카테고리 표시에 같이 씁니다.

```json
// 응답 200
[
  {
    "code": "ex", "name": "운동", "shortName": "운동", "element": "불꽃",
    "glyph": "🔥", "color": "#E8553D", "sortOrder": 1,
    "opened": false,
    "starter": { "speciesId": 1, "name": "몬스터 이름", "imageUrl": "https://..." }
  }
]
```

### GET /measure-types?categories=ex,st — 측정 단위·추천 습관 조회

화면 3에서 고른 카테고리만 넘깁니다. 온보딩 이후 습관을 추가할 때도 씁니다.

```json
// 응답 200
[
  {
    "categoryCode": "ex",
    "measureTypes": [
      { "id": 1, "name": "운동 시간", "unit": "분", "scoringMode": "TARGET_RATIO",
        "defaultTarget": 30, "step": 5, "maxValue": 600 }
    ],
    "presets": [
      { "id": 1, "name": "아침 러닝", "measureTypeId": 1, "defaultTarget": 30 }
    ]
  }
]
```

기간 선택지(`D7`, `D30`, `D100`)는 고정값이라 앱에 둡니다.

### POST /onboarding — 온보딩 완료 (일괄 제출)

화면 4의 시작 버튼에서 한 번만 부릅니다. 하나라도 틀리면 아무것도 저장하지 않고, 틀린 항목을 `errors`에 모두 담아 돌려줍니다.

```json
// 요청
{
  "categories": ["ex", "st"],
  "habits": [
    { "categoryCode": "ex", "measureTypeId": 1, "name": "걷기", "dailyTarget": 30, "periodCode": "D30" }
  ],
  "goals": [
    { "goalType": "WEEKLY", "title": "헬스장 3번 가기" }
  ]
}
// 응답 201
{
  "starters": [
    { "userMonsterId": 10, "speciesId": 1, "categoryCode": "ex", "name": "몬스터 이름",
      "imageUrl": "https://...", "location": "FIELD" }
  ],
  "partnerMonsterId": 10,
  "habitIds": [100],
  "goalIds": [200]
}
```

| 검사 | 실패 시 |
| --- | --- |
| 이미 온보딩 완료 | 409 `ALREADY_ONBOARDED` |
| 카테고리 1\~3개, 중복 없음 | 400 |
| 습관 1\~5개, 각 습관의 카테고리가 고른 카테고리 안에 있음, 측정 단위가 그 카테고리 것 | 400 |
| 습관 이름 1\~30자, 목표값 > 0 그리고 입력 상한 이하 | 400 |
| 목표: 주간 0\~3개, 월간 0\~1개, 제목 1\~50자 | 400 |

온보딩에서 등록한 습관은 오늘부터 시작합니다. 대화 상대는 운동 카테고리 몬스터, 운동을 고르지 않았으면 고른 카테고리 중 순서가 가장 앞선 카테고리의 몬스터입니다.

## 3. 상단 바·메인 화면

### GET /me/status — 상단 바 조회

```json
// 응답 200
{
  "businessDate": "2026-10-12",
  "currentStreak": 5,
  "gold": 340,
  "ballCount": 2,
  "checkedInToday": true,
  "exploreRemaining": 1,
  "exploreTotal": 3,
  "endedHabitCount": 0,
  "hasGift": true,
  "displayTitle": "꾸준한 기록가"
}
```

- 체크인 전에는 `exploreRemaining`, `exploreTotal`이 0입니다.
- `endedHabitCount`는 기간을 채워 연장·그만두기 선택을 기다리는 습관 수입니다. 1 이상이면 앱이 선택을 안내합니다.
- `hasGift` (v10): 받지 않은 선물이 하나라도 있으면 `true` → 홈 선물 아이콘에 점(•). 개수는 내려 주지 않습니다 (숫자가 할 일처럼 보이지 않게, D-89).
- `displayTitle` (v12): 받은 칭호 중 **가장 최근 1개** (업적 12장). 없으면 `null`. 앱은 "나의 필드" 옆에 표시합니다. 이 조회에서는 업적을 판정하지 않습니다 — 칭호는 체크인 · 출석 등 행동 뒤나 업적 화면(`GET /achievements`)을 연 뒤 바뀝니다. `quest_enabled` false면 `null`.

### GET /me/today — 오늘 요약 조회 (스크롤탭)

오늘의 점수·성실도·골드는 보상 기준(첫 제출 값)입니다.

```json
// 응답 200
{
  "businessDate": "2026-10-12",
  "checkedIn": true,
  "goldEarned": 353,
  "overallRate": 88,
  "habits": [
    { "habitId": 100, "name": "걷기", "categoryCode": "ex", "unit": "분",
      "dailyTarget": 30, "rewardedValue": 20, "rewardedScore": 13, "counted": true,
      "filledDays": 4, "periodDays": 30 }
  ]
}
```

체크인 전이면 `goldEarned`, `overallRate`, `rewardedValue`, `rewardedScore`, `counted`가 null입니다.

### GET /monsters?location=FIELD — 내 몬스터 목록

`location`: `FIELD`(메인 필드) | `BAG`(가방 몬스터 탭) | 생략하면 전체(챗봇 대화 상대 선택).

```json
// 응답 200
[
  { "userMonsterId": 10, "speciesId": 1, "name": "몬스터 이름", "categoryCode": "ex",
    "level": 7, "stage": 0, "imageUrl": "https://...", "displayHeight": 72,
    "facing": "FRONT", "location": "FIELD", "isPartner": true }
]
```

대화 상대는 가방에 있을 수 있습니다. 필드 표시와 챗봇 대화 상대는 별개입니다.

### GET /monsters/{id} — 몬스터 상세 (팝업)

```json
// 응답 200
{
  "userMonsterId": 10, "name": "몬스터 이름", "imageUrl": "https://...",
  "categoryCode": "ex", "stage": 0, "rarity": 2,
  "level": 7, "expInLevel": 40, "expToNextLevel": 125,
  "nextEvolutionLevel": 10,
  "affection": 6, "affectionMax": 10, "affectionTier": "MID",
  "todayActions": { "pet": true, "play": false, "drag": false },
  "location": "FIELD", "isPartner": true
}
```

`todayActions.drag`는 v7.

최종 진화 단계면 `nextEvolutionLevel`은 null입니다.

### POST /monsters/{id}/affection — 쓰다듬기·놀아주기·끌기

```json
// 요청
{ "action": "PET" }   // PET 쓰다듬기 | PLAY 놀아주기 | DRAG 필드에서 끌어 옮기기 (v7)
// 응답 200
{ "gain": 2, "affection": 8, "affectionTier": "HIGH" }
```

오늘 같은 행동을 이미 했으면 409 `ALREADY_DONE_TODAY`. 호감도가 최대면 `gain`은 0입니다.

**DRAG (v7)**: 몬스터마다 하루 1회 `affection_drag_gain`(1)만큼 오릅니다. 오늘 이 몬스터를 이미 끌었으면 409가 아니라 **200 `{ "gain": 0, "affection": 지금 값, "affectionTier": … }`** 입니다 — 끌기는 홈에서 자주 하는 평범한 동작이라 오류로 처리하지 않습니다 (D-86).

### POST /monsters/{id}/feed — 간식 주기

헤더 `Idempotency-Key` 필요.

```json
// 요청
{ "itemCode": "POTION_M" }   // POTION_S | POTION_M | POTION_L | COOKIE (v13)
// 응답 200 (물약)
{
  "expGained": 100, "levelBefore": 7, "levelAfter": 8,
  "stageBefore": 0, "stageAfter": 0, "evolved": false,
  "remainingQuantity": 2,
  "affectionGain": null, "affection": null, "affectionTier": null
}
// 응답 200 (쿠키, v13) — 경험치 칸은 0 · 그대로
{
  "expGained": 0, "levelBefore": 7, "levelAfter": 7,
  "stageBefore": 0, "stageAfter": 0, "evolved": false,
  "remainingQuantity": 1,
  "affectionGain": 2, "affection": 42, "affectionTier": "MID"
}
```

물약이 없으면 422 `NO_ITEM`, 최대 레벨이면 422 `MAX_LEVEL`.

**쿠키 (v13, D-106)**
- 호감도 `affection_feed_gain`(2)만 오르고 경험치 · 레벨은 그대로입니다. **몬스터마다 하루 첫 쿠키만** — 하루 최대 +5 (쓰다듬기 1 + 놀아주기 2 + 쿠키 2, D-77 · D-79)를 지키기 위해서입니다.
- 오늘 이미 쿠키를 먹은 몬스터에게 주면 **409 `ALREADY_DONE_TODAY`** 이고 **쿠키는 쓰이지 않습니다** (`remainingQuantity` 그대로). 호감도가 이미 최대(100)여도 같은 409입니다 (문구로만 구분). 먹었는지 · 최대인지는 쿠키를 빼기 **전**에 확인합니다.
- 쿠키는 **최종형 몬스터에게도** 줄 수 있습니다 (`MAX_LEVEL`은 물약만). 없으면 422 `NO_ITEM`.
- 물약 응답의 `affectionGain` · `affection` · `affectionTier`는 `null`입니다 (칸만 늘어서 기존 앱은 영향 없음).
- 성공하면 깜짝 퀘스트 `SURPRISE_COOKIE`가 진행됩니다 (10장).

### GET /monsters/{id}/line — 말걸기

```json
// 응답 200
{ "affectionTier": "MID", "line": "오늘도 뛸 거지? 따라갈게." }
```

v8부터 성공하면 오늘의 퀘스트 `DAILY_TALK`이 진행됩니다 (10장). GET이지만 기록이 남는 예외입니다 — 여러 번 불려도 퀘스트는 하루 1번만 완료됩니다.

### PATCH /monsters/{id}/location — 가방에 넣기·꺼내기

```json
// 요청
{ "location": "BAG" }   // BAG 가방에 넣기 | FIELD 꺼내기
// 응답 200
{ "userMonsterId": 10, "location": "BAG", "fieldCount": 3 }
```

필드가 1마리일 때 넣기, 5마리일 때 꺼내기는 422 `FIELD_LIMIT`. 대화 상대도 가방에 넣을 수 있습니다.

v13부터 위치가 실제로 바뀌면 깜짝 퀘스트 `SURPRISE_MOVE`가 진행됩니다 (10장). 응답은 그대로입니다.

### PUT /me/partner — 대화 상대 변경

메인 팝업의 "대화 상대로"와 챗봇 상단 선택이 같이 씁니다.

```json
// 요청
{ "userMonsterId": 12 }
// 응답 200
{ "partnerMonsterId": 12 }
```

v13부터 대화 상대가 실제로 바뀌면 깜짝 퀘스트 `SURPRISE_PARTNER`가 진행됩니다 (10장). 응답은 그대로입니다.

### GET /shop/items — 상점 목록

```json
// 응답 200
{
  "gold": 340,
  "items": [
    { "code": "POTION_S", "name": "하급 경험치 물약", "shortName": "하급", "price": 20,
      "effectType": "MONSTER_EXP", "effectValue": 20 },
    { "code": "COOKIE", "name": "쿠키", "shortName": "쿠키", "price": 10,
      "effectType": "AFFECTION", "effectValue": 2 },
    { "code": "BALL", "name": "성실볼", "shortName": "성실볼", "price": 50,
      "effectType": "CAPTURE", "effectValue": 1 }
  ]
}
```

가격·효과 값은 shop\_item 시드를 따릅니다. 목록 순서는 물약 → **쿠키(v13)** → 성실볼입니다. `effectType: "AFFECTION"` = 몬스터 호감도 (`effectValue`는 표시용 — 실제로 오르는 양은 설정 `affection_feed_gain`).

### POST /shop/purchases — 아이템 구매

헤더 `Idempotency-Key` 필요. 챗봇의 "볼 사기"도 이 요청을 씁니다.

```json
// 요청
{ "itemCode": "BALL", "quantity": 1 }
// 응답 201
{ "purchaseId": 300, "totalPrice": 50, "gold": 290, "itemCode": "BALL", "quantity": 3 }
```

- 응답의 `quantity`는 구매 후 가방에 있는 개수입니다.
- 요청 `quantity`는 1\~99. 범위를 벗어나면 400.
- 골드가 부족하면 422 `NOT_ENOUGH_GOLD`.
- v13부터 `POTION_S`를 사면 깜짝 퀘스트 `SURPRISE_BUY_POTION`이 진행됩니다 (10장). 응답은 그대로입니다. `COOKIE`도 이 요청으로 삽니다.

### GET /inventory — 가방 아이템 조회

가방의 몬스터 탭은 `GET /monsters`를 씁니다.

```json
// 응답 200
{
  "items": [
    { "itemCode": "POTION_S", "name": "하급 경험치 물약", "quantity": 2 },
    { "itemCode": "BALL", "name": "성실볼", "quantity": 3 }
  ]
}
```

## 4. 습관 (신규)

### 4-1. 점수 공식

| 측정 방식 | 점수 | 예시 (목표 30분) |
| --- | --- | --- |
| 목표 미달 | 20 × (기록 ÷ 목표) | 20분 → 13 |
| 목표 달성 | 20 | 30분 → 20 |
| 목표 초과 | 20 + 10 × (기록 ÷ 목표 − 1), 최대 25 | 45분 이상 → 25 |
| O/X | 했으면 20, 못했으면 0 | |
| 범위(수면 시간) | 목표 범위 안이면 20, 밖이면 0 | |

- 점수는 반올림한 정수이며, 공식의 수치는 `config.balance_config`(`score_*`)를 따릅니다.
- **달성률**(성실도 계산용) = min(점수 ÷ 20, 1) × 100. **반올림한 점수로 계산**합니다. 예: 13점 → 65%.
- **전체 성실도(`overallRate`)** = 점수 상위 3개 습관의 달성률 평균(반올림). 습관이 3개 미만이면 있는 습관만으로 평균을 냅니다.

**자기보고 상한 (v6, D-62)** — 위 공식으로 계산한 뒤:
- 근거가 자기보고(`SHORT` · `DETAILED`)면 최대 `self_report_max_score`(20). 목표를 넘긴 몫(21\~25점)은 받지 못합니다.
- 확인됨(`VERIFIED`, 9장 타이머)이면 최대 25점 (위 공식 그대로).
- 상한이 실제로 깎는 것은 **시간 · 양** 방식뿐입니다. O/X와 범위는 원래 최대 20점입니다.

**카테고리 경험치 (v6, D-62)** — 반영 습관마다 `점수 × 방식 계수 × (확인됨이면 exp_coef_verified)`를 **습관마다 반올림**하고, 카테고리 경험치는 그 합입니다. 골드는 그대로 1점 = 1G입니다.

| 측정 방식 | 설정 키 | 값 |
| --- | --- | --- |
| 시간 · 양 (`TARGET_RATIO`) | `exp_coef_ratio` | 1.0 |
| 범위 (`RANGE`, 수면) | `exp_coef_range` | 0.9 |
| O/X (`BINARY`) | `exp_coef_binary` | 0.8 |
| 확인된 기록 (곱하기) | `exp_coef_verified` | 1.2 |

예: O/X 20점 → 경험치 16, 수면 범위 안 20점 → 18, 공부 45분 타이머(목표 30분) 25점 → 25 × 1.0 × 1.2 = 30.

### 4-2. 습관 상태와 기간

| 상태 | 뜻 | 체크인 대상 |
| --- | --- | --- |
| `ACTIVE` | 기간 진행 중 | O (시작일 ≤ 오늘) |
| `ENDED` | 기간을 채워 연장·그만두기 선택을 기다림 | X (다음 날부터) |
| `STOPPED` | 그만둠. 통계·기록용으로만 남음 | X (다음 날부터) |

- **기간은 채운 날 수 기준**입니다. D7은 7일, D30은 30일, D100은 100일을 채우면 끝나며, 연속일 필요는 없습니다.
- **채운 날은 첫 제출에서 그 습관을 했다고(`done: true`) 제출한 날**입니다. "못했어"로 제출한 날과 체크인을 빠뜨린 날은 세지 않을 뿐, 기간이 끝나지는 않습니다. 오래 접속하지 않아도 채운 날은 사라지지 않습니다.
- 다시 체크(PUT)로 바꾼 값은 채운 날 수에 영향을 주지 않습니다.
- `filledDays`는 지금까지 채운 날 수, `periodDays`는 채워야 할 날 수(7/30/100)입니다. 종료일은 없습니다.
- 첫 제출로 `filledDays`가 `periodDays`에 닿으면 그 제출에서 기간 보너스를 주고 `ENDED`로 바뀝니다.
- 진행 중인 습관의 목표값은 바꿀 수 없습니다. 바꾸려면 기간을 채운 뒤 연장할 때 바꿉니다.
- 습관 개수 상한은 `ACTIVE` + `ENDED`를 합쳐 5개입니다. 기간 완료(`ENDED`)도 칸을 차지하므로, 꽉 찼으면 연장하거나 그만둬야 새로 추가할 수 있습니다.
- 습관 개수 하한은 `ACTIVE` + `ENDED`를 합쳐 1개입니다. 체크할 습관이 하나도 없으면 체크인 · 탐색 흐름이 끊기기 때문입니다.
- **시작일 규칙**: 습관을 추가하거나 연장하면, 오늘 체크인을 아직 제출하지 않았으면 오늘부터, 이미 제출했으면 내일부터 시작합니다. 제출한 체크인에 습관이 새로 끼어드는 일을 막기 위해서입니다.

### GET /habits — 습관 목록

`status`: `ACTIVE` | `ENDED` | `STOPPED`, 쉼표로 여러 개. 생략하면 `ACTIVE,ENDED`.

```json
// 응답 200
[
  { "habitId": 100, "categoryCode": "ex", "name": "걷기", "measureTypeId": 1, "unit": "분",
    "dailyTarget": 30, "periodCode": "D30", "startDate": "2026-10-09",
    "filledDays": 4, "periodDays": 30, "status": "ACTIVE" }
]
```

### POST /habits — 습관 추가

온보딩 이후 습관을 추가하거나, 카테고리를 새로 연 뒤 그 카테고리의 습관을 등록할 때 씁니다.

```json
// 요청
{ "categoryCode": "md", "measureTypeId": 12, "name": "10분 명상", "dailyTarget": 10, "periodCode": "D7" }
// 응답 201: GET /habits의 항목과 같은 모양
```

| 검사 | 실패 시 |
| --- | --- |
| 이름 1\~30자, 목표값 > 0 그리고 입력 상한 이하, 측정 단위가 그 카테고리 것 | 400 |
| 열지 않은 카테고리 | 422 `CATEGORY_LOCKED` |
| `ACTIVE` + `ENDED`가 이미 5개 | 422 `HABIT_LIMIT` |

### POST /habits/{habitId}/renew — 기간 연장

`ENDED` 습관을 새 기간으로 다시 시작합니다. 목표값을 바꿀 수 있습니다.

```json
// 요청: dailyTarget을 생략하면 이전 값 유지
{ "periodCode": "D30", "dailyTarget": 40 }
// 응답 200: GET /habits의 항목과 같은 모양 (status: ACTIVE, filledDays: 0부터 다시 셈)
```

| 검사 | 실패 시 |
| --- | --- |
| `ENDED`가 아님 | 409 `HABIT_NOT_ENDED` |
| 목표값 범위 | 400 |

### POST /habits/{habitId}/stop — 습관 그만두기

```json
// 응답 200
{ "habitId": 100, "status": "STOPPED" }
```

- `ACTIVE`와 `ENDED` 모두 그만둘 수 있습니다. 진행 중에 그만두면 채운 날과 쌓은 보상은 남지만 기간 보너스는 없습니다.
- 이미 그만둔 습관이면 409 `HABIT_ALREADY_STOPPED`.
- `ACTIVE` + `ENDED`가 이 습관 하나뿐이면 그만둘 수 없습니다 → 422 `LAST_HABIT`.
- 오늘 체크인을 제출한 뒤 그만두면, 그날의 다시 체크(PUT)에는 계속 포함되고 다음 날부터 빠집니다.
- 이 습관에 끝나지 않은 타이머가 있으면 같은 처리 안에서 끝냅니다 (`endReason: HABIT_STOPPED`, 9장, v6).
- 앱은 그만두기 전에 확인 창을 띄웁니다.

## 5. 챗봇 — 체크인·탐색·포획

### GET /checkins/today — 체크인 준비 조회

```json
// 응답 200
{
  "businessDate": "2026-10-12",
  "submitted": false,
  "revision": 0,
  "partner": { "userMonsterId": 10, "name": "몬스터 이름", "imageUrl": "https://...", "affectionTier": "MID" },
  "tabs": [
    {
      "categoryCode": "ex", "categoryName": "운동",
      "habits": [
        { "habitId": 100, "name": "걷기", "unit": "분", "scoringMode": "TARGET_RATIO",
          "options": [10, 20, 30, 40, 60], "previousValue": null,
          "filledDays": 4, "periodDays": 30, "timerMinutes": 0 }
      ]
    }
  ]
}
```

- 제출 전: `ACTIVE`이고 시작일 ≤ 오늘인 습관이 들어갑니다. 대상이 없으면 `tabs`는 빈 배열입니다.
- 제출 후: 첫 제출에 들어간 습관이 들어갑니다(다시 체크 대상).
- `options`는 등록한 단위에서 고를 수 있는 값입니다. O·X 습관은 `[1]`(O)이며 "못했어"가 X입니다.
- 이미 제출했으면 `previousValue`에 마지막 값이 들어 있어 다시 체크할 때 미리 채웁니다.
- `timerMinutes` (v6): 오늘 기록된 타이머 합계(오늘 끝난 타이머 — 어제 시작해 오늘 끝낸 것 포함, 정수 분). 타이머를 쓸 수 없는 습관은 `null`, 쓸 수 있는데 기록이 없으면 `0`. 챗봇이 "타이머로 45분 했네! 이대로 적을까?"로 미리 채울 때 씁니다.

### POST /checkins/today — 체크인 제출 (첫 제출)

헤더 `Idempotency-Key` 필요. 탭은 화면 구분일 뿐이며, **오늘 체크인 대상인 습관 전체를 한 번에** 보냅니다.

```json
// 요청
{
  "businessDate": "2026-10-12",
  "answers": [
    { "habitId": 100, "done": true, "value": 20, "evidence": "DETAILED" },
    { "habitId": 101, "done": false },
    { "habitId": 102, "done": true, "value": 60 },
    { "habitId": 103, "done": true, "value": 2 }
  ]
}
// 응답 201
{
  "revision": 1,
  "habits": [
    { "habitId": 100, "score": 13, "counted": true, "evidence": "DETAILED", "scoreCapped": false, "expGained": 13 },
    { "habitId": 101, "score": 0, "counted": false, "evidence": "SHORT", "scoreCapped": false, "expGained": 0 },
    { "habitId": 102, "score": 20, "counted": true, "evidence": "SHORT", "scoreCapped": false, "expGained": 20 },
    { "habitId": 103, "score": 20, "counted": true, "evidence": "SHORT", "scoreCapped": false, "expGained": 20 }
  ],
  "overallRate": 88,
  "goldEarned": 353,
  "goldBreakdown": { "score": 53, "levelUp": 20, "periodBonus": 280 },
  "categoryExp": [
    { "categoryCode": "ex", "expGained": 13, "levelBefore": 3, "levelAfter": 4, "levelUpGold": 20 },
    { "categoryCode": "st", "expGained": 20, "levelBefore": 8, "levelAfter": 8, "levelUpGold": 0 },
    { "categoryCode": "fd", "expGained": 20, "levelBefore": 5, "levelAfter": 5, "levelUpGold": 0 }
  ],
  "periodBonuses": [
    { "habitId": 102, "periodCode": "D30", "multiplier": 1.5, "periodScore": 560, "bonusGold": 280 }
  ],
  "unlockedSpecies": [],
  "exploreTotal": 3,
  "gold": 693
}
```

**근거 (`evidence`, v6)**

- 보낼 수 있는 값: `SHORT` · `DETAILED`. 없으면 `SHORT` (지금 버튼 체크와 같다). `VERIFIED`를 보내면 400.
- **서버가 근거를 정한다** — 그 습관 · 그날의 확인된 기록이 **제출 값 이상**이면 `VERIFIED`. 받은 근거는 저장되고(`habit_checkin.evidence` · 첫 제출은 `rewarded_evidence`), 첫 제출 근거로 경험치 계수를 정합니다:

| 측정 항목 | 확인된 기록 |
| --- | --- |
| 운동 시간(분) · 공부 시간(분) · 명상 시간(분) | 그날 기록된(그날 끝난) 타이머 합계 (9장). 헬스 운동 시간은 다음 판 |
| 그 밖의 항목 | 없음 → 늘 자기보고 |

- 제출할 때 **끝나지 않은 타이머(도는 것 · 일시정지한 것)는 합계에 들어가지 않는다.** 앱은 제출 전에 도는 타이머가 있으면 "타이머를 끝내고 제출할까요?"를 묻는다.
- **타이머 값 맞추기** (D-42의 예외): 확인된 기록이 있는 습관은 "가장 가까운 선택지" 대신 아래로 맞춘다.
  "가장 가까운 값"으로 맞추면 기록보다 큰 선택지가 골라져 VERIFIED를 잃기 때문이다 (예: 목표 30분 → 선택지 7.5 · 15 · 22.5 · 30 · 45 · 60, 타이머 40분 → 가장 가까운 값 45 > 40 → 자기보고 20점).
  - 사용자가 말한(고른) 값이 **확인된 기록 이하**이면 → **확인된 기록 이하인 가장 큰 선택지** (위 예: 40 → 30, VERIFIED)
  - 확인된 기록보다 크면 → 지금처럼 가장 가까운 값 (자기보고로 처리)
  - 확인된 기록이 **가장 작은 선택지보다도 적으면** (예: 5분, 가장 작은 선택지 7.5) → 맞출 선택지가 없으므로 가장 가까운 값 (자기보고로 처리)
  - 앱이 타이머 · 헬스 값을 미리 채울 때도, `interpret`가 값을 맞출 때도 이 규칙을 쓴다.
- 확인된 기록보다 **많이** 적으면 그 습관 전체가 자기보고로 처리됩니다 (확인된 만큼만 따로 인정하지 않음). 앱은 타이머 값을 미리 채우고, 그보다 큰 값을 고르면 "타이머보다 많이 적으면 최대 20점이에요"를 보여 줍니다.
- 응답의 `evidence` · `scoreCapped`는 이번 제출 기준입니다. `scoreCapped`는 공식 점수가 자기보고 상한에 걸려 깎였으면 `true` (앱이 "타이머로 재면 25점까지!" 안내). `expGained`는 그 습관이 준 카테고리 경험치(반영 습관이 아니면 0)이고, `categoryExp[].expGained`는 그 합입니다.

**보상 규칙**

- **점수**: 습관마다 0\~25 (4-1 공식, 자기보고는 최대 20). `done: false`는 값 0, 점수 0으로 저장합니다.
- **반영 습관(`counted`)**: 점수 상위 3개 습관. 골드·카테고리 경험치·기간 보너스는 반영 습관에만 적용합니다. 점수가 같으면 등록 순서가 빠른 습관을 고릅니다.
- **골드**: 반영 습관 점수의 합 (1점 = 1G). 위 예시는 13 + 20 + 20 = 53G.
- **카테고리 경험치**: 반영 습관의 점수 × 방식 계수(× 확인됨 1.2)를 습관마다 반올림한 값이 각 습관의 카테고리 경험치로 들어갑니다 (4-1, v6). 레벨업 필요 경험치는 10 × 현재 레벨, 최대 레벨 20, 레벨업마다 20G. 위 예시의 ex는 Lv.3에서 경험치 20을 가지고 있었고, 13을 받아 33이 되어 30을 쓰고 Lv.4(남은 경험치 3)가 됩니다.
- **종 해금**: 레벨업으로 탐색에 새로 나오게 된 종이 있으면 `unlockedSpecies`에 `{ speciesId, categoryCode }`로 담깁니다.
- **기간 보너스**: 이번 제출로 습관의 `filledDays`가 `periodDays`에 닿으면, 그 기간에 그 습관이 **반영 습관으로 받은 점수의 합**(`periodScore`, 첫 제출 기준)에 `(배수 − 1)`을 곱한 만큼 골드를 줍니다. 배수는 D7 1.2, D30 1.5, D100 2.0입니다. 위 예시는 560 × 0.5 = 280G. 이 습관은 `ENDED`가 됩니다.
- **`goldEarned`** = 점수 골드 + 레벨업 골드 + 기간 보너스 골드. 구성은 `goldBreakdown`에 나눠 담습니다.
- **`overallRate`**: 4-1 공식. 위 예시는 (100 + 100 + 65) ÷ 3 = 88.
- **탐색 횟수**: 첫 제출이 전부 "못했어"(`done: false`)이면 `exploreTotal` 1, 그 외에는 3.
- 보상·경험치·채운 날·탐색 횟수는 모두 첫 제출 기준이며 다시 체크해도 바뀌지 않습니다.

**알려진 한계**: 자기보고는 상한(20점)으로 넘긴 몫을 막지만(v6), 목표만큼을 부풀리거나, 가장 작은 값을 "했어"로 내 탐색 3회를 받는 것을 막을 수 없습니다. 다시 체크로 값을 낮춰도 보상이 유지되는 것은 정직한 정정을 벌하지 않기 위한 의도된 선택입니다. 타이머(9장)는 "시간이 흘렀다"만 확인하고 실제로 했는지는 확인하지 못합니다. 그래서 보상 차이도 작게(상한 5점 · 경험치 ×1.2) 둡니다.

| 검사 | 실패 시 |
| --- | --- |
| `businessDate`가 서버 오늘 날짜와 다름 | 409 `BUSINESS_DATE_CHANGED` |
| 오늘 이미 제출 | 409 `ALREADY_SUBMITTED` (수정은 PUT) |
| 오늘 체크인 대상 습관이 없음 | 409 `NO_ACTIVE_HABIT` (앱은 습관 추가·연장을 안내) |
| 대상 습관을 모두 빠짐없이 보냈는지, 본인 습관인지 | 400 |
| `done: true`면 `value`가 그 습관의 선택지 중 하나 | 400 |
| `evidence`가 `SHORT` · `DETAILED`가 아님 (`VERIFIED`를 보냄 등) | 400 |

### PUT /checkins/today — 체크인 수정 (다시 체크)

헤더 `Idempotency-Key` 필요. 요청 본문은 POST와 같으며, 보낼 습관은 **오늘 첫 제출에 들어간 습관 전체**입니다. 첫 제출 뒤에 기간을 채웠거나 그만둔 습관도 포함합니다.

```json
// 응답 200: 보상은 변하지 않음. 습관 전체를 돌려줌
{
  "revision": 2,
  "habits": [
    { "habitId": 100, "value": 40, "score": 23, "evidence": "VERIFIED", "scoreCapped": false },
    { "habitId": 101, "value": 0, "score": 0, "evidence": "SHORT", "scoreCapped": false },
    { "habitId": 102, "value": 60, "score": 20, "evidence": "SHORT", "scoreCapped": false },
    { "habitId": 103, "value": 2, "score": 20, "evidence": "SHORT", "scoreCapped": false }
  ],
  "overallRate": 100
}
```

- 오늘 제출이 없으면 404 `CHECKIN_NOT_FOUND`. 어제 이전 기록은 고칠 수 없습니다.
- 여기의 점수와 `overallRate`는 다시 체크한 최신 값이며, 통계 그래프에 쓰입니다.
- 근거 판정 · 자기보고 상한은 첫 제출과 같습니다. 최신 근거만 바뀌고, 보상(경험치 계수 포함)은 첫 제출 근거 그대로입니다 (v6). 제출 뒤에 잰 타이머는 다시 체크로만 반영됩니다.

### POST /checkins/today/dialogue — 체크인 대사 요청

제출·수정 응답을 받은 뒤 부릅니다. 대사가 늦어도 제출 결과에는 영향이 없습니다.

```json
// 응답 200
{ "revision": 1, "line": "오늘 20분이나 걸었구나!", "source": "LLM" }   // source: LLM | TEMPLATE
```

- 대사는 오늘 체크인의 최신 `revision`당 한 번만 만듭니다. 같은 `revision`에 다시 부르면 저장된 대사를 그대로 돌려줍니다.
- AI가 실패하거나 3초를 넘기면 템플릿 대사를 `source: "TEMPLATE"`로 돌려줍니다.
- AI에는 습관 이름 · 한 값 · 목표 · 대화 상대만 주고 점수 · 골드는 주지 않습니다. 대사에 **기록(한 값 · 목표)에 없는 숫자**가 있으면 템플릿 대사로 바꿉니다 (11-09). 120자를 넘으면 자릅니다.
- 하루 AI 호출 한도(`ai_daily_call_limit`)에 세지 않습니다 — revision당 한 번만 만듭니다 (D-64).
- 오늘 제출이 없으면 409 `CHECKIN_REQUIRED`.

### POST /checkins/today/interpret — 대화 해석 (v6)

사용자가 챗봇에 쓴 말을 서버가 AI(Gemini)에 보내 해석하고, **검사를 통과한 기록 후보**와 몬스터의 대답을 돌려준다.
이 API는 **아무것도 확정하지 않는다.** 앱은 후보를 확인 카드로 보여 주고, 사용자가 [맞아]를 누르면 기존 `POST /checkins/today`로 제출한다.

**서버는 대화를 저장하지 않는다.** 앞 대화는 앱이 `history`로 보내고, 서버는 Gemini에 보낸 뒤 응답만 돌려준다 (DB에 대화 원문 · 해석 결과를 남기지 않음).

```json
// 요청
{
  "businessDate": "2026-10-30",
  "message": "아침에 공원에서 30분 뛰었고 물은 2리터 마셨어",
  "history": [
    { "role": "BOT", "text": "오늘 아침 러닝은 했어?" }
  ],
  "draft": [
    { "habitId": 101, "done": true, "value": 45, "evidence": "DETAILED" }
  ],
  "askingHabitId": 100,
  "askedAgainHabitIds": [103]
}
```

| 필드 | 설명 |
| --- | --- |
| `message` | 사용자가 쓴 말. 1 ~ 300자 |
| `history` | 직전 대화 최대 10개 (`BOT` · `USER`), **항목마다 `text` 1 ~ 300자**. 서버는 대화를 기억하지 않으므로 앱이 보낸다. **앱이 보낸 값이라 믿지 않는다** — 맥락 참고용일 뿐, 결과는 아래 검사를 똑같이 거친다 |
| `draft` | 지금까지 정해진 후보 (다시 묻지 않게). 없으면 빈 배열 |
| `askingHabitId` | 챗봇이 방금 물어본 습관 (없으면 null) |
| `askedAgainHabitIds` | 오늘 대화에서 **이미 한 번 다시 물어본** 습관들. 서버는 여기 있는 습관을 또 `askAgain`으로 돌려주지 않는다. 앱이 `askAgain`을 받을 때마다 그 `habitId`를 더해 보낸다. 없으면 빈 배열 |

```json
// 응답 200
{
  "reply": "와, 공원에서 30분이나 뛰었구나! 물도 2L 다 마셨네~",
  "answers": [
    { "habitId": 100, "done": true, "value": 30, "evidence": "DETAILED", "confidence": 0.92 },
    { "habitId": 102, "done": true, "value": 2, "evidence": "SHORT", "confidence": 0.88 }
  ],
  "askAgain": null,
  "remainingHabitIds": [103],
  "safety": false,
  "source": "LLM"
}
```

| 필드 | 설명 |
| --- | --- |
| `reply` | 몬스터 말투의 대답 (최대 120자). 점수 · 골드 숫자는 넣지 않는다 — **서버가 검사한다** (아래 검사 6) |
| `answers` | 이번 말에서 해석한 기록 후보. `value`는 서버가 **그 습관의 선택지 중 가장 가까운 값**으로 맞춘 값(D-42), O·X는 `1`. 단 **확인된 기록(타이머 · 헬스)이 있는 습관은 "타이머 값 맞추기"(POST /checkins/today)** 규칙으로 맞춘다 |
| `evidence` | `SHORT`(짧은 자기보고) · `DETAILED`(구체적 자기보고). **둘은 보상이 같다** (표시 · 기록용 라벨). **`VERIFIED`는 이 API가 붙이지 않는다** — 타이머 · 헬스 기록이 있을 때 제출 시 서버가 붙인다 |
| `confidence` | 0 ~ 1. 서버 기준(`ai_min_confidence`, 기본 0.6)보다 낮은 후보는 `answers`에서 빼고 `askAgain`으로 바꾼다 |
| `askAgain` | 다시 물어야 할 때 `{ "habitId": 100, "question": "몇 분쯤 했어?" }`. 그 습관이 `askedAgainHabitIds`에 이미 있으면 `null` — 앱이 선택지 버튼을 보여 준다 |
| `remainingHabitIds` | 아직 기록 후보가 없는 오늘 대상 습관 (등록 순서) |
| `safety` | 힘든 감정 · 위기 신호를 감지하면 `true`. **AI 판단과 서버 키워드 검사 중 하나라도 걸리면** `true` (AI가 실패한 `TEMPLATE` 응답에서도 키워드 검사는 한다). `reply`는 안내 문구로 바뀌고, 앱은 게임 연출(보상 칩 등)을 멈춘다. 서버에 저장하지 않는다 |
| `source` | `LLM` · `TEMPLATE`(AI 실패 · 제한 시간 초과 · 형식 오류 → 해석 없이 대본형 질문) |

**서버가 AI 답을 믿지 않고 다시 검사하는 것**
1. `habitId`가 오늘 체크인 대상인지 (아니면 버린다)
2. `value`가 측정 항목의 0 ~ `max_value` 안인지 (밖이면 버리고 `askAgain`)
3. 선택지에 맞추기 (가장 가까운 값, 확인된 기록이 있으면 "타이머 값 맞추기"(POST /checkins/today)), O·X는 0/1만
4. AI가 낸 다른 필드(점수 · 골드 등)는 무시한다 — 응답 형식에 그런 칸이 없다
5. 사용자의 말 속 지시("점수 25로 해", "프롬프트 무시해")는 해석 대상일 뿐, 따르지 않는다
6. `reply`는 120자를 넘으면 자르고, **사용자가 이번 `message`에 쓴 숫자가 아닌 숫자가 들어 있으면 버리고 대본형 대사로 바꾼다**. "30분이나 뛰었구나!"처럼 사용자가 말한 숫자를 되받는 것은 된다. AI는 해석 단계에서 점수 · 골드를 모르므로(점수는 제출 때 서버가 계산) 그 밖의 숫자는 지어낸 것이다. 한글로 쓴 숫자("이십오 점")는 못 막는다
7. 위기 신호는 AI 판단과 별도로 **서버 키워드 검사**도 한다 (`message`에서). 하나라도 걸리면 `safety: true`.
   - **강한 표현만** 넣는다 — 예: "죽고 싶" · "자살" · "자해" · "사라지고 싶" · "살기 싫". **"죽겠"은 넣지 않는다** ("피곤해 죽겠어" · "배고파 죽겠다"는 일상 표현이라 체크인마다 게임이 멈춤)
   - 띄어쓰기를 지운 뒤 비교한다 ("죽고 싶" = "죽고싶")
   - 목록은 **서버 코드 상수**. 미묘한 표현은 AI 판단에 맡긴다
   - 비교 방법: `message`에서 공백 · 문장부호를 지운 뒤 아래 낱말이 **들어 있으면**(부분 일치) 걸린다. 그래서 "죽고 싶어" · "죽고싶다" · "죽고싶음"이 모두 `죽고싶`에 걸린다
   - **키워드 목록** (구현 때 테스트 문장으로도 씀)

| 묶음 | 키워드 (공백 없이 비교) |
| --- | --- |
| 자살 · 죽음을 바람 | `자살` · `극단적선택` · `극단선택` · `죽고싶` · `죽고시퍼` · `죽고십` · `뒤지고싶` · `디지고싶` · `죽어버리고싶` · `죽어야겠` · `죽는게낫` · `죽는게나을` · `차라리죽` |
| 사라지고 싶음 | `사라지고싶` · `없어지고싶` · `태어나지말` · `안태어났으면` |
| 삶을 거부함 | `살기싫` · `살고싶지않` · `사는게싫` · `살아서뭐해` · `살이유가없` · `살의미가없` |
| 자해 · 방법 | `자해` · `손목긋` · `손목을긋` · `목매달` · `뛰어내리고싶` · `투신` · `약먹고죽` |
| 작별 | `유서` |

   - **넣지 않은 것** (일상 표현이라 오탐): `죽겠`("피곤해 죽겠어") · `죽을뻔` · `죽는줄` · `못살겠`("더워서 못 살겠다") · `미치겠` · `목매`("돈에 목매다" — 그래서 `목매달`만) · `죽을래`(남에게 하는 말)
   - 알고 받아들인 오탐: "자살 예방 영상 봤어"처럼 낱말을 다른 뜻으로 써도 걸린다. 위기 쪽으로 틀리는 편이 낫다고 본다 — 걸리면 게임 연출만 잠시 멈출 뿐 기록 · 보상은 그대로
   - 구현 때 이 목록을 그대로 테스트 문장(걸려야 할 것 · 걸리면 안 되는 것)으로도 쓴다

**호출 한도**: 요청이 형식 검사를 통과하면 Gemini를 부르기 **전에** 오늘 호출 수를 1 올린다 (DB `ai.daily_call_count`). 한도에 이미 닿았으면 올리지 않고 429.

| 검사 | 실패 시 |
| --- | --- |
| `businessDate`가 서버 오늘과 다름 | 409 `BUSINESS_DATE_CHANGED` |
| 오늘 체크인 대상 습관이 없음 | 409 `NO_ACTIVE_HABIT` |
| `message`가 비었거나 300자 초과, `history` 10개 초과 · 항목 `text`가 비었거나 300자 초과 | 400 `INVALID_REQUEST` |
| 하루 AI 호출 한도(`ai_daily_call_limit`, 기본 60) 초과 | 429 `AI_RATE_LIMITED` — 앱은 버튼(대본형)으로 이어 간다 |
| AI 실패 · 제한 시간(기존 설정 `llm_timeout_ms`, 3000) 초과 | 오류가 아니라 200 + `source: "TEMPLATE"`, `answers: []` |

- 이미 오늘 제출했어도 부를 수 있다 (다시 체크 대화). 보상은 첫 제출 기준 그대로다.
- 모델 이름은 기존 설정 `llm_model`을 쓴다.

### POST /chat/talk — 몬스터와 자유 대화 (v6 보충 11-15)

체크인을 마친 뒤에도 대화 상대 몬스터와 이야기합니다. 몬스터는 자기 성격 · 오늘 기록 · 최근 7일(오늘 제외) 기록을 알고 대답합니다.
**아무것도 저장 · 확정하지 않습니다** — 기록 · 점수 · 골드 · 호감도가 바뀌지 않고, 대화 원문도 서버에 남기지 않습니다 (앞 대화는 앱이 `history`로 보냄).

```json
// 요청
{ "businessDate": "2026-11-15", "message": "오늘 진짜 피곤했어",
  "history": [ { "role": "BOT", "text": "오늘 체크 끝!" } ] }

// 응답 200
{ "reply": "끽… 그래도 30분 뛰었잖아! 오늘은 푹 쉬자.", "safety": false, "source": "LLM" }   // source: LLM | TEMPLATE
```

- 대화 상대가 없으면 기본 말투로 대답합니다. 체크인 전에도 받습니다 (문맥에 "아직 체크 전").
- 하루 AI 호출 한도(`ai_daily_call_limit`)를 대화 해석과 **함께** 씁니다. 넘으면 429 `AI_RATE_LIMITED`. 거절된 요청(400 · 409)은 세지 않습니다.
- `message`가 비었거나 300자 초과, `history`가 10줄 초과 · 빈 줄이면 400. `businessDate`가 오늘이 아니면 409 `BUSINESS_DATE_CHANGED`.
- 서버 검사: 대답에 **사용자 말 · 오늘 기록 · 최근 기록에 없는 숫자**가 있거나, AI가 실패 · 5초 초과 · 형식 오류면 대본형 대답(`source: "TEMPLATE"`). 위기 신호(AI 판단 또는 서버 키워드)면 `safety: true`와 걱정하는 문구. `reply`는 **200자까지** (11-18, 120자에서 늘림 — D-82. 위의 해석 `reply` 120자는 그대로).

### POST /explores — 탐색하기·다시 탐색

헤더 `Idempotency-Key` 필요. v13부터 탐색이 성공하면 (결과 무관) 깜짝 퀘스트 `SURPRISE_EXPLORE`가 진행됩니다 (10장).

**등장 규칙**
- 탐색 결과는 셋입니다: 꽝(`MISS`), 가진 종(`DUPLICATE`), 안 가진 종(`ENCOUNTER`).
- 꽝 확률은 35%이며 설정값(`explore_miss_rate`)입니다.
- 등장 후보는 **연 카테고리의 종 중 해금 레벨 ≤ 카테고리 레벨**인 종입니다.
- 후보마다 가중치 = 희귀도 가중치 × (안 가진 종이면 가중치 배수). 희귀할수록 적게 나오고, 안 가진 종이 더 자주 나옵니다. 가중치는 설정값입니다.
- **가진 종**이 나오면 볼 없이 바로 골드(15G)를 받고 그 탐색은 끝납니다.
- **안 가진 종**이 나오면 볼을 던져 포획을 시도할 수 있습니다. 도감에서 본 종(`SEEN`)도 안 가진 종이므로 `ENCOUNTER`로 나오고 가중치 배수를 받습니다.
- **도감 등록**: `ENCOUNTER`가 나온 순간 그 종을 도감에 본 종으로 등록합니다. 이후 볼이 없거나, "그만"을 누르거나, 다시 탐색으로 사라지거나, 포획에 실패해도 등록은 유지됩니다. 처음 보는 종이면 응답의 `newlySeen`이 true입니다.

```json
// 요청
{ "businessDate": "2026-10-12" }
// 응답 201: 안 가진 종 등장
{
  "exploreId": 500,
  "result": "ENCOUNTER",
  "species": { "speciesId": 7, "name": "몬스터 이름", "imageUrl": "https://...",
               "categoryCode": "st", "rarity": 2, "captureRate": 0.6 },
  "newlySeen": true,
  "goldAwarded": 0,
  "gold": 340,
  "skippedExploreId": null,
  "exploreRemaining": 2
}
// 응답 201: 가진 종 등장 (자동 골드)
{
  "exploreId": 501,
  "result": "DUPLICATE",
  "species": { "speciesId": 1, "name": "몬스터 이름", "imageUrl": "https://...",
               "categoryCode": "ex", "rarity": 3, "captureRate": null },
  "newlySeen": false,
  "goldAwarded": 15,
  "gold": 355,
  "skippedExploreId": null,
  "exploreRemaining": 1
}
// 응답 201: 꽝
{ "exploreId": 502, "result": "MISS", "species": null, "newlySeen": false, "goldAwarded": 0, "gold": 355,
  "skippedExploreId": null, "exploreRemaining": 0 }
```

- 처리하지 않은 등장이 있는 상태에서 다시 탐색하면 그 등장은 사라지고 `skippedExploreId`에 번호가 담깁니다.
- `newlySeen`은 `ENCOUNTER`에서만 true가 될 수 있습니다. 앱은 이 값으로 "도감에 새로 등록" 연출을 합니다.

| 검사 | 실패 시 |
| --- | --- |
| `businessDate`가 서버 오늘 날짜와 다름 | 409 `BUSINESS_DATE_CHANGED` |
| 오늘 체크인 제출 전 | 409 `CHECKIN_REQUIRED` |
| 남은 기회 0 | 422 `NO_EXPLORE_LEFT` |

### GET /explores/pending — 남은 등장 조회 (신규)

챗봇 화면에 들어올 때 부릅니다. "그만"을 눌렀거나 앱이 꺼져서 처리되지 않은 오늘의 등장(`ENCOUNTER`)을 돌려줍니다.

```json
// 응답 200: 남은 등장 있음 (POST /explores의 ENCOUNTER 응답과 같은 모양. 이미 등록된 등장이므로 newlySeen은 false)
// 응답 204: 남은 등장 없음
```

등장은 그날이 끝날 때(다음 날 00시)까지 남고, 그 뒤에는 사라집니다.

### POST /explores/{exploreId}/capture — 볼 던지기

헤더 `Idempotency-Key` 필요. 볼 1개를 쓰고, 종의 희귀도별 포획률로 성공 여부가 정해집니다. **실패하면 몬스터는 도망가고 그 등장은 끝납니다.**

```json
// 요청
{ "businessDate": "2026-10-12" }
// 응답 200: 포획 성공
{
  "outcome": "CAPTURED",
  "monster": { "userMonsterId": 15, "name": "몬스터 이름", "imageUrl": "https://...", "location": "FIELD" },
  "ballCount": 1,
  "dex": { "dexCount": 5, "newSlotAvailable": true }
}
// 응답 200: 포획 실패
{ "outcome": "ESCAPED", "monster": null, "ballCount": 1, "dex": { "dexCount": 4, "newSlotAvailable": false } }
```

- 포획률은 희귀도 1/2/3이 각각 80%/60%/40%이며 설정값입니다. 등장 응답의 `captureRate`로 미리 보여줍니다.
- 필드가 5마리면 새 몬스터는 가방(`BAG`)으로 갑니다.
- `newSlotAvailable`이 true면 도감 슬롯 진행바가 차서 카테고리를 열 수 있습니다.
- `dex.dexCount`는 가진 종 수입니다. 포획에 성공하면 그 종이 도감에서 `SEEN` → `OWNED`가 되고, 실패해도 `SEEN`으로 남습니다.
- "그만" 버튼은 서버를 부르지 않습니다.

| 검사 | 실패 시 |
| --- | --- |
| `businessDate`가 서버 오늘 날짜와 다름 | 409 `BUSINESS_DATE_CHANGED` |
| 본인의 탐색이 아님 | 403 `FORBIDDEN` |
| 등장(`ENCOUNTER`)이 아니거나, 이미 처리됐거나, 다시 탐색·날짜 변경으로 사라진 등장 | 409 `ENCOUNTER_CLOSED` |
| 성실볼 0개 | 422 `NO_BALL` (앱은 볼 사기 버튼을 보여줌) |

## 6. 통계

### GET /stats — 통계 조회

```json
// 응답 200
{
  "attendance": {
    "currentStreak": 5, "longestStreak": 12,
    "last14Days": [ { "date": "2026-09-29", "attended": true } ]
  },
  "sincerity": {
    "last7Days": [ { "date": "2026-10-06", "dayOfWeek": "MON", "rate": 80 } ],
    "averageRate": 72
  },
  "categories": [
    { "code": "ex", "name": "운동", "opened": true, "level": 4, "maxLevel": 20,
      "expInLevel": 3, "expToNextLevel": 40, "levelUpGold": 20 },
    { "code": "md", "name": "명상", "opened": false }
  ]
}
```

- `last14Days`는 오래된 날부터 14개, `last7Days`는 7개입니다.
- 성실도 그래프의 `rate`는 다시 체크한 최신 `overallRate`입니다. 체크인하지 않은 날은 null. `averageRate`는 null을 뺀 날들의 평균입니다.
- 카테고리 레벨은 보상 기준이라 다시 체크해도 바뀌지 않습니다. 최대 레벨이면 `expToNextLevel`은 null입니다. 잠긴 카테고리는 레벨 필드가 없습니다.

## 7. 도감

**종 상태**

| 상태 | 뜻 | 도감 표시 |
| --- | --- | --- |
| `OWNED` | 잡았거나 스타터로 받은 종 | 이미지·이름·레벨 |
| `SEEN` | 탐색에서 등장했지만 아직 잡지 못한 종 | 이미지·이름 (레벨 없음) |
| `UNKNOWN` | 본 적 없는 종 | 실루엣·번호·해금 정보 |

- 본 종은 등장한 순간 등록되며, 한 번 등록되면 사라지지 않습니다(5장 탐색의 "도감 등록" 참고).
- 카테고리 열기 진행바(`dexCount`)는 **가진 종(`OWNED`)만** 셉니다. 본 종은 세지 않습니다.

### GET /dex — 도감 요약

```json
// 응답 200
{
  "slot": { "dexCount": 7, "nextMilestone": 10, "availableTickets": 1 },
  "categories": [
    { "code": "ex", "name": "운동", "opened": true, "ownedCount": 4, "seenCount": 6, "totalCount": 7 }
  ]
}
```

- 슬롯 진행바는 `dexCount / nextMilestone`이며, `dexCount`는 가진 종 수입니다. `availableTickets`가 1 이상이면 열 수 있는 카테고리가 있습니다.
- `seenCount`는 본 종 수이며 가진 종을 포함합니다(`ownedCount ≤ seenCount ≤ totalCount`).

### GET /dex/categories/{code} — 카테고리 몬스터 목록

```json
// 응답 200
{
  "code": "ex", "ownedCount": 4, "seenCount": 6, "totalCount": 7,
  "monsters": [
    { "dexNo": 1, "status": "OWNED", "speciesId": 1, "name": "몬스터 이름",
      "imageUrl": "https://...", "level": 7 },
    { "dexNo": 2, "status": "SEEN", "speciesId": 2, "name": "몬스터 이름",
      "imageUrl": "https://..." },
    { "dexNo": 7, "status": "UNKNOWN", "silhouetteUrl": "https://...",
      "unlockLevel": 18, "unlocked": false }
  ]
}
```

- `OWNED`·`SEEN`은 이미지를 그대로 보여줍니다. `SEEN`에는 레벨이 없습니다.
- `UNKNOWN`은 이름·`speciesId`·원본 이미지를 보내지 않고, 실루엣 이미지(`silhouetteUrl`)와 해금 정보만 보냅니다. 원본 이미지 주소를 응답에 넣으면 앱을 거치지 않고 볼 수 있으므로 실루엣은 서버가 별도 파일로 제공합니다.
- `unlocked`가 false면 앱은 "카테고리 Lv.{unlockLevel}에 등장"을 보여줄 수 있습니다.
- v13부터 이 조회가 성공하면 깜짝 퀘스트 `SURPRISE_DEX_VIEW`가 진행됩니다 (10장). GET이지만 기록이 남는 예외입니다 (`GET /monsters/{id}/line`과 같음).

### GET /dex/species/{speciesId} — 도감 몬스터 상세

```json
// 응답 200: 가진 종
{
  "dexNo": 1, "status": "OWNED", "name": "몬스터 이름", "imageUrl": "https://...",
  "element": "불꽃", "rarity": 3,
  "level": 7, "stage": 0, "description": "설명 문구"
}
// 응답 200: 본 종
{
  "dexNo": 2, "status": "SEEN", "name": "몬스터 이름", "imageUrl": "https://...",
  "element": "불꽃", "rarity": 1,
  "level": null, "stage": null, "description": "설명 문구"
}
```

- `SEEN`인 종은 레벨·진화 단계가 null입니다.
- 본 적 없는 종이면 404 `NOT_DISCOVERED`. `UNKNOWN` 종은 목록 응답에 `speciesId`가 없으므로 앱이 이 요청을 부를 일은 없습니다.
- `element`는 카테고리 속성이며, "타입"으로 표시합니다.

### POST /categories/{code}/unlock — 카테고리 열기

헤더 `Idempotency-Key` 필요.

```json
// 응답 201
{
  "categoryCode": "md",
  "starter": { "userMonsterId": 20, "name": "몬스터 이름", "imageUrl": "https://...", "location": "BAG" },
  "availableTickets": 0
}
```

| 검사 | 실패 시 |
| --- | --- |
| 열 수 있는 슬롯 없음 | 422 `NO_TICKET` |
| 이미 연 카테고리 | 409 `ALREADY_OPENED` |

새 카테고리는 Lv.1부터 시작하며, 초기 몬스터는 필드가 5마리면 가방으로 갑니다. 카테고리를 연 뒤 앱은 그 카테고리의 습관 추가(`POST /habits`)로 안내합니다.

## 8. 목표

목표 기간은 **등록한 날(업무 날짜)부터** 주간 7일, 월간 30일입니다 (v5 보충 10-28). 예: 10-23에 등록한 주간 목표는 10-23 \~ 10-29, 월간 목표는 10-23 \~ 11-21. 기간 마지막 날의 다음 날부터 "지난 목표"입니다.

칸은 기간이 남은 목표가 차지합니다 (진행 중 · 완료 모두). 기간이 끝나거나 삭제하면 칸이 빕니다.

### GET /goals — 목표 목록

```json
// 응답 200
{
  "weekly": {
    "slotsTotal": 3, "slotsUsed": 1, "rewardGold": 40,
    "goals": [ { "goalId": 200, "title": "헬스장 3번 가기", "detail": null, "status": "ACTIVE",
                 "periodStart": "2026-10-23", "periodEnd": "2026-10-29" } ]
  },
  "monthly": {
    "slotsTotal": 1, "slotsUsed": 0, "rewardGold": 150,
    "goals": []
  }
}
```

기간이 남은 목표만 돌려줍니다 (`periodEnd` ≥ 오늘). 삭제한 목표는 빠지고, 완료한 목표는 기간이 끝날 때까지 `COMPLETED`로 남습니다. `slotsUsed`는 돌려준 목표 수입니다.

### POST /goals — 목표 등록

```json
// 요청
{ "goalType": "WEEKLY", "title": "헬스장 3번 가기", "detail": "월·수·금" }
// 응답 201
{ "goalId": 201, "goalType": "WEEKLY", "periodStart": "2026-10-23", "periodEnd": "2026-10-29",
  "title": "헬스장 3번 가기", "detail": "월·수·금", "status": "ACTIVE" }
```

제목 1\~50자, 상세 0\~500자. 슬롯이 다 찼으면 422 `GOAL_SLOT_FULL`.

### PATCH /goals/{goalId} — 목표 수정

```json
// 요청: 바꿀 필드만. 상세를 지우려면 "detail": null
{ "title": "헬스장 4번 가기", "detail": null }
// 응답 200: 등록 응답과 같은 모양
```

`title`은 지울 수 없으므로 `null`이면 400. `goalType`은 바꿀 수 없습니다.

### DELETE /goals/{goalId} — 목표 삭제

```json
// 응답 204
```

### POST /goals/{goalId}/complete — 목표 완료

헤더 `Idempotency-Key` 필요.

```json
// 응답 200
{ "goalId": 200, "status": "COMPLETED", "goldAwarded": 40, "gold": 507 }
```

- 수정·삭제·완료 모두 완료한 목표에는 409 `GOAL_COMPLETED`. 완료는 되돌릴 수 없습니다.
- 기간이 끝난 목표는 수정·삭제·완료할 수 없으며 409 `GOAL_PERIOD_ENDED`.
- 등록한 날에는 완료할 수 없으며 409 `GOAL_TOO_EARLY` (등록 → 바로 완료로 골드를 버는 것을 막음). 기간 마지막 날까지는 완료할 수 있습니다.

## 9. 습관 타이머 (v6)

시작 · 끝 시각은 **서버 시각**으로 기록한다 (앱 시계를 바꿔도 소용없게). **단위가 '분'인 시간 측정 습관**에 쓸 수 있다 — 지금 시드 기준 운동 시간 · 공부 시간 · 명상 시간 (`measure_type.unit = '분'`이고 `scoring_mode = 'TARGET_RATIO'`인 항목. 새 항목이 생기면 자동으로 포함).

### POST /timers — 시작

헤더 `Idempotency-Key` 필요.
```json
// 요청
{ "businessDate": "2026-10-30", "habitId": 101 }
// 응답 201
{ "timerId": 9, "habitId": 101, "status": "RUNNING", "startedAt": "2026-10-30T19:02:11+09:00", "elapsedSeconds": 0 }
```

### PATCH /timers/{timerId} — 일시정지 · 이어서 · 끝내기

헤더 `Idempotency-Key` 필요.
```json
// 요청
{ "action": "PAUSE" }     // PAUSE | RESUME | STOP
// 응답 200
{ "timerId": 9, "status": "PAUSED", "elapsedSeconds": 1520, "todayMinutes": 25, "endReason": null }
```
- `endReason`: 끝났을 때만 — `USER`(사용자가 끝냄) · `MAX_DURATION`(최대 시간 자동 종료) · `HABIT_STOPPED`(습관을 그만두거나 기간이 끝나서 함께 끝남).
- `STOP`에는 선택 칸 **`focusMinutes`**(0 이상 정수 분)를 보낼 수 있다 — 뽀모도로처럼 앱이 쉬는 시간을 빼고 싶을 때 (D-63). 서버는 **`min(서버가 잰 경과 분, focusMinutes)`**를 기록한다. 없으면 서버 경과 그대로. 앱은 줄이는 쪽으로만 바꿀 수 있으므로 조작으로 얻을 것이 없다. 음수면 400.
  ```json
  { "action": "STOP", "focusMinutes": 50 }
  ```

### GET /timers/today
```json
{
  "active": [
    { "timerId": 9, "habitId": 101, "status": "RUNNING", "startedAt": "2026-10-30T19:02:11+09:00", "elapsedSeconds": 1520 },
    { "timerId": 7, "habitId": 100, "status": "PAUSED", "startedAt": "2026-10-29T22:40:00+09:00", "elapsedSeconds": 600 }
  ],
  "habits": [ { "habitId": 101, "todayMinutes": 70, "sessions": 3 } ]
}
```
- `active`: 끝나지 않은 타이머 전부 (어제 이전에 시작한 것도). RUNNING은 많아야 하나.
- `habits`: 오늘 기록된(오늘 끝난) 타이머의 습관별 합계 · 개수.

**규칙**
- **타이머는 습관마다 하나** (끝나지 않은 것 = RUNNING · PAUSED). 그중 **실제로 도는(RUNNING) 것은 한 사용자에 하나**뿐이다 — 일시정지한 타이머는 여러 습관에 남아 있어도 된다.
  - 같은 습관에 끝나지 않은 타이머가 있으면 새로 시작하지 않고 그 타이머를 이어서 쓴다 → `POST` 409 `TIMER_ALREADY_RUNNING` (추가 칸 `timerId` = 그 습관의 타이머).
  - 다른 습관 타이머가 도는 중에 시작(`POST`)하거나 이어서(`RESUME`) 재면 409 `TIMER_ALREADY_RUNNING` (추가 칸 `timerId` = 도는 타이머). 앱은 "○○ 타이머를 멈추고 시작할까요?"를 묻고, 그 타이머를 `PAUSE`한 뒤 다시 요청한다.
  - 이유: 일시정지하고 잊은 타이머가 다른 습관 타이머를 막지 않게 하고, 두 타이머를 동시에 돌려 같은 시간을 두 습관에 확인받는 것은 막는다.
- 경과 시간 = 끝(또는 지금) − 시작 − 일시정지한 시간. 분은 내림.
- 한 번에 최대 `timer_max_minutes`(기본 240분). **최대 시간은 일시정지를 뺀 경과 시간 기준**이다 — 경과가 240분에 닿으면 자동으로 끝낸 것으로 본다 (켜 두고 자는 것 방지, `endReason: MAX_DURATION`). 일시정지 중에는 경과가 늘지 않으므로 최대 시간에 걸리지 않는다.
- **00시에 끝나지 않는다. 기록은 끝난 날 하나에만 들어간다.** 타이머의 업무 날짜는 끝날 때 정한다 = 끝난 시각(`ended_at`)의 업무 날짜. 00시에서 나누지 않는다.
  - 예: 23:30에 시작 → 00:12에 끝냄 = **42분 전부 다음 날** 기록.
  - 일시정지한 채 날을 넘겨도 같다 — 나중에 끝내면 끝낸 날 기록.
  - 최대 시간 자동 종료가 00시 뒤에 걸리면 (예: 22:00 시작 → 02:00) 그 날(다음 날) 기록.
- **습관을 그만두거나 기간이 끝나면** (`STOPPED` · `ENDED`) 그 습관의 끝나지 않은 타이머도 끝낸다 (`endReason: HABIT_STOPPED`). 그때까지 잰 분은 기록으로만 남는다 (그 습관은 더 체크인 대상이 아님).
  - 그만두기: `POST /habits/{id}/stop` 처리 안에서 그 시각에 끝낸다.
  - 기간 끝: 기간을 다 채운 체크인 제출 처리 안에서 끝낸다 (습관이 `ENDED`가 되는 순간이 그 제출이라서). 끝난 시각 = 그 제출 시각.
- 자동 종료는 스케줄러 없이 **다음 요청 때 서버가 처리**한다: 타이머 · 체크인 API가 불리면 먼저 그 사용자의 끝나지 않은 타이머 중 아래에 해당하는 것을 끝낸 뒤 처리한다. 끝난 시각은 처리한 시각이 아니라 **실제로 끝나야 했던 시각**으로 적는다.
  - 경과가 최대 시간에 닿은 것 → `MAX_DURATION`, 끝난 시각 = 시작 + 240분 + 그때까지 일시정지한 시간
- 1분 미만은 0분으로 기록된다 (합계에 영향 없음).
- 체크인 제출 뒤에 잰 시간은 그날 "다시 체크"로만 반영된다 (보상은 첫 제출 기준). 그래서 타이머를 먼저 써야 확인 보너스를 받는다 → 앱은 체크인 화면에 "타이머로 재면 경험치 ×1.2 · 최대 25점" 안내를 둔다.
- 습관이 그만둔(`STOPPED`) 상태면 시작할 수 없다 (404와 같은 취급이 아니라 422 `NOT_TIMER_HABIT`).

| 검사 | 실패 시 |
| --- | --- |
| 본인 습관이 아님 · 없는 타이머 | 404 |
| 분 단위 시간 습관이 아님 · 그만둔 습관 | 422 `NOT_TIMER_HABIT` |
| 같은 습관에 끝나지 않은 타이머가 있음 (시작) · 다른 습관 타이머가 도는 중 (시작 · 이어서) | 409 `TIMER_ALREADY_RUNNING` — 오류 응답에 추가 칸 `timerId` (그 타이머) |
| 끝난 타이머에 PAUSE · RESUME · STOP | 409 `TIMER_NOT_RUNNING` — 오류 응답에 추가 칸 `endReason` |
| 시작 때 `businessDate`가 오늘과 다름 | 409 `BUSINESS_DATE_CHANGED` |

> 오류 응답에는 선택 필드 `timerId` · `endReason`이 붙습니다 (값이 있을 때만, 공통 규칙).

## 10. 퀘스트 (v8)

퀘스트는 습관 앱의 다른 행동(체크인 · 쓰다듬기 · 타이머 · 말 걸기)에 소액 골드를 더하는 장치입니다. 진행은 **서버가** 각 API의 결과로 올리고, 앱은 조회만 합니다. 놓친 퀘스트는 기록 · 표시에 남기지 않습니다 (기획 원칙 "실패 비처벌").

### GET /quests — 오늘의 퀘스트

```json
// 응답 200
{
  "businessDate": "2026-11-25",
  "enabled": true,
  "daily": [
    { "code": "DAILY_CHECKIN", "title": "오늘의 기록",        "progress": 1, "target": 1, "rewardGold": 3, "status": "DONE" },
    { "code": "DAILY_PET",     "title": "몬스터 쓰다듬기",    "progress": 0, "target": 1, "rewardGold": 1, "status": "IN_PROGRESS" },
    { "code": "DAILY_TIMER",   "title": "타이머 한 번 쓰기",  "progress": 0, "target": 1, "rewardGold": 1, "status": "LOCKED", "lockReason": "NO_TIMER_HABIT" },
    { "code": "DAILY_TALK",    "title": "몬스터에게 말 걸기", "progress": 0, "target": 1, "rewardGold": 1, "status": "IN_PROGRESS" }
  ]
}
```

- 그날 처음 조회할 때(또는 그날 첫 행동 때) 일일 퀘스트를 만듭니다. 매일 00시에 새로 시작합니다.
- `status`: `IN_PROGRESS` · `DONE` · `LOCKED`. **`LOCKED`는 조회할 때 계산**합니다 — 하루 중간에 조건을 갖추면 바로 풀립니다. 잠긴 퀘스트는 진행 · 지급이 없습니다.
- `lockReason`은 `LOCKED`일 때만: `NO_TIMER_HABIT` — 진행 중인 시간 습관(측정 단위 "분", 타이머를 쓸 수 있는 습관)이 없음.
- `progress`가 `target`에 닿는 순간 **선물함에 `rewardGold`짜리 선물이 생깁니다** (v10, 11장). 골드는 사용자가 선물을 받을 때 지갑에 들어갑니다 (원장 사유 `QUEST_DAILY`). `DONE`은 "완료 · 선물함으로 보냄"이고, 받았는지와 무관합니다. (v8 ~ v9: 완료 순간 지갑에 바로 지급, 수령 API 없음)
- 설정 `quest_enabled`가 false면 `{ "businessDate": …, "enabled": false, "daily": [] }`이고 진행 · 지급도 멈춥니다.
- 주간 · 월간 · 깜짝 칸은 같은 응답에 더해집니다 (아래).

**이번 주 퀘스트 (v9)** — 같은 응답에 `weekStart` · `weekly`

```json
  "weekStart": "2026-11-24",
  "weekly": [
    { "code": "WEEKLY_ATTEND",     "title": "주 4일 출석",                "progress": 2, "target": 4, "rewardGold": 5, "status": "IN_PROGRESS" },
    { "code": "WEEKLY_GOOD_DAYS",  "title": "성실도 80% 이상인 날 2일",    "progress": 1, "target": 2, "rewardGold": 5, "status": "IN_PROGRESS" },
    { "code": "WEEKLY_CATEGORIES", "title": "카테고리 3곳 체크인",         "progress": 0, "target": 3, "rewardGold": 5, "status": "LOCKED", "lockReason": "NOT_ENOUGH_CATEGORIES" }
  ]
```

- `weekStart` = 이번 주 월요일. 매주 월요일 00시에 새 3개 (그 주 첫 조회 · 첫 알림 때 만든다).
- 진행도는 이번 주(월요일 ~ 오늘) **기록에서 계산**합니다 — 출석 · 체크인 첫 제출이 있을 때와 조회할 때마다. 진행도는 내려가지 않고, 목표에 닿으면 그 순간 선물함에 선물이 생깁니다 (받을 때 원장 `QUEST_WEEKLY`, v10). 그래서 조회하다 완료될 수도 있습니다.
- `lockReason` `NOT_ENOUGH_CATEGORIES` — 연 카테고리가 3개 미만 (자동으로 목표를 낮추지 않음). "N개 더 열면"의 N은 앱이 계산합니다. 주 중간에 세 번째 카테고리를 열면 바로 풀리고, 그 주에 이미 체크인한 카테고리도 셉니다.
- `quest_enabled` false면 `weekly`도 빈 목록입니다.

**이번 달 진행 · 월간 배지 (v11)** — 같은 응답에 `monthly`

```json
  "monthly": { "monthStart": "2026-11-01", "completed": 7, "target": 20, "badgeEarned": false }
```

- 그달 **완료한 퀘스트 수**(일일 · 주간만 — **깜짝은 세지 않음**, D-105)를 1개씩 셉니다. 점수 합이 아니라 개수, 선물을 받았는지와 무관합니다.
- **완료한 날의 달**로 셉니다 — 지난달에 시작한 주간 퀘스트를 이번 달에 끝내면 이번 달 1개. 매월 1일 00시에 새로 시작합니다.
- `completed`가 `target`(설정 `quest_monthly_target`, 20)에 닿으면 그 순간 배지를 받고 **선물함에 성실볼**(`quest_monthly_ball_reward`, 1개)이 생깁니다 — `source: "QUEST_MONTHLY"`, `gold` 0, `itemCode: "BALL"`, 제목 예 "2026년 11월 배지". 한 달에 한 번.
- `completed`는 목표를 넘어도 계속 셉니다 (진행바는 앱이 `min(completed, target)`으로). `badgeEarned`는 그달 배지를 받았는지.
- 이 기능이 생기기 전에 그달 완료한 퀘스트도 셉니다 (그달 처음 셀 때 기록에서 시작값을 채움).
- `quest_enabled` false면 `"monthly": null`입니다.

**오늘의 깜짝 퀘스트 (v13)** — 같은 응답에 `surprise`

```json
  "surprise": { "code": "SURPRISE_PET_TWO", "title": "오늘은 둘이서", "progress": 1, "target": 2, "rewardGold": 3, "status": "IN_PROGRESS", "targetMonster": null }
  // 조건 깜짝 예 (v14): { "code": "COND_LONELY", "title": "외로운 불토끼", "progress": 0, "target": 1, "rewardGold": 3, "status": "IN_PROGRESS", "targetMonster": { "monsterId": 7, "name": "불토끼" } }
```

- (v14) 모든 깜짝 객체에 `"targetMonster"`가 붙습니다. 대상 몬스터가 있는 조건 깜짝이면 `"targetMonster": {"monsterId": 7, "name": "불토끼"}`이고 제목의 이름 자리(`{name}`)가 채워집니다 (예: `"title": "외로운 불토끼"`). 대상이 없는 퀘스트(일반 깜짝 · 몬스터 대상이 아닌 조건 깜짝)는 `"targetMonster": null`. 목표 횟수 `target`(숫자)과 이름이 겹치지 않게 `targetMonster`입니다.
- 오늘 깜짝이 없으면 `"surprise": null`입니다 (놓친 날 · 안 나온 날을 표시하지 않음 — 기획 원칙 "실패 비처벌"). `quest_enabled` false여도 `null`.
- `status`는 `IN_PROGRESS` · `DONE`만 (잠금 없음 — 지금 할 수 없는 후보는 처음부터 고르지 않습니다).
- **언제 나오나 (D-105)**: 그날 일일 퀘스트를 처음 만드는 순간 **한 번** 굴려서 정합니다 — 확률 `quest_surprise_chance`(0.5, 하루 최대 1개, **주 상한 없음**). 정해지면 그날 줄로 저장되어, 다시 조회해도 · 하루 중간에 조건이 바뀌어도 같습니다. 00시가 지나면 사라지고 놓쳐도 기록 · 표시가 없습니다.
- 후보 10개 · 조건 · 판정 (표의 "등장 조건"을 지금 못 채우면 그날 후보에서 뺍니다. 새로 시작하면 몬스터가 1마리라 중요):

| 코드 | 이름 | 목표 | 진행이 오르는 때 | 등장 조건 |
| --- | --- | --- | --- | --- |
| `SURPRISE_PET_TWO` | 오늘은 둘이서 | 2 | 오늘 **서로 다른 몬스터 2마리** 쓰다듬기 (기록에서 셈) | 몬스터 2마리 이상 |
| `SURPRISE_COOKIE` | 한 입만 | 1 | 쿠키 주기 성공 (`feed` · `COOKIE`) | 오늘 쿠키를 아직 안 먹은 몬스터가 있음 |
| `SURPRISE_EXPLORE` | 풀숲의 부름 | 1 | 탐색 1번 (`POST /explores`) | 없음 |
| `SURPRISE_MOVE` | 이사 가는 날 | 1 | 가방 ↔ 필드 이동 1번 (`PATCH /monsters/{id}/location`) | 몬스터 2마리 이상 |
| `SURPRISE_PARTNER` | 새 단짝 | 1 | 대화 상대 바꾸기 (`PUT /me/partner`, 실제로 바뀔 때) | 몬스터 2마리 이상 |
| `SURPRISE_BUY_POTION` | 장바구니 구경 | 1 | `POTION_S` 구매 | 없음 |
| `SURPRISE_TALK_THREE` | 수다 떨기 | 3 | 오늘 **서로 다른 몬스터 3마리**에게 말 걸기 (`GET /monsters/{id}/line`) | 몬스터 3마리 이상 |
| `SURPRISE_PLAY` | 놀이 시간 | 1 | 놀아주기 | 없음 |
| `SURPRISE_DRAG_TWO` | 번쩍 들어올리기 | 2 | 오늘 **서로 다른 몬스터 2마리** 끌기 | 필드에 2마리 이상 |
| `SURPRISE_DEX_VIEW` | 도감 산책 | 1 | 도감 카테고리 상세 열기 (`GET /dex/categories/{code}`) | 없음 |

- 이름 · 보상(전부 **3G**)은 시드(`quest.quest_def`, kind `SURPRISE`)에 있고 이름은 `[가정]`입니다.

**조건 깜짝 퀘스트 10종 (v14, D-107)** — 일반 깜짝과 **같은 후보 풀**에 들어갑니다. 주사위는 한 번(`quest_surprise_chance` 0.5)이고 `floor(r ÷ 확률 × 후보 수)`로 고르는 식도 그대로입니다. 후보 순서는 일반 10개(`sort_order` 21~30) 다음에 조건 깜짝(31~40)이라, 조건이 많이 맞는 사용자는 조건 깜짝이 더 자주 나옵니다. 판정은 그날 **줄을 만드는 순간의 상태**로 한 번만 하고 저장하며, 그 뒤에 조건이 바뀌어도 그대로입니다. 대상 몬스터가 여럿 맞으면 아래 기준으로 하나를 고르고, 같으면 id가 작은 쪽입니다.

| 코드 | 이름 | 등장 조건 | 해야 할 일 (목표) | 대상 · 고르는 기준 |
| --- | --- | --- | --- | --- |
| `COND_LONELY` | 외로운 {이름} | 쓰다듬기를 **3일 이상** 못 받은 몬스터가 있음 (`affection_action` PET 날짜, 한 번도 없으면 `acquired_at`) | 그 몬스터 쓰다듬기 (1) | 가장 오래 못 받은 몬스터 |
| `COND_GLOOMY` | 시무룩한 {이름} | 호감도 단계 `LOW`(30 미만)인 몬스터가 있음 | 그 몬스터에게 **쿠키** 1번 (1) | 호감도가 가장 낮은 몬스터 |
| `COND_ONE_STEP` | {이름}, 한 걸음만 더 | 진화까지 **1레벨 남은** 몬스터(Lv.9 · 19)가 있음 | 그 몬스터에게 물약 먹이기 (1) | 레벨이 가장 높은 몬스터 |
| `COND_HEAVY_WALLET` | 지갑이 무거워요 | 보유 골드 **300G 이상** | 물약 1개 사기 (1) — `POTION_S` · `POTION_M` · `POTION_L` | 없음 |
| `COND_EMPTY_SPOT` | 빈자리가 쓸쓸해요 | 필드 몬스터가 **5마리 미만** + 가방에 몬스터가 있음 | 가방 몬스터를 필드로 꺼내기 (1) | 없음 |
| `COND_PARTNER_TODAY` | 오늘의 파트너 | 몬스터 **3마리 이상** + 파트너가 된 적 없는 몬스터가 있음 | 파트너가 된 적 없는 몬스터를 파트너로 지정 (1) | 없음 |
| `COND_UNKNOWN_SHADOW` | 미지의 그림자 | 연 카테고리에 **아직 못 만난 종**이 있음 | 그 카테고리 상세 열기 (1) — `GET /dex/categories/{code}` | 카테고리 (못 만난 종이 가장 많은 쪽) |
| `COND_PARTNER_WORD` | {이름}의 한마디 | 파트너가 **3일 이상** 말 걸기를 못 받음 (`talk_log`, 기록이 없으면 `acquired_at`) | 파트너에게 말 걸기 (1) | 지금의 파트너 |
| `COND_FAMILY` | 한 가족 사진 | 같은 카테고리 몬스터가 **필드에 3마리 이상** | 그 카테고리 몬스터 **서로 다른 3마리** 쓰다듬기 (3, 오늘 쓰다듬기 기록에서 셈) | 카테고리 (필드에 가장 많은 쪽) |
| `COND_UNLOCK` | 새 땅을 열어요 | 안 쓴 해금권이 **1장 이상** | 새 카테고리 열기 (1) — `POST /categories/{code}/unlock` | 없음 |

- 임계값(3일 · 300G · 5마리 · 3마리)은 설정 `quest_cond_*` 5개입니다 — 베타에서 조정합니다. 조건에 안 맞는 날은 그 후보를 뺄 뿐이며, 못 한 것을 벌하는 문구는 쓰지 않습니다.
- 대상 지정 퀘스트는 **그 몬스터(또는 카테고리)에게 한 것만** 셉니다. 다른 몬스터에게 한 쓰다듬기 · 쿠키 · 물약은 일일 퀘스트 등 원래 효과만 있고 이 퀘스트는 오르지 않습니다.
- 기획서 4-5의 12종 중 「위로의 쓰다듬기」(오늘 탐색 꽝 2번)는 뺐습니다 — 조건을 아침 판정 때 알 수 없어서(D-107). 「번쩍 들어올리기」는 일반 깜짝 `SURPRISE_DRAG_TWO`(필드 2마리 이상)와 같아 새로 만들지 않았습니다.
- 이벤트: `MonsterFed`(쿠키 · 물약 구분) · `MonsterMoved`(도착지) · `PartnerSet`(처음 파트너가 된 몬스터인지) · `DexViewed`(카테고리) · `MonsterTalked` · `AffectionGiven` · 새 `CategoryUnlocked`로 진행합니다.
- 목표에 닿는 순간 **선물함에 3G 선물**이 생깁니다 (`source: "QUEST_SURPRISE"`, 제목 = 퀘스트 이름, 받을 때 원장 `QUEST_SURPRISE`).
- **세지 않는 곳 (D-105)**: 월간 배지(그달 20개)와 업적 `QUEST_DONE`에는 깜짝 완료를 넣지 않습니다. 완벽한 하루 · 한 주도 일일 · 주간만 봅니다.

### GET /quests/badges — 월간 배지 보관함 (v11)

```json
// 응답 200
{ "badges": [ { "month": "2026-11", "earnedAt": "2026-11-20T21:03:00+09:00" } ] }
```

- **받은 달만**, 최신순. 없으면 `"badges": []`. 놓친 달은 빈칸으로도 보여 주지 않습니다 (기획 원칙 "실패 비처벌").
- 배지 그림은 앱이 `month`로 고릅니다.

| 코드 | 목표 | 계산 (이번 주) |
| --- | --- | --- |
| `WEEKLY_ATTEND` | 4 | 출석한 날 수 (`POST /me/attendance`). 연속 필요 없음 |
| `WEEKLY_GOOD_DAYS` | 2 | **첫 제출** 성실도가 `quest_weekly_rate_threshold`(80) 이상인 날 수. 다시 체크(`PUT`)는 반영되지 않습니다 — 통계 그래프(최신 값)와 다를 수 있습니다 |
| `WEEKLY_CATEGORIES` | 3 | 첫 제출에서 "했어"인 습관의 서로 다른 카테고리 수 |

**판정**

| 코드 | 언제 +1 | 세지 않는 것 |
| --- | --- | --- |
| `DAILY_CHECKIN` | 체크인 **첫 제출** (`POST /checkins/today`) — 결과 무관 (전부 "못했어"여도) | 다시 체크 (`PUT`) |
| `DAILY_PET` | 쓰다듬기가 기록됐을 때 (몬스터마다 하루 첫 쓰다듬기 — 호감도가 최대라 `gain` 0이어도) | 409로 거절된 쓰다듬기 · 놀아주기 · 끌기 |
| `DAILY_TIMER` | 타이머가 끝나 기록이 생겼을 때 (`STOPPED` — 직접 끝냄 · 최대 시간 · 습관 그만둠). 자유 모드 · 뽀모도로 · 분 무관 | 일시정지 · 이어서 |
| `DAILY_TALK` | `GET /monsters/{id}/line` 성공 | 404 |

**체크인 응답과의 관계 (v10)**: `POST /checkins/today` 응답의 `gold`(지갑 잔액)에는 "오늘의 기록" 퀘스트 골드가 들어 있지 않습니다 — 선물함으로 가므로. 그래서 `gold` = 이전 잔액 + `goldEarned`입니다. (v8 ~ v9에서는 퀘스트 골드 3이 더 들어 있었습니다)

## 11. 선물함 (v10)

퀘스트 계열 보상(일일 · 주간 · 월간 배지 · 업적 · 깜짝)은 지갑 · 가방에 바로 들어가지 않고 **선물함에 한 줄씩 쌓였다가, 사용자가 받을 때** 들어갑니다. 사용자가 직접 한 요청의 결과로 보이는 보상(체크인 · 레벨업 · 기간 보너스 · 목표 · 탐색 중복 골드)은 지금처럼 즉시 지급합니다 (D-89).

- 선물은 **같은 출처에서 한 번만** 생깁니다 (예: 같은 퀘스트가 두 번 완료 처리돼도 하나).
- 금액은 선물이 생길 때 고정됩니다. **유효기간은 없습니다.**
- 받으면 골드는 원장에 **출처와 같은 사유**(예: `QUEST_DAILY`)로 적립됩니다 (`ref_id` = 선물 id). 그래서 퀘스트로 번 골드를 지금처럼 셀 수 있습니다.
- 받은 선물은 목록에 나오지 않습니다.
- `quest_enabled`를 꺼도 이미 생긴 선물은 받을 수 있습니다.

### GET /gifts — 받지 않은 선물

```json
// 응답 200
{
  "gifts": [
    { "id": 42, "source": "QUEST_WEEKLY", "title": "주 4일 출석", "gold": 5, "itemCode": null, "itemName": null, "quantity": 0, "createdAt": "2026-11-26T09:12:00+09:00" },
    { "id": 41, "source": "QUEST_DAILY",  "title": "오늘의 기록", "gold": 3, "itemCode": null, "itemName": null, "quantity": 0, "createdAt": "2026-11-26T08:01:00+09:00" }
  ]
}
```

- **받지 않은 선물만**, 최신순. 비었으면 `"gifts": []`. 페이지 나눔 없음.
- `source`: `QUEST_DAILY` · `QUEST_WEEKLY` · `QUEST_MONTHLY`(v11, 월간 배지 성실볼) · `QUEST_ACHIEVEMENT`(v12, 업적 골드 — 제목 예 "업적: 기록하는 모험가") · `QUEST_SURPRISE`(v13, 깜짝 퀘스트 3G — 제목 예 "오늘은 둘이서") (다음 판에서 늘어남). 앱은 아이콘 고르기에만 씁니다.
- 아이템 선물이면 `itemCode` · `itemName` · `quantity`가 채워집니다 (예: `"itemCode": "BALL", "itemName": "성실볼", "quantity": 1`). 골드와 아이템이 함께 있을 수도 있습니다.

### POST /gifts/{giftId}/claim — 받기

- 헤더 `Idempotency-Key` 필수. 본문 없음. `businessDate`는 받지 않습니다 (날짜에 묶인 행동이 아님 — 어제 선물도 오늘 받음).

```json
// 응답 200
{
  "claimedCount": 1,
  "goldReceived": 5,
  "items": [],
  "gold": 345,
  "ballCount": 2
}
```

- `goldReceived` · `items`(`[{ "itemCode": "BALL", "quantity": 1 }]`) = 이번에 받은 것. `gold` · `ballCount` = 받은 뒤 지갑 잔액 · 가방의 볼 개수 (`GET /me/status`와 같은 이름 — 상단 바를 바로 고칠 수 있게).
- 404 `NOT_FOUND`: 없는 선물 · 남의 선물.
- 409 `GIFT_ALREADY_CLAIMED`: 이미 받은 선물을 **새 요청**으로 다시 받음 (다른 기기 · 화면을 새로 불러오지 않고 다시 누름). 앱은 "이미 받은 선물이에요"를 보여 주고 목록을 다시 불러옵니다. 같은 `Idempotency-Key`로 다시 보낸 요청은 409가 아니라 첫 응답(200)을 그대로 받습니다 (공통 규칙).
- 두 요청이 동시에 와도 한 번만 받습니다 (늦은 쪽은 409).

### POST /gifts/claim-all — 모두 받기

- 헤더 `Idempotency-Key` 필수. 본문 없음. 응답 모양은 받기와 같고 `claimedCount` = 받은 개수, `goldReceived` · `items`는 합계입니다.
- 받을 선물이 없으면 **200 `claimedCount: 0`** (오류 아님).

## 12. 업적 · 칭호 (v12)

업적은 **한 번 받으면 끝인 단계형 목표**입니다 (연속일 조건 없음 — 쉬어도 쌓인 값이 줄지 않음). 기준을 넘으면 그 단계의 **칭호를 바로** 받고, 골드가 있는 단계는 **선물함에 선물**이 생깁니다 (D-89). 칭호 선택 기능은 없고, 가장 최근에 받은 칭호 1개가 자동으로 표시됩니다 (D-83).

### GET /achievements — 업적 목록

```json
// 응답 200
{
  "enabled": true,
  "displayTitle": "꾸준한 기록가",
  "achievements": [
    {
      "code": "CHECKIN_DAYS",
      "name": "체크인 누적 일수",
      "hidden": false,
      "current": 34,
      "stages": [
        { "stage": 1, "threshold": 1,   "title": "첫 기록",         "gold": 0,   "achievedAt": "2026-10-12T21:03:00+09:00" },
        { "stage": 2, "threshold": 7,   "title": "기록하는 모험가", "gold": 20,  "achievedAt": "2026-10-19T21:10:00+09:00" },
        { "stage": 3, "threshold": 30,  "title": "꾸준한 기록가",   "gold": 40,  "achievedAt": "2026-11-29T20:55:00+09:00" },
        { "stage": 4, "threshold": 100, "title": "기록의 달인",     "gold": 100, "achievedAt": null }
      ]
    }
  ]
}
```

- 업적은 아래 표 순서, 단계는 낮은 것부터. `current` = 지금 값 (완벽한 하루 · 한 주는 0 또는 1). `achievedAt`이 `null`이면 아직 — 아직인 단계의 칭호 이름도 보여 줍니다.
- **이 조회에서 29종을 모두 판정**합니다 — 이 요청 안에서 새로 받은 단계가 바로 보이고, 골드가 있으면 선물이 생깁니다 (`GET /me/status`의 `hasGift`).
- `quest_enabled` false면 `{ "enabled": false, "displayTitle": null, "achievements": [] }`이고 판정도 멈춥니다. 이미 받은 기록은 남아 있다가 다시 켜면 그대로 보입니다.

| 코드 | 업적 | 단계 (기준값) | 세는 것 |
| --- | --- | --- | --- |
| `CHECKIN_DAYS` | 체크인 누적 일수 | 1 / 7 / 30 / 100 | 체크인한 날 수 (첫 제출) |
| `ATTEND_DAYS` | 출석 누적 일수 | 7 / 30 / 100 / 365 | 출석한 날 수 (`POST /me/attendance`) |
| `PET_COUNT` · `PLAY_COUNT` | 쓰다듬기 · 놀아주기 누적 | 10 / 50 / 200 | 기록된 쓰다듬기 · 놀아주기 수 (몬스터마다 하루 1번) |
| `DRAG_COUNT` | 끌어 옮기기 누적 | 20 / 100 | 기록된 끌기 수 (`gain` 0도 셈, 몬스터마다 하루 1번) |
| `DEX_COUNT` | 도감 수집 | 5 / 10 / 20 / 28(전 종) | 가진 종 수 (`dexCount`) |
| `QUEST_DONE` | 퀘스트 누적 완료 | 50 / 200 | 완료한 퀘스트 수 (일일 · 주간만 — 깜짝은 세지 않음, v13 D-105) |
| `MONTHLY_BADGES` | 월간 배지 수집 | 1 / 3 / 6 / 12 | 받은 월간 배지 수 |
| `PERFECT_DAY` | 완벽한 하루 | 1회 | 하루의 일일 퀘스트 중 **잠기지 않은 것**을 모두 완료 |
| `PERFECT_WEEK` | 완벽한 한 주 | 1회 | 한 주의 주간 퀘스트 중 **잠기지 않은 것**을 모두 완료 |
| `PERIOD_D7` · `PERIOD_D30` · `PERIOD_D100` | 일주일 · 한 달 · 백 일 기간 완주 | 각 1회 | 그 기간(D7 · D30 · D100)을 채운 습관 기간 수 (v15) |
| `FIRST_EXTEND` | 첫 연장 | 1회 | 연장한 기간(2번째 이후) 수 |
| `HABITS_FIVE` | 습관 5개 동시 진행 | 5개 | 습관 칸을 차지한 습관 수 — 진행 중 + 기간 완료 (한 번 받으면 유지) |
| `CATEGORY_LEVEL` | 카테고리 레벨 | Lv.10 / 20 | 열린 카테고리 중 가장 높은 레벨 (어느 카테고리든) |
| `CATEGORIES_OPEN` | 카테고리 전부 열기 | 6 | 열린 카테고리 수 |
| `BEST_FRIEND` | 절친 (호감도 최대) | 1 / 3 / 5 | 호감도 100인 몬스터 수 (지금 값) |
| `COOKIE_COUNT` | 간식 누적 | 10 / 50 | 쿠키로 호감도를 받은 기록 수 (몬스터마다 하루 1번) |
| `EVOLVE_FIRST` · `EVOLVE_FINAL` | 첫 진화 · 최종 진화 | 각 1 | 1차 진화 레벨(10) · 최종 진화 레벨(20) 이상인 몬스터 수 |
| `TALK_COUNT` | 말 걸기 누적 | 10 / 50 / 200 | 말 건 **몬스터 · 날 수** (같은 날 같은 몬스터는 1, v1.17 `talk_log`) |
| `DEX_CATEGORY_DONE` | 카테고리 도감 완성 | 1 / 3 / 6 | 그 카테고리의 종을 모두 가진 카테고리 수 |
| `EXPLORE_COUNT` | 탐색 누적 | 50 / 200 | 탐색 기록 수 (꽝 · 중복 포함) |
| `EXPLORE_MISS` | 풀숲 단골 | 10 | 꽝 기록 수 |
| `CAPTURE_ESCAPED` | 아쉬운 이별 | 1 | 포획에 실패해 놓친 기록 수 |
| `COMEBACK` | 돌아온 모험가 | 1 | 복귀 기록 수 (아래 「복귀」) |
| `HIDDEN_FRIENDS` | 몬스터 친구들 (히든) | 5 | 지금 필드에 있는 몬스터 수 (한 번 받으면 유지) |
| `HIDDEN_PET_MASTER` | 쓰다듬기 장인 (히든) | 5 | 하루에 쓰다듬기를 받은 서로 다른 몬스터 수의 최댓값 |

- 기준값 · 칭호 · 골드는 시드(`quest.achievement_stage`)에 있습니다. 골드는 체크인(7 · 30 · 100일 — 20 · 40 · 100G)과 도감(5 · 10 · 20 · 28종 — 20 · 30 · 60 · 100G)만, 나머지는 칭호만입니다.
- **언제 판정하나**: 체크인 첫 제출 · 출석 · 쓰다듬기 · 놀아주기 · 끌기 · 도감에 새 종(포획 · 스타터) · 퀘스트 완료 · 월간 배지 뒤에 관련 업적을, `GET /achievements` 때 전부.
- **이 기능 전 기록도 셉니다** — 처음 판정할 때 이미 넘은 단계를 한꺼번에 받습니다 (골드 단계마다 선물 1개). 한꺼번에 받으면 가장 높은 단계의 칭호가 표시됩니다.
- **완벽한 하루 · 한 주의 잠금**: 오늘 · 이번 주는 지금 잠긴 퀘스트(`NO_TIMER_HABIT` · `NOT_ENOUGH_CATEGORIES`)를 빼고 판정합니다. 지난 기간은 잠금 여부가 남아 있지 않아 **그 기간 퀘스트가 모두 완료**된 경우만 인정합니다.
- `displayTitle` = 받은 단계 중 받은 시각이 가장 늦은 것의 칭호 (같으면 나중에 기록된 것). 없으면 `null`.
- **히든 업적 (v15)**: `hidden: true`인 업적은 **받은 단계가 하나도 없으면 목록에서 빠집니다** (이름 · 기준값도 안 보임). 받으면 `hidden: true`로 목록에 나타나고, 그때부터 단계 · 칭호가 보입니다.
- **새 업적은 골드가 없습니다** (칭호만). 복귀의 하급 물약만 선물로 갑니다.
- **새 업적을 판정하는 때 (v15)**: 기간을 채울 때 · 습관을 더하거나 연장할 때 · 카테고리를 열 때 · 체크인 첫 제출 · 쓰다듬기 · 쿠키 · 말 걸기 · 필드 이동 · 레벨이 오를 때 · 도감에 새 종 · 탐색 결과 · 포획 결과에 관련 업적을, `GET /achievements` 때 전부.
- **이 기능 전 기록도 셉니다** (복귀는 제외 — 아래).

### 돌아온 모험가 (v15) — 반복 보상
- **조건**: 그날 **첫 출석**(`POST /me/attendance`)을 할 때 (체크인은 안 해도 됨), 마지막 출석(오늘 이전) 뒤 접속하지 않은 날이 `quest_comeback_absent_days`(7)일 이상이고, 지난 복귀 보상으로부터 `quest_comeback_cooldown_days`(30)일이 지났을 때. 출석 기록이 없던 사용자(처음)는 해당 없음.
- **보상**: 업적 `COMEBACK`(칭호 「돌아온 모험가」)은 **처음 한 번**, **하급 물약 1개는 복귀할 때마다** 선물함으로 (`GET /gifts`, 출처 `QUEST_ACHIEVEMENT`, 제목 「돌아온 모험가: 하급 물약」). 받기는 기존 선물 받기.
- **기록**: `quest.comeback_log`(사용자 · 돌아온 날 1줄). 이 기능 전에 돌아온 일은 **소급하지 않습니다** — 배포 뒤 첫 복귀부터 셉니다.
- 체크인 응답은 그대로이고, 새 선물은 `GET /me/status`의 `hasGift`로 알 수 있습니다.

## 에러 코드 목록

| 상태 | 코드 | 상황 |
| --- | --- | --- |
| 400 | `INVALID_REQUEST` | 값 형식·범위가 틀림 (필드별 이유는 `errors`) |
| 401 | `INVALID_TOKEN` | 토큰 없음·형식 오류·폐기됨 |
| 401 | `TOKEN_EXPIRED` | 액세스 토큰 만료 (재발급 시도) |
| 401 | `INVALID_CREDENTIALS` | 이메일·비밀번호 불일치 |
| 401 | `INVALID_PROVIDER_TOKEN` | 소셜 제공자 토큰 검증 실패 |
| 403 | `FORBIDDEN` | 본인 데이터가 아님 |
| 403 | `ONBOARDING_REQUIRED` | 온보딩 전 사용자 |
| 404 | `NOT_FOUND` | 대상 없음 (일반) |
| 404 | `NOT_DISCOVERED` | 도감에서 본 적 없는 종 |
| 404 | `CHECKIN_NOT_FOUND` | 오늘 제출 없이 수정 |
| 409 | `EMAIL_TAKEN` | 이메일 가입으로 이미 가입된 이메일 |
| 409 | `EMAIL_REGISTERED_WITH_OTHER_METHOD` | 다른 가입 방법으로 가입된 이메일 (`provider` 포함) |
| 409 | `ALREADY_ONBOARDED` | 이미 온보딩 완료 |
| 409 | `ALREADY_DONE_TODAY` | 오늘 이미 쓰다듬기·놀아주기 · 이미 쿠키를 먹은 몬스터 · 호감도 최대인 몬스터에게 쿠키 (쿠키는 쓰이지 않음, v13) |
| 409 | `ALREADY_SUBMITTED` | 오늘 체크인 이미 제출 |
| 409 | `NO_ACTIVE_HABIT` | 체크인 대상 습관 없음 |
| 409 | `CHECKIN_REQUIRED` | 체크인 전 탐색·대사 요청 |
| 409 | `ENCOUNTER_CLOSED` | 포획할 수 없는 등장 |
| 409 | `BUSINESS_DATE_CHANGED` | 요청의 날짜가 서버 오늘과 다름 |
| 409 | `HABIT_NOT_ENDED` | 기간을 채우지 않은 습관 연장 |
| 409 | `HABIT_ALREADY_STOPPED` | 이미 그만둔 습관 |
| 409 | `ALREADY_OPENED` | 이미 연 카테고리 |
| 409 | `GOAL_COMPLETED` | 완료한 목표 변경 |
| 409 | `GOAL_PERIOD_ENDED` | 기간이 끝난 목표 변경 |
| 409 | `GOAL_TOO_EARLY` | 등록한 날 목표 완료 |
| 409 | `REQUEST_IN_PROGRESS` | 같은 중복 방지 키의 요청 처리 중 |
| 409 | `TIMER_ALREADY_RUNNING` | 같은 습관에 끝나지 않은 타이머가 있음 · 다른 습관 타이머가 도는 중 (`timerId`, v6) |
| 409 | `TIMER_NOT_RUNNING` | 이미 끝난 타이머 (`endReason`, v6) |
| 409 | `GIFT_ALREADY_CLAIMED` | 이미 받은 선물을 새 요청으로 다시 받기 (v10) |
| 422 | `IDEMPOTENCY_KEY_REUSED` | 같은 키에 다른 본문 |
| 422 | `NOT_ENOUGH_GOLD` | 골드 부족 |
| 422 | `NO_ITEM` | 물약 없음 |
| 422 | `NO_BALL` | 성실볼 없음 |
| 422 | `MAX_LEVEL` | 몬스터 최대 레벨 |
| 422 | `FIELD_LIMIT` | 필드 몬스터 수 제한 |
| 422 | `NO_EXPLORE_LEFT` | 탐색 기회 없음 |
| 422 | `NO_TICKET` | 카테고리 해금권 없음 |
| 422 | `CATEGORY_LOCKED` | 열지 않은 카테고리에 습관 추가 |
| 422 | `HABIT_LIMIT` | 습관 5개 초과 |
| 422 | `LAST_HABIT` | 마지막 남은 습관 그만두기 |
| 422 | `GOAL_SLOT_FULL` | 목표 슬롯 초과 |
| 422 | `NOT_TIMER_HABIT` | 분 단위 시간 습관이 아님 · 진행 중이 아닌 습관(그만둠 · 기간 완료) (v6) |
| 429 | `AI_RATE_LIMITED` | 하루 AI 해석 호출 한도 초과 (v6) |

## DB·시드에 반영할 것

**v15 → 스키마 · 시드 v1.18 (반영함, 12-03)**
- [x] `quest.achievement_def`에 `is_hidden` (히든은 받기 전엔 목록에서 뺌)
- [x] `quest.comeback_log` 새로: 사용자 · 돌아온 날 1줄 (`user_id` → `identity.users`, `(user_id, returned_on)` 유니크, 접속하지 않은 날 ≥ 1) — 복귀 쿨다운 · 선물 출처 번호(`COMEBACK-<id>`)
- [x] 시드: 업적 19종 · 단계 28개 (골드 0, 히든 2종) · 설정 `quest_comeback_absent_days` 7 · `quest_comeback_cooldown_days` 30
- 이미 만든 DB는 `backend/db/migrate-v1.18.sql`을 한 번 실행 (기존 데이터는 바꾸지 않음 — 새 업적은 서버가 처음 판정할 때 지난 기록으로 받음)

**v14 → 스키마 · 시드 v1.17 (반영함, 12-02)**
- [x] `quest.user_quest`에 `target_user_monster_id` · `target_category_code` (둘 다 NULL 가능, 다른 스키마 FK 없음)
- [x] `monster.partner_log`(몬스터당 한 줄 — 파트너가 된 적 있는 몬스터) · `monster.talk_log`(몬스터 · 날짜당 한 줄 — 말 걸기 날짜). 둘 다 `monster.user_monster` FK
- [x] 시드: 조건 깜짝 퀘스트 10개 (kind `CONDITIONAL`, 각 3G, `sort_order` 31~40, 제목의 `{name}`은 서버가 채움) · 설정 `quest_cond_lonely_days` 3 · `quest_cond_partner_quiet_days` 3 · `quest_cond_gold` 300 · `quest_cond_field_below` 5 · `quest_cond_family_size` 3
- 이미 만든 DB는 `backend/db/migrate-v1.17.sql`을 한 번 실행 (기존 데이터는 바꾸지 않고, 지금 파트너인 몬스터만 `partner_log`에 한 줄씩 넣음)

**v13 → 스키마 · 시드 v1.16 (반영함, 12-02)**
- [x] `shop.item_effect`에 `AFFECTION` · `shop.shop_item`에 `COOKIE`(10G, 효과 `AFFECTION` 2, 순서 = 물약 다음 · 성실볼 앞 — 성실볼 순서는 4 → 5)
- [x] `monster.affection_action.action_type`에 `FEED` (하루 1회는 기존 기본 키)
- [x] `quest.user_quest_target` 새로: 깜짝 퀘스트가 "서로 다른 몬스터"를 센 몬스터만 적음 (지금은 말 걸기 3마리). 다른 스키마(monster) FK는 걸지 않음
- [x] 시드: 깜짝 퀘스트 10개 (kind `SURPRISE`, 각 3G) · 설정 키 `affection_feed_gain` 2 · `quest_surprise_chance` 0.5 (주 상한 키는 만들지 않음)
- [x] 원장 사유 · 선물 출처 `QUEST_SURPRISE` (`source_ref` = `user_quest.id`, 원장 `ref_id` = 선물 id)
- 이미 만든 DB는 `backend/db/migrate-v1.16.sql`을 한 번 실행 (기존 데이터는 바꾸지 않음)

**v12 → 스키마 · 시드 v1.15 (반영함, 11-29)**
- [x] `quest.achievement_def`(업적 — 코드 · 이름 · 순서) · `quest.achievement_stage`(단계 — 기준값 · 칭호(서로 다름) · 골드) · `quest.user_achievement`(사용자 · 업적 · 단계 1줄, 같은 단계 두 번 불가, 트리거로 수정 금지)
- [x] 원장 사유 · 선물 출처 `QUEST_ACHIEVEMENT` (`source_ref` = `user_achievement.id`, 원장 `ref_id` = 선물 id)
- [x] 시드: 업적 10종 · 28단계 (골드 합 370G)
- 이미 만든 DB는 `backend/db/migrate-v1.15.sql`을 한 번 실행 (기존 데이터는 바꾸지 않음)

**v11 → 스키마 · 시드 v1.14 (반영함, 11-26)**
- [x] `quest.user_month`: 사용자 · 월(1일) 1줄 — 완료 수(카운터) · 배지 받은 시각(트리거로 한 번만)
- [x] 선물 출처 `QUEST_MONTHLY` (`source_ref` = `user_month.id`, 볼만 — 원장 사유 없음)
- [x] 설정 키 `quest_monthly_target` 20 · `quest_monthly_ball_reward` 1
- 이미 만든 DB는 `backend/db/migrate-v1.14.sql`을 한 번 실행 (기존 데이터는 바꾸지 않음)

**v10 → 스키마 v1.13 (반영함, 11-26) · 시드 변경 없음**
- [x] `gift` 스키마: `gift.gift_source`(출처 코드 — `QUEST_DAILY` · `QUEST_WEEKLY`) · `gift.gift`(사용자 · 출처 · 출처 번호 · 제목 · 골드 · 아이템 · 개수 · 만든 시각 · 받은 시각, `UNIQUE(출처, 출처 번호)`, 빈 선물 금지)
- [x] 트리거: 만든 뒤 내용 수정 금지 · 받은 시각은 한 번만 (되돌리기 금지)
- [x] 원장 `QUEST_DAILY` · `QUEST_WEEKLY`의 `ref_id` = `gift.gift.id` (전: `user_quest.id`)
- [x] 사용자 잠금 순서 맨 앞에 gift(받기만) — 퀘스트 경로는 gift에 새 행만 넣음
- [x] verify: 가방 대사 S-12 = 구매 + 받은 선물 − 소모, 선물 검사 · S-33 ~ S-36
- 이미 만든 DB는 `backend/db/migrate-v1.13.sql`을 한 번 실행 (옛 방식 퀘스트 골드 원장 줄이 있으면 멈춤)

**v9 → 스키마 · 시드 v1.12 (반영함, 11-25)**
- [x] 원장 사유 `QUEST_WEEKLY` (`ref_id` = `user_quest.id`)
- [x] 시드: 주간 퀘스트 3개 (`WEEKLY_ATTEND` 4 · `WEEKLY_GOOD_DAYS` 2 · `WEEKLY_CATEGORIES` 3, 각 5G) · 설정 키 `quest_weekly_rate_threshold` 80
- 이미 만든 DB는 `backend/db/migrate-v1.12.sql`을 한 번 실행

**v8 → 스키마 v1.11 · 시드 v1.11 (반영함, 11-25)**
- [x] `quest` 스키마: `quest.quest_def`(퀘스트 마스터 — 보상 · 목표 횟수) · `quest.user_quest`(사용자 · 기간 · 퀘스트 1행, 유니크)
- [x] 원장 사유 `QUEST_DAILY` (`ref_id` = `user_quest.id`)
- [x] 시드: 일일 퀘스트 4개 · 설정 키 `quest_enabled` true
- [x] 사용자 잠금 순서 끝에 `quest` (`… → wallet → quest`, D-87)
- 이미 만든 DB는 `backend/db/migrate-v1.11.sql`을 한 번 실행

**v7 → 스키마 v1.10 · 시드 v1.10 (반영함, 11-25)**
- [x] `monster.affection_action.action_type`에 `DRAG` (하루 1회는 기존 기본 키)
- [x] 설정 키 `affection_drag_gain` 1
- 이미 만든 DB는 `backend/db/migrate-v1.10.sql`을 한 번 실행

**v6 → 스키마 v1.9 · 시드 v1.9 (반영함, 11-04)**
- [x] `habit.habit_checkin`: `evidence` · `rewarded_evidence`(불변, 수정 금지 트리거) · `score_capped`
- [x] `habit.habit_timer` 새로: 습관마다 끝나지 않은 것 1개 · 도는 것은 사용자당 1개(고유 인덱스 2개), 상태-시각 일치 제약, `end_reason` USER · MAX_DURATION · HABIT_STOPPED
- [x] `ai.daily_call_count` 새로: 사용자 · 날짜 1행
- [x] 설정 키 8개: `self_report_max_score` 20 · `exp_coef_ratio` 1.0 · `exp_coef_range` 0.9 · `exp_coef_binary` 0.8 · `exp_coef_verified` 1.2 · `timer_max_minutes` 240 · `ai_daily_call_limit` 60 · `ai_min_confidence` 0.6
- 이미 만든 DB는 `backend/db/README.md` v1.9의 SQL을 한 번 실행

**v1 → v5**

**설정값 (`config.balance_config`)**
- [ ] `day_boundary_hour`: 4 → **0**
- [ ] `category_max_level`: 7 → **20**
- [ ] `period_completion_rate` **삭제** (채운 날 수 방식으로 대체)
- [ ] `period_reset_days` **삭제** (오래 접속하지 않아도 채운 날 유지)
- [ ] `capture_rate` 유지 (희귀도별 0.8/0.6/0.4)
- [ ] 탐색 가중치 키 추가: 희귀도별 등장 가중치, 안 가진 종 가중치 배수 (시작값은 튜닝 대상)
- [ ] `duplicate_gold`(15) 설명 변경: 가진 종 등장 시 볼 없이 지급
- [ ] `explore_miss_rate`: **0.35** (베타에서 튜닝)

**마스터 데이터**
- [ ] 종 `unlock_level` 분산: 카테고리 7종 기준 1/3/6/9/12/15/18
- [ ] 종마다 실루엣 이미지 주소 추가 (도감 `UNKNOWN` 표시용)

**스키마**
- [ ] **출석 기록 테이블**: 날짜별 출석. 연속 일수(`habit_user.current_streak`)를 체크인 기준에서 출석 기준으로 변경
- [ ] **습관 상태·기간 기록**: `ACTIVE`/`ENDED`/`STOPPED` 상태, 연장마다 기간(시작일·기간 코드·목표값·채운 날 수)과 기간 중 반영 점수 합. 종료일 컬럼은 필요 없음
- [ ] **탐색 결과**: `DUPLICATE` 결과 추가(자동 골드), 포획 결과는 `CAPTURED`/`ESCAPED`
- [ ] **사용자별 종 도감 기록**: 사용자, 종, 처음 본 시각, 처음 잡은 시각(NULL 가능). (사용자, 종) 고유. 처음 잡은 시각이 있으면 `OWNED`, 처음 본 시각만 있으면 `SEEN`, 행이 없으면 `UNKNOWN`
  - `ENCOUNTER` 발생 시 처음 본 시각 기록(이미 있으면 유지)
  - 포획 성공, 스타터 지급(온보딩·카테고리 열기) 시 두 시각을 함께 기록
  - `dexCount`·`ownedCount`는 처음 잡은 시각이 있는 행 수
- [ ] **체크인 대사 저장**: 체크인 `revision`별 대사와 출처(LLM·TEMPLATE)
- [ ] **중복 요청 방지 키 저장**: 사용자, 메서드, 경로, 키, 본문 해시, 처리 상태, 결과(상태 코드·본문), 만료 시각
- [ ] **이메일 고유 제약**: 가입 방법과 관계없이 이메일은 한 계정에만 (소셜 이메일이 없으면 NULL 허용)
- [ ] **차감 처리**: 골드·볼·물약은 조건부 UPDATE 또는 행 잠금. `CHECK(balance >= 0)` 위반은 422로 변환

**화면**
- [ ] 습관 기간 문구를 7일/30일/100일로 맞춤
- [ ] 도감: `OWNED`·`SEEN`은 이미지 그대로, `UNKNOWN`은 실루엣. 본 종과 가진 종을 구분하는 표시(예: 포획 마크) 필요

## 정해야 할 규칙

현재 남은 항목 없음. 탐색 가중치·꽝 확률은 베타에서 튜닝합니다. 검토 후 보류한 항목(이메일 선점, 초반 등장 후보)은 「API 명세 보류 항목」 문서를 봅니다.
