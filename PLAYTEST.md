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

게시한 게임에서는 서버(`src/Main.lua`)가 진행 단계와 수익화 결과를 Roblox `AnalyticsService`로도 보낸다. 분석 이벤트는 서버에서만, 게시한 게임에서만 기록된다. Studio에서는 기록되지 않고 Output 로그만 남는다. 분석 전송이 실패해도 게임 진행과 저장은 계속되고, 경고는 서버당 한 번만 남는다.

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
2. Creator Hub의 Analytics에서 Funnel의 `Join`→`QuestRebirth` 단계와 Explore의 진행·수익화 이벤트를 확인한다. 분석 화면에는 최대 24시간 뒤에 나타날 수 있다.
3. Studio에서는 Output의 `[DeepMine][Progression]` 로그가 그대로 나오는지, 분석 전송 실패 경고가 게임을 막지 않는지만 본다.

### 수익화 이벤트

패스 소유 확인, 영수증 처리, 지급 결과를 아래 세 이벤트로도 보낸다. Creator Hub의 Analytics > Explore에서 본다. 기존 사용자 필드를 그대로 쓴다: `CustomField01`은 분류, `CustomField02`는 대상과 시점, `CustomField03`은 결과다.

| 이벤트 이름 | 값 | 사용자 필드 | 언제 보내나 |
| --- | --- | --- | --- |
| `DeepMinePassCheck` | 소유 중이거나 체험 중이면 1, 아니면 0 | 01=`pass_check`, 02=`<패스>:<시점>` (예: `DoubleCoins:join`, `StarterPack:purchase`), 03=`owned` / `active` / `none` / `error` | 접속할 때, 패스 구매 완료 신호를 받을 때 |
| `DeepMineReceipt` | 지급한 코인 수. 중복·실패는 0 | 01=`receipt`, 02=`<ProductId>:<PurchaseId>`, 03=`granted` / `duplicate` / `save_failed` / `unknown_product` / `bad_amount` / `invalid_receipt` / `no_player` | 개발자 제품 영수증을 처리할 때 |
| `DeepMineGrant` | 2배 패스 활성화는 2, 곡괭이 외형 패스 활성화는 1, 지급 성공은 지급한 코인 수, 나머지는 0 | 01=`grant`, 02=`<항목>:<시점>` (예: `StarterPack:purchase`, `Coins1000:receipt`), 03=`<결과>:<상세>` (예: `granted:coins=2000,rebirth_coins=1`, `failed:save_failed`) | 패스 활성화와 지급 성공·실패 때 |

분석 전송이 실패해도 구매 처리와 지급은 계속된다. 이때 `AnalyticsService` 경고가 서버당 한 번 남는다.

## 실제 구매 테스트 절차

실제 구매는 Robux가 차감되고 자동으로 환불되지 않는다. 먼저 설정과 화면을 확인하고, 게시한 테스트 환경에서 가장 싼 상품부터 산다.

### 준비

1. Creator Hub에서 게임 패스 3개(스타터 팩, 2배 코인 패스, 곡괭이 외형 패스)와 개발자 제품 3개(코인 묶음 1,000 / 5,000 / 15,000)를 만든다. 가격은 Creator Hub에서 정한 값으로 둔다. 곡괭이 외형 패스는 게임 패스를 만든 뒤 ID를 넣어야 판매가 열린다(기본값 0).
2. `src/GameConfig.lua`의 `Config.MONETIZATION`에 ID를 넣는다. `STARTER_PACK.PassId`, `DOUBLE_COINS.PassId`, `PICKAXE_SKIN.PassId`, `COIN_PACKS[i].ProductId`이다. ID가 0인 상품은 판매하지 않으므로 특별 상점에 보이지 않으며 확인하지 않는다. 상품 ID가 모두 0이면 특별 상점 버튼과 패널이 보이지 않는다.
3. ID를 바꾸면 `python3 build.py`로 다시 빌드하고 테스트 환경에 게시한다.
4. Studio에서 저장을 시험하려면 Game Settings > Security에서 Enable Studio Access to API Services를 켠다. 이 설정이 없으면 저장이 되지 않아 스타터 팩과 코인 지급이 `save_failed`로 실패한다.
5. 테스트 계정을 준비한다. 스타터 팩은 계정당 한 번만 지급되므로 이전에 받은 적이 없는 새 계정을 쓴다. 2배 코인 패스는 패스를 아직 사지 않은 계정으로 시험한다.

