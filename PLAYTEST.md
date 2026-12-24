# 첫 환생 플레이 측정과 경제 조정

## 목적

첫 환생까지 걸리는 실제 시간을 재서 아래 기록표를 근거로 경제 수치를 조정한다. 자동 테스트는 로직만 확인하므로 실제 플레이 시간은 Studio와 휴대폰에서 직접 측정해야 한다. 대신 같은 규칙(`web/core.js`)을 쓰는 자동 시뮬레이션으로 기준값을 먼저 쟀다. (아래 "자동 시뮬레이션 결과" 참고)

현재 0환생 기준 최소 필요 코인은 1650이다. (곡괭이 1→2 50 + 가방 30→50 100 + 환생 1500) 안내 목표 보상 합계는 2660이다. (60 + 100 + 200 + 300 + 2000)

가방 강화 비용은 100 / 300 / 700 / 2000이다. (용량 50 / 80 / 120 / 200) 시뮬레이션에서 첫 환생 전에 선택 가방 강화를 모두 사면 환생 코인 1500을 모으는 시간이 크게 늘어나 비용을 낮췄다. (아래 참고)

환생 후에 들어가는 광산의 첫 방문 보상은 심층 500, 용암 3000, 빙하 2000 코인이다. 이 보상은 한 번만 받는다. 광산은 심층 환생 1회, 용암 환생 3회, 빙하 환생 5회에 열린다. (CHECKLIST.md 3번·13번과 같은 값)

## 측정 방법

1. PC와 휴대폰에서 각각 측정한다. Studio에서 할 때는 Output 창을 연다.
2. 저장이 없는 새 계정으로 접속한다. 기존 계정을 쓰면 DataStore에서 저장을 지우거나 새 테스트 계정을 만든다.
3. 캐릭터가 처음 스폰된 순간 타이머를 시작한다.
4. 안내 목표만 따라 플레이한다: 광물 3개 캐기 → 판매 → 곡괭이 강화 → 가방 강화 → 환생.
5. 첫 환생이 끝나면 Output의 `[DeepMine] <이름> 첫 환생: N분 N초 (채굴 N개, 판매 N개)`를 기록한다. 타이머와 5초 이상 차이가 나면 Output 값을 쓴다. 이 로그 형식은 CHECKLIST.md 1번과 같다.
6. 막힌 구간(강화 비용 모으기, 가방 가득 참, 환생 비용 모으기 등)이 있었다면 메모에 적는다.
7. Output에서 `[DeepMine][Progression] <이름> | funnel=...` 로그로 어느 단계에서 멉췄는지 확인한다. (아래 "단계별 진행 로그" 참고)

## 첫 3분 잔존율 측정

첫 3분 이탈이 실제로 줄었는지 확인하려면 새 계정의 첫 접속만 따로 모아 이전 빌드와 비교한다. 자동 시뮬레이션은 안내를 따르는 플레이어만 계산하므로 이탈률의 근거로 쓰지 않는다.

- **대상**: 저장이 없는 새 계정의 첫 접속. 180초 이상 플레이하면 "3분 잔존", 180초 전에 나가면 "3분 이탈"로 센다.
- **지표**: 3분 잔존율 = 3분 잔존 수 ÷ 새 계정 수, 3분 이탈률 = 3분 이탈 수 ÷ 새 계정 수. 함께 마지막 도달 단계(`join`, `first_mine`, `quest_*`)와 첫 채굴·첫 판매·튜토리얼 완료·첫 환생까지 걸린 시간을 적는다.
- **비교 방법**: 이전 빌드(튜토리얼 개선 전 `228875바이트` HUD 빌드)와 새 빌드를 같은 조건으로 비교한다. PC/휴대폰 비율과 모집 방식을 맞추고, 각 빌드에 10~20명을 목표로 한다. 표본이 작으면 큰 차이만 해석한다.
- **기록 방법**: `funnel=join`과 `funnel=leave`의 `seconds`를 읽어 `leave`의 `seconds >= 180`이면 3분 잔존으로 센다. `leave`의 마지막 `tutorial`, `quest` 값으로 어느 단계에서 나갔는지 적는다. `join`만 있고 `first_mine`이 없으면 첫 광물 전 이탈이다.
- **주의**: 테스터에게 정해진 시간까지 억지로 남으라고 하지 않는다. "안내 목표를 따라 자연스럽게 플레이하고, 그만두고 싶으면 그만둬도 된다"고만 안내한다.
- **게시 후**: Creator Hub의 리텐션·참여 지표와 아래 "Roblox 분석 이벤트"에서 단계별 도달·3분 생존을 함께 본다.