### Studio에서 확인할 것

Studio에서는 Output에서 `[DeepMine][Monetization]` 로그가 나오는지와 특별 상점 표시만 먼저 본다. 실제 과금과 게임 패스 소유권 변경은 게시한 테스트 환경에서 확인한다.

- 특별 상점 버튼을 눌러 패널이 열리는지 본다.
- 상품 이름과 가격이 Creator Hub에서 정한 값과 같은지 본다.
- 계정을 바꿔 접속해 `pass_check` 로그의 `pass_id`가 설정한 ID와 같은지 본다.
- 패스를 사지 않은 계정에서 `grant ... item=DoubleCoins ... result=not_owned`, `grant ... item=StarterPack ... result=not_owned`, `grant ... item=PickaxeSkin ... result=not_owned`(외형 패스 ID를 넣은 경우)가 나오는지 본다.

### 게시한 체험에서 실제 구매

서버 로그를 볼 수 있는 계정으로 테스트한다. 체험 소유자이거나 편집 권한이 있는 계정이어야 F9 개발자 콘솔의 Server 보기를 볼 수 있다. 새 테스트 계정에 편집 권한을 주거나, 소유자 계정으로 같은 서버에 들어가 로그를 본다.

1. 테스트 빌드를 게시하고 테스트 계정으로 접속한다. Output 또는 F9의 Server 로그에 접속 로그가 나오는지 먼저 확인한다.
2. 특별 상점을 열고 상품 가격과 보유 상태를 확인한다.
3. 아래 표의 순서대로 하나씩 구매한다. 한 번에 하나만 사서 로그와 화면을 바로 확인한다.
4. 구매 후 나갔다가 다시 들어가 저장과 중복 지급 여부를 확인한다.

| 상품 | 테스트 계정 | 구매 직후 화면 | 서버 로그에서 확인할 것 | 재접속·재구매 확인 |
| --- | --- | --- | --- | --- |
| 스타터 팩 (게임 패스) | 스타터 팩을 받은 적이 없는 계정 | `스타터 팩 지급 완료: 코인 2000개, 환생 코인 1개` 알림. 상태 버튼이 `구매 완료`로 바뀜 | `pass_purchase`: `pass=StarterPack`, `result=signal_success`. `pass_check`: `context=purchase`, `result=owned`. `grant`: `item=StarterPack`, `context=purchase`, `result=granted`, `value=2000`, `detail=coins=2000,rebirth_coins=1` | 재접속 때 `grant`: `item=StarterPack`, `context=join`, `result=already_granted`, `value=0`, `detail=pass_id=<ID>,stored_flag`. 코인이 다시 늘지 않음 |
| 2배 코인 패스 (게임 패스) | 패스를 아직 사지 않은 계정 | `2배 코인 패스 활성화: 광물 판매 코인이 2배가 됩니다.` 알림. 가방 수치가 2배로 표시됨. 광물 판매 코인이 2배가 됨. 상태 버튼이 `보유 중`으로 바뀜 | `pass_purchase`: `pass=DoubleCoins`, `result=signal_success`. `pass_check`: `context=purchase`, `result=owned`. `grant`: `item=DoubleCoins`, `context=purchase`, `result=activated`, `value=2` | 재접속 때 `pass_check`: `pass=DoubleCoins`, `result=owned`. `grant`: `item=DoubleCoins`, `result=activated`, `value=2`. 2배가 유지됨 |
| 곡괭이 외형 패스 (게임 패스) | 패스를 아직 사지 않은 계정 | `곡괭이 외형 패스 활성화: 특별 상점에서 외형을 바꿀 수 있습니다.` 알림. 상태 버튼이 `외형 바꾸기`로 바뀌고 설명 줄이 `현재 외형: 기본 곡괭이 · 누르면 다음 외형`으로 바뀜. 버튼을 누르면 황금→수정→별빛→기본 순서로 곡괭이 머리 색이 바뀜 | `pass_purchase`: `pass=PickaxeSkin`, `result=signal_success`. `pass_check`: `context=purchase`, `result=owned`. `grant`: `item=PickaxeSkin`, `context=purchase`, `result=activated`, `value=1` | 재접속 때 `pass_check`: `pass=PickaxeSkin`, `result=owned`. `grant`: `item=PickaxeSkin`, `result=activated`, `value=1`. 고른 외형이 유지됨 |
| 코인 묶음 1,000 / 5,000 / 15,000 (개발자 제품) | 아무 테스트 계정 | `코인 N개를 지급했습니다.` 알림. 코인 잔액이 N만큼 늘어남 | `receipt`: `product_id=<ID>`, `coins=<N>`, `result=granted`, `detail=coins_granted`. `grant`: `item=CoinsN`, `context=receipt`, `result=granted`, `value=<N>` | 다시 사도 새 구매로 처리되어 코인이 또 늘어남. 재접속 뒤에도 잔액 유지 |

- 스타터 팩·2배 패스 구매를 취소하면 지급 로그와 활성화 로그가 나오지 않는다. 구매 신호가 취소로 오면 `pass_purchase ... result=cancelled_or_failed`만 남는다.
- 코인 묶음 구매를 취소하면 `ProcessReceipt`가 호출되지 않으므로 `receipt` 로그가 남지 않는다.
- 2배 코인 패스는 광물 판매 코인에만 적용된다. 코인 묶음으로 받는 코인은 2배가 되지 않는다.
- 게임 패스 구매 신호를 서버가 놓쳐도 다음 접속 때 `pass_check`로 소유를 다시 확인한다. 스타터 팩은 아직 받지 않았으면 그때 지급된다.

### [DeepMine][Monetization] 로그 확인 방법

수익화 로그는 모두 `[DeepMine][Monetization]`로 시작한다. 로그 종류는 `pass_check`, `pass_purchase`, `receipt`, `grant` 네 가지다.

- **Studio:** View 메뉴에서 Output을 열고 검색 칸에 `[DeepMine][Monetization]`을 넣는다. Output의 Server 필터를 켜면 서버 로그만 본다.
- **게시한 체험:** F9(또는 채팅에 `/console`)로 개발자 콘솔을 열고 Log의 Client/Server 스위치를 Server로 바꾼다. 검색 칸에 `[DeepMine][Monetization]`을 넣는다. Server 보기는 체험 소유자나 편집 권한이 있는 계정만 볼 수 있다.
- **실패 로그:** `pass_check ... result=error`와 `grant ... result=failed`는 `warn`으로 남아 노란 경고로 표시된다. Creator Hub의 Monitoring > Observability > Server Management에서 서버 상세 > Logs를 열면 몇 분 뒤 서버 경고 로그도 볼 수 있다.
- **빠른 검색:** `pass_check`, `pass_purchase`, `receipt`, `grant`, `result=failed`로 각각 찾으면 원하는 줄만 볼 수 있다.
- **분석 이벤트:** Creator Hub의 Analytics > Explore에서 `DeepMinePassCheck`, `DeepMineReceipt`, `DeepMineGrant`를 본다. 분석 화면에는 최대 24시간 뒤에 나타날 수 있으므로 구매 직후 확인은 로그로 한다.

#### 로그 줄 읽는 법

- `pass_check`: 패스 소유 확인 결과
  - `result=owned`: 계정이 패스를 소유함
  - `result=active`: 무료 체험 등으로 지금만 활성 상태임. 2배 패스는 켜지지만 스타터 팩은 소유가 아니므로 지급하지 않음
  - `result=none`: 소유하지 않음
  - `result=error`: 소유 확인 API 호출 실패. `error=` 뒤에 원인이 나옴
- `pass_purchase`: 게임 패스 구매 완료 신호 결과
  - `signal_success`: 구매 성공 신호를 받음. 이어서 `pass_check`와 `grant`로 실제 지급을 확인한다
  - `cancelled_or_failed`: 구매가 취소되었거나 실패함
  - `no_session`: 접속 세션을 찾지 못함
  - `invalid_pass_id`: 패스 ID가 0 이하임
  - `unknown_pass`: 설정한 패스 ID와 다른 패스임