## 2일차 리텐션 (연속 접속 보상)

다시 접속할 이유를 만들기 위해 일일 보상에 연속 접속 안내와 7일 완주 보너스를 붙였다. 새 저장 필드나 새 버튼은 없다.

- 일일 보상을 받을 때 둘째 줄에 `내일 다시 오면 N일 연속 +N 코인`이 나온다. 다음 날 다시 오면 받을 보상을 미리 보여 주는 문구다.
- 7일, 14일처럼 7의 배수 연속째에는 `N일 연속 달성 보너스 +500 코인`이 붙고 코인이 500 더 오른다(`Config.DAILY_WEEK_BONUS`).
- 어제 일일 보상을 받은 계정으로 접속하면 약 6초 뒤 `N일 연속 출석 중! 오늘 일일 보상 +N 코인`이 나온다. 하루를 건너뛰면 이 안내가 나오지 않는다.
- 확인 방법: 어제 날짜로 `LastDaily`를 바꾼 저장 계정으로 접속하거나, 실제로 이틀에 나눠 플레이한다. Studio에서는 `os.time()`을 바꾸기 어려우므로 실제 날짜가 바뀐 계정이나 웹 미리보기의 저장 코드 도구로 `LastDaily`를 어제 값으로 맞춰 확인한다.

## 기록표

| 날짜 | 기기 / 해상도 | 계정 | 첫 환생 (Output) | 채굴 | 판매 | 메모 |
| --- | --- | --- | --- | --- | --- | --- |
|  |  |  |  |  |  |  |
|  |  |  |  |  |  |  |
|  |  |  |  |  |  |  |

## 단계별 진행 로그

새 계정으로 플레이하면 서버가 처음 도달한 진행 단계를 Output에 한 번씩 남긴다. 기록표의 메모와 함께 보면 어느 단계에서 플레이가 멉추는지 알 수 있다.

| 로그의 `funnel=` 값 | 뜻 |
| --- | --- |
| `join` | 접속. `tutorial`, `quest`, `rebirths`, `coins`로 어디서 이어서 시작하는지 보인다 |
| `first_mine` | 첫 광물을 캤다 |
| `quest_Mine` | 안내 목표 "광물 3개 캐기" 완료 |
| `quest_Sell` | 안내 목표 "판매소에서 광물 팔기" 완료 |
| `quest_Pickaxe` | 안내 목표 "곡괭이 강화하기" 완료 |
| `quest_Bag` | 안내 목표 "가방 강화하기" 완료 |
| `quest_Rebirth` | 안내 목표 "환생하기" 완료 (첫 환생) |
| `tutorial_skip` / `tutorial_complete` / `tutorial_done` | 튜토리얼 건너뛰기 / 완료 / 마지막 단계 진행 |
| `leave` | 접속 종료. 마지막 `tutorial`, `quest` 값이 남으므로 어디서 멉췄는지 보인다 |

예: `funnel=join`만 있고 `funnel=first_mine`이 없으면 첫 광물을 캐기 전에 나간 것이다. `funnel=quest_Mine`까지만 있고 `funnel=quest_Sell`이 없으면 판매 전에 멉준 것이다. `leave` 로그의 `seconds`가 짧고 `quest`가 특정 목표에 머물러 있으면 그 구간이 막힌 지점이다. 같은 단계는 한 번의 접속에서 한 번만 기록한다.

## Roblox 분석 이벤트

게시한 게임에서는 서버(`src/Main.lua`)가 같은 진행 단계를 Roblox `AnalyticsService`로도 보낸다. 분석 이벤트는 서버에서만, 게시한 게임에서만 기록된다. Studio에서는 기록되지 않고 Output 로그만 남는다. 분석 전송이 실패해도 게임 진행과 저장은 계속되고, 경고는 서버당 한 번만 남는다.

### 온보딩 퍼널

`AnalyticsService:LogOnboardingFunnelStepEvent`로 아래 7단계를 보낸다. Creator Hub의 Analytics > Funnel에서 단계별 도달과 이탈을 본다. 같은 사용자의 같은 단계는 한 번만 센다.

| 단계 | 이름 | 뜻 |
| --- | --- | --- |
| 1 | `Join` | 접속 |
| 2 | `FirstMine` | 첫 광물 채굴 |
| 3 | `QuestMine` | 안내 목표 "광물 3개 캐기" 완료 |
| 4 | `QuestSell` | 안내 목표 "판매소에서 광물 팔기" 완료 |
| 5 | `QuestPickaxe` | 안내 목표 "곡괭이 강화하기" 완료 |
| 6 | `QuestBag` | 안내 목표 "가방 강화하기" 완료 |
| 7 | `QuestRebirth` | 안내 목표 "환생하기" 완료(첫 환생) |

튜토리얼 건너뛰기·완료와 나가기는 퍼널 단계가 아니라 아래 사용자 이벤트로 남긴다. 건너뛴 플레이는 퍼널에서 조기 완료로 보이지 않는다.

### 사용자 이벤트

Creator Hub의 Analytics > Explore에서 본다. 두 이벤트 모두 사용자 필드 `CustomField01`·`CustomField02`·`CustomField03`을 쓴다.

| 이벤트 이름 | 값 | 사용자 필드 | 언제 보내나 |
| --- | --- | --- | --- |
| `DeepMineFunnelStage` | 이번 접속에서 흐른 초 | 01=단계(`join`, `first_mine`, `quest_*`, `tutorial_*`, `leave`), 02=튜토리얼 단계 Id, 03=목표 Id | 단계에 처음 닿을 때 접속 중 한 번 |
| `DeepMineFirstRebirth` | 계정 시작부터 첫 환생까지 누적한 플레이 초 | 없음 | 첫 환생 때 한 번 |

- **단계별 이탈**: `DeepMineFunnelStage`를 `CustomField01`(단계)로 나눠 사용자 수를 본다. `leave`의 사용자 수와 필드 02·03을 보면 어느 튜토리얼 단계·목표에서 나갔는지 알 수 있다.
- **3분 잔존**: `leave` 이벤트의 값이 180 이상인 사용자 수를 `join` 사용자 수로 나눈다.
- **첫 환생 시간**: `DeepMineFirstRebirth` 값의 평균·중앙값을 본다. 값은 여러 번 접속해 쌓은 실제 플레이 시간이며, 첫 환생을 여러 번 하지 않아 사용자당 한 번만 들어간다. 이벤트 수는 첫 환생에 성공한 사용자 수다.

### 확인 방법

1. 게임을 게시한 뒤 새 계정으로 접속해 첫 환생까지 진행한다.
2. Creator Hub의 Analytics에서 Funnel의 `Join`→`QuestRebirth` 단계와 Explore의 두 이벤트를 확인한다. 분석 화면에는 최대 24시간 뒤에 나타날 수 있다.
3. Studio에서는 Output의 `[DeepMine][Progression]` 로그가 그대로 나오는지, 분석 전송 실패 경고가 게임을 막지 않는지만 본다.

## 조정 방법

- 목표 시간은 팀에서 정한다. 예를 들어 첫 환생 목표를 10분으로 잡았다면, 15분 이상 걸린 판은 병목을 먼저 찾는다.
- 병목이 보이면 `src/GameConfig.lua`의 수치 하나만 바꾸고 `python3 build.py`로 다시 빌드한다.
- 수치를 바꾼 뒤에는 아래 자동 확인 명령을 다시 돌린다. 이 명령은 이 작업 환경에서만 실행한다.
- 조정한 뒤 같은 조건으로 다시 측정해 기록표에 줄을 추가한다.

### 조정 지점

| 증상 | 바꿀 값 (`src/GameConfig.lua`) |
| --- | --- |
| 광물을 팔아 모으는 코인이 적다 | `Config.ORES`의 `Value` |
| 광물이 너무 쉽거나 어렵게 깨진다 | `Config.ORES`의 `Health` |
| 곡괭이 강화가 느리다 | `Config.PICKAXE_UPGRADES`의 `Cost` |
| 가방이 금방 찬다 | `Config.BAG_UPGRADES`의 `Cost`, `Capacity` |
| 안내·반복 목표 보상이 작다 | `Config.QUESTS`, `Config.REPEAT_QUESTS`의 `Reward`, `Count` |
| 첫 환생 비용이 크다 | `Config.REBIRTH_BASE_COST`, `Config.REBIRTH_COST_STEP` |
| 환생 보상이 작다 | `Config.REBIRTH_VALUE_BONUS` |
| 오프라인 보상이 크거나 작다 | `Config.OFFLINE_MIN_SECONDS`, `OFFLINE_MAX_SECONDS`, `OFFLINE_BASE_PER_MINUTE`, `OFFLINE_PER_REBIRTH` |
| 일일 보상이 크거나 작다 | `Config.DAILY_REWARD`, `DAILY_STREAK_BONUS`, `DAILY_STREAK_CAP`, `DAILY_REBIRTH_BONUS` |
| 자동 채굴이 너무 빠르거나 느리다 | `Config.AUTO_MINE_BASE_INTERVAL`, `AUTO_MINE_INTERVAL_STEP` |
| 수동 채굴이 너무 빠르거나 느리다 | `Config.MINE_COOLDOWN`, `Config.MINE_COOLDOWN_MIN`, `Config.SHOP_MINE_COOLDOWN_PER_LEVEL` |
| 오프라인 혜택이 세거나 약하다 | `Config.SHOP_OFFLINE_PER_LEVEL` |
| 환생 상점 가격이 세거나 싸다 | `Config.REBIRTH_SHOP`의 `BaseCost`, `CostStep`, `MaxLevel` |
| 광산 첫 방문 보상이 크거나 작다 | `Config.MINE_FIRST_VISIT_REWARDS` |
| 광산을 여는 환생 횟수가 높거나 낮다 | `src/Main.lua`의 `AREA_DEFS`에 있는 `Required` |