- `receipt`: 개발자 제품 영수증 처리 결과
  - `granted`: 이번에 지급함
  - `duplicate`: 이미 처리한 `PurchaseId`. 추가 지급하지 않음
  - `save_failed`: 저장 실패. 지급하지 않았고 Roblox가 나중에 다시 처리함
  - `unknown_product`: `COIN_PACKS`에 없는 `ProductId`. 한국어 경고도 함께 남음
  - `bad_amount`: 상품의 코인 설정이 0 이하임
  - `invalid_receipt`: 영수증 정보나 `PurchaseId`가 없음
  - `no_player`: 영수증을 처리할 때 플레이어가 서버에 없음. 지급하지 않았고 Roblox가 나중에 다시 처리함
- `grant`: 실제 지급 결과
  - `activated`: 패스가 켜짐. 2배 코인 패스는 `value=2`, 곡괭이 외형 패스는 `value=1`
  - `granted`: 지급 성공. `value`가 지급 코인 수임
  - `already_granted`: 이미 지급했거나 저장된 완료 표시가 있음. 추가 지급 없음
  - `not_owned`: 패스를 소유하지 않아 지급하지 않음. `detail`의 `pass_not_owned`는 미소유, `trial_only`는 체험만 활성임
  - `failed`: 지급 실패. `detail`의 `save_failed`, `ownership_check_failed`, `invalid_config`로 원인을 구분함

예시:

```text
[DeepMine][Monetization] pass_purchase | player=Tester | user_id=123 | pass=StarterPack | pass_id=<ID> | result=signal_success
[DeepMine][Monetization] pass_check | player=Tester | user_id=123 | pass=StarterPack | pass_id=<ID> | context=purchase | result=owned | owned=true | active=false
[DeepMine][Monetization] grant | player=Tester | user_id=123 | item=StarterPack | context=purchase | result=granted | value=2000 | detail=coins=2000,rebirth_coins=1
[DeepMine][Monetization] receipt | player=Tester | user_id=123 | product_id=<ID> | purchase_id=<ID> | coins=1000 | result=granted | detail=coins_granted
[DeepMine][Monetization] grant | player=Tester | user_id=123 | item=Coins1000 | context=receipt | result=granted | value=1000 | detail=product_id=<ID>,purchase_id=<ID>,coins=1000
```

#### 자주 보는 문제와 다음 확인

| 로그 | 뜻 | 다음에 할 일 |
| --- | --- | --- |
| `pass_check ... result=error`, `grant ... failed ... ownership_check_failed` | 패스 소유 확인 API 실패 | Studio에서는 API Services 설정을 확인한다. 게시 환경에서는 잠시 뒤 재접속해 다시 확인한다 |
| `pass_purchase ... signal_success` 뒤 `pass_check ... result=none` | 구매 신호는 왔지만 소유가 아직 확인되지 않음 | 다시 결제하지 말고 잠시 뒤 재접속한다. 계속 `none`이면 패스 ID와 판매 상태를 확인한다 |
| `pass_purchase ... cancelled_or_failed` | 구매가 끝나지 않음 | 지급하지 않은 것이 정상이다. 결제 내역을 확인한 뒤 다시 시험한다 |
| `grant ... already_granted ... stored_flag` | 스타터 팩을 이미 받은 계정임 | 중복 지급이 아니다. 새 계정으로 스타터 팩 지급을 시험한다 |
| `receipt ... duplicate` | 같은 영수증을 이미 처리함 | 추가 지급이 아니다. 정상 동작이다 |
| `receipt ... save_failed`, `grant ... failed ... save_failed` | 저장 실패로 지급하지 않음 | Studio면 API Services 설정을 확인한다. 게시 환경이면 DataStore 오류를 확인한다. 영수증은 `NotProcessedYet`이라 Roblox가 다시 처리한다 |
| `receipt ... no_player` | 처리할 때 플레이어가 서버에 없음 | 지급하지 않았다. 다음 접속 때 Roblox가 영수증을 다시 보낸다 |
| `receipt ... unknown_product` | 코인 묶음 상품 ID가 설정과 다름 | `COIN_PACKS`의 `ProductId`를 확인하고 다시 빌드한다 |
| `grant ... failed ... invalid_config` | 코인 수나 환생 코인 설정이 잘못됨 | `Config.MONETIZATION`의 보상 값을 확인한다 |
| `grant ... not_owned ... trial_only` | 패스가 체험 중일 뿐 소유가 아님 | 스타터 팩은 지급하지 않는 것이 정상이다. 체험이 끝난 뒤 구매해 시험한다 |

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