새 광산에 나오는 광물 범위는 `src/Main.lua`의 `AREA_DEFS`에 있는 `MinDepth`, `TierBase`, `TierRowDiv`로 정한다. 광물별 확률은 `Config.ORES`의 `Chance`다. 이 값들을 바꾸면 CHECKLIST.md 3번·13번의 확인 항목과 수치도 함께 고친다.

## 자동 시뮬레이션 결과

`tests/playtest_sim.js`는 `web/core.js`로 저장이 없는 새 게임을 시작해 안내 목표만 따라 첫 환생까지 진행한다. 실제 이동 시간은 고정 모델로 넣는다: 광산 입장 2초, 광물 사이 이동 0.55초, 판매 왕복 2.2초, 강화 왕복 1초, 환생 길게 누르기 1.2초. 씨앗 1~100번으로 100판을 돌린다.

두 가지 가방 정책을 잰다.

- **eager**: 가방이 가득 차고 코인이 있으면 다음 가방 강화를 산다. (초보자가 보이는 강화를 누르는 경우)
- **saver**: 안내 목표가 시키는 첫 가방 강화(100)만 사고, 나머지 코인은 환생에 모은다.

| 구분 | eager 평균 | eager 중앙값 | eager p90 | eager 최대 | saver 평균 | saver 최대 |
| --- | --- | --- | --- | --- | --- | --- |
| 현재 (가방 비용 100 / 300 / 700 / 2000) | 4분 14초 | 3분 28초 | 6분 16초 | 8분 28초 | 2분 08초 | 3분 17초 |

- 2026-12-23 현재 코드로 100판씩 다시 잰 값이다. eager·saver 모두 100판 모두 첫 환생에 성공했다.
- eager는 평균 4분 14초, p90 6분 16초, 최대 8분 28초이고 saver는 평균 2분 08초, 최대 3분 17초이다. 평균 기준으로 두 정책 모두 PLAYTEST 목표 예시(10분) 안에 들어온다.
- 분포: eager p10 2분 46초·최소 2분 42초, saver p10 1분 51초·최소 1분 50초. eager 평균 채굴·판매 260개, saver 119개.
- 가방 강화 비용은 100 / 300 / 700 / 2000, 용량은 50 / 80 / 120 / 200이다. (첫 강화 100은 안내 목표가 시키는 강화다.)
- 이전 표의 7분 55초 같은 수치는 `tests/playtest_sim.js`가 광물을 첫 줄부터 차례로 다시 캐도록 바뀌기(`b99c913`) 전 모델의 값이라 지금 조건과 다르다. 지금은 위 표를 기준으로 본다.
- 시뮬레이션은 이동 시간을 고정한 추정이다. 실제 플레이에서는 길 찾기, 손 조작, 휴대폰 터치, 다른 광물운에 따른 차이가 더 생긴다. 아래 기록표로 실제 값을 확인한다.

```bash
node tests/playtest_sim.js
node tests/playtest_sim.js --runs=100 --policy=eager
node tests/playtest_sim.js --json
```

## 자동 확인 명령

이 작업 환경에서만 실행한다. 수치를 바꾸면 테스트가 특정 수치를 기대하므로 실패할 수 있다. 실패하면 테스트 기대값도 함께 고친다.

```bash
cd tests && python3 make_run.py && /tmp/luau/luau run.lua
python3 build.py && git diff --exit-code -- DeepMine_PC_Mobile_Ore_Effects.rbxlx
node tests/playtest_sim.js
bash tests/run_web_tests.sh
```
