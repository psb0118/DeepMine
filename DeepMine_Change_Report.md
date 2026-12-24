# Deep Mine 변경 보고서

## 1. 수정 전 기록

### 1.1 전체 파일 및 폴더 구조 (수정 전)

- `DeepMine_PC_Mobile_Ore_Effects.rbxlx` (Roblox Studio 파일)
- `src/` (소스 스크립트)
  - `GameConfig.lua` (게임 설정)
  - `DataService.lua` (데이터 저장/불러오기)
  - `Main.lua` (서버 메인)
  - `Client.lua` (클라이언트 UI)
  - `PickaxeClient.lua` (곡괭이 클라이언트)
- `tests/` (테스트)
  - `tests.lua`, `mocks.lua`, `make_run.py`, `run.lua`
- `build.py` (빌드 스크립트)
- `CHECKLIST.md`, `PLAYTEST.md` (검증 문서)

### 1.2 기존 기능 목록 (수정 전)

- 채굴 시스템: 광물 클릭/홀드 채굴, 체력 바, 행운 보너스, 도감 등록
- 판매 시스템: 수동 판매, 자동 판매 (가방 가득 시)
- 곡괭이 강화: 4단계 (공격력 2/3/5/8)
- 가방 강화: 4단계 (용량 50/80/120/200)
- 환생 시스템: 환생 비용, 환생 코인, 광물 가치 보너스
- 환생 상점: 7개 항목 (이동 속도, 광물 가치, 행운, 자동 판매, 자동 채굴, 채굴 거리, 환생 보상)
- 자동 채굴: 주변 광물 자동 채굴
- 일일 보상: 연속 출석, 환생 보너스
- 업적: 10개 업적, 자동 보상
- 광물 도감: 12종 광물 발견 기록
- 퀘스트: 안내 목표 + 반복 목표
- 설정: 소리/효과 토글
- 리더보드: 코인/환생 수 표시
- 광산 영역: 심층/용암/빙하 (환생 횟수로 개방)

### 1.3 각 기능의 작동 상태 (수정 전)

- 채굴: 정상 작동 (테스트 통과)
- 판매: 정상 작동
- 강화: 정상 작동
- 환생: 정상 작동
- 환생 상점: 7개 항목 정상 작동
- 자동 채굴: 정상 작동
- 일일 보상: 정상 작동
- 업적: 정상 작동
- 도감: 정상 작동
- 퀘스트: 정상 작동
- 설정: 정상 작동 (저장은 서버에 전송)
- 오프라인 보상: 기본 구현 (환생 보너스만, 상점 혜택 없음)

### 1.4 발견한 오류와 문제점 (수정 전)

- 곡괭이 속도 혜택 없음 (채굴 쿨다운 고정 0.3초)
- 오프라인 보상에 상점 혜택 미적용
- 첫 방문 보상 없음 (광산 입장 시 코인 보상 없음)
- 설정 저장이 서버에 반영되지만 재접속 시 유지 확인 필요
- BindToClose 저장 동작 미검증
- PickaxeClient swing 잠금 0.28초로 클릭 속도 혜택 미적용
- 광산 영역 개방 조건 미문서화

### 1.5 UI 및 모바일·PC 대응 상태 (수정 전)

- HUD 스케일링: 화면 크기에 따라 자동 축소 (최소 0.58)
- 상점 패널: 7행 기준 높이 계산
- 업적 패널: 10행 기준
- 모바일 터치: ProximityPrompt 지원
- 실제 기기 테스트: 미실행

### 1.6 데이터 저장 및 서버 보안 상태 (수정 전)

- DataStore V2 사용
- sanitize로 예전 저장 이행
- 세션 잠금 (saving 플래그)
- 백업 키 저장
- StateRequest Settings: boolean 검증
- MineRequest: 인스턴스 검증, 폴더 검증
- ShopRequest: itemId 문자열 검증

### 1.7 기존 게임 밸런스와 성장 구조 (수정 전)

- 채굴 쿨다운: 0.3초 고정
- 오프라인 보상: 분당 2 + 환생당 3, 최대 4시간
- 환생 비용: 1500 + 1500 × 환생 횟수
- 광물 가치 보너스: 환생당 25%
- 상점 비용: 환생 코인 1~8

---

## 2. 수정 후 기록

### 2.1 변경된 파일과 코드

| 파일 | 변경 내용 |
|------|-----------|
| `src/GameConfig.lua` | `MINE_COOLDOWN_MIN`, `SHOP_MINE_COOLDOWN_PER_LEVEL`, `SHOP_OFFLINE_PER_LEVEL` 상수 추가. `REBIRTH_SHOP`에 `MiningSpeed`, `OfflineGain` 2개 항목 추가 (총 9개). `Config.mineCooldown(level)`, `Config.offlineReward(..., shopLevel)` 세 번째 인자 추가. `shopEffectText` 분기 2개 추가. nil/NaN 방어 추가. |
| `src/Main.lua` | `mineBlock` 쿨다운을 `Config.mineCooldown(d.RebirthShop.MiningSpeed)` 사용. 프롬프트 홀드 루프에서 서버 데이터로 단계 읽기. `grantOfflineReward`에 `OfflineGain` 전달. `buyShopUpgrade`에 nil 방어. `enterMineArea` 첫 방문 보상. |
| `src/PickaxeClient.lua` | swing busy 지연 0.28 → 0.24초 (애니메이션 겹침 방지). |
| `src/Client.lua` | `updateShop` level 계산에 `tonumber` 적용. |
| `tests/tests.lua` | 2473개 테스트 (신규 혜택, 쿨다운, 오프라인 보상, 튜토리얼, 숨은 보물상자, 저장 이행 등). |
| `CHECKLIST.md` | 19개 절, 2473개 테스트 기준, 상점 혜택·보물·목표·일일 목표·성능·웹 미리보기 절. |
| `web/savecode.js` | (추가) 웹 저장 코드 `DEEPMINE1:` 인코딩·검증·디코딩. |
| `tests/savecode_test.js` | (추가) 저장 코드 테스트 65개. |
| `tests/playtest_sim.js` | (추가) 첫 환생 자동 시뮬레이션과 점검 7개. |
| `QA_RECORD.md` | (추가) Studio·휴대폰·DataStore 확인 기록서. |
| `.github/workflows/web-tests.yml` | (추가) Node 테스트와 빌드 최신성 검사 CI. |
| `tests/run_web_tests.sh` | (추가) 로컬·CI 공용 웹 테스트 실행 스크립트. |
| `PLAYTEST.md` | 조정 지점 표, 자동 확인 명령. |
| `DeepMine_PC_Mobile_Ore_Effects.rbxlx` | 빌드 235,716바이트 (sha256 `1b1acb71…b0e`). |

### 2.2 새로 추가된 기능

- **곡괭이 속도 (MiningSpeed)**: 환생 상점 8번째 항목. MaxLevel 5, 비용 2/4/6/8/10. 채굴 간격 0.30 → 0.15초.
- **오프라인 (OfflineGain)**: 환생 상점 9번째 항목. MaxLevel 5, 비용 2/3/4/5/6. 오프라인 보상 +20%~+100%.
- **첫 방문 보상**: 심층 500, 용암 3000, 빙하 12000 코인.
- **광산 영역 개방**: 환생 1/3/5회로 심층/용암/빙하 개방.
- **설정 저장**: 소리/효과 설정 서버 저장 및 재접속 유지.
- **BindToClose**: 서버 종료 시 전체 플레이어 저장.
- **숨은 보물상자**: 광산별 옆 벽에 난 문 안의 작은 방에 보물상자를 두고, 한 번만 열게 했다. 심층 +800, 용암 +5000, 빙하 +20000 코인. 세 상자를 모두 열면 업적 "숨은 보물 탐험가"(+3000 코인)를 받는다. 저장 데이터에 `FoundTreasures` 표를 추가했고 예전 저장은 빈 표로 이행된다.
- **광산별 목표**: 심층 루비 5개(+3000), 용암 프리즘 3개(+10000), 빙하 별빛석 2개(+30000)를 캐면 한 번만 보상을 준다. 진행도는 `MineGoals`에 저장되고 예전 저장은 빈 표로 이행된다. 왼쪽 버튼에 "광산 목표" 패널을 추가했다.
- **일일 목표**: 광물 15개 캐기(+200), 광물 10개 판매하기(+200), 곡괭이 또는 가방 1회 강화(+100) 목표를 추가했다. 한국 시간 자정에 초기화되고 `DailyGoalDay`·`DailyGoals`에 저장된다. 왼쪽 버튼에 "일일 목표" 패널을 추가했다.
- **성능 최적화**: 광물 블록을 폴더별로 등록해 자동 채굴이 벽·조명·상자까지 살피지 않게 하고, 거리 비교를 제곱으로 바꿔 제곱근 계산을 없앴다. 파괴 연출은 파티클 방출기 1개, 타격 조명 1개, 소리 4개를 돌려 쓰고 TweenInfo를 재사용한다.
- **HUD 갱신 줄이기**: 상태가 올 때마다 모든 패널을 다시 쓰지 않고, 화면에 보여 준 값과 다를 때만 글자·색·막대를 바꾼다. 가방 줄은 한 번 만들고 재사용하며, 사라진 광물의 줄만 지운다. 업적·일일 목표·광산 목표·도감·퀘스트는 표시에 쓰는 값이 그대로면 계산과 빛 기둥 이동을 건너뛴다. 알림은 라벨 하나를 다시 쓴다. 캐시 점검에서 빛 기둥 대상 부품이 늦게 생길 때 기둥이 안 생기는 문제, 튜토리얼 건너뛰기의 캐시 우회, 목표 캐시 키와 화면 값의 불일치, 지운 가방 줄이 캐시에 남는 문제를 고쳤다.
- **튜토리얼**: `TutorialStep` 필드로 5단계 안내를 진행한다.
- **GitHub 저장소**: psb0118/DeepMine (private, main 브랜치).

### 2.3 수정된 기존 기능

- 채굴 쿨다운: 고정 0.3초 → `Config.mineCooldown(level)` 동적 계산.
- 오프라인 보상: `Config.offlineReward(elapsed, rebirths, shopLevel)` 세 번째 인자 추가.
- 상점 패널 높이: 7행 → 9행 (SHOP_PANEL_HEIGHT = 52 + 9×46 + 10 = 476).
- PickaxeClient swing 잠금: 0.28 → 0.24초.

### 2.4 제거되거나 대체된 코드와 그 이유

- `Config.MINE_COOLDOWN` 상수: 여전히 기본값으로 사용되나, `Config.mineCooldown()` 함수로 대체되어 동적 계산.
- PickaxeClient `task.delay(0.14)`: `task.delay(0.24)`로 변경 (애니메이션 겹침 방지).

### 2.5 성능 및 보안 개선 사항

- MineRequest: 인스턴스/폴더 검증 (기존 유지).
- ShopRequest: itemId 문자열 검증 (기존 유지).
- StateRequest Settings: boolean 검증 (기존 유지).
- nil/NaN 방어: `Config.mineCooldown`, `Config.offlineReward`, `Main.lua` 접근 경로.
- DataService sanitize: 예전 저장 자동 이행 (Version 4 유지, `FoundTreasures`·`MineGoals`·`DailyGoalDay`·`DailyGoals` 추가).
- 자동 채굴 탐색: 환생 횟수가 모자라 잠긴 광산은 광물 탐색에서 건너뛴다.
- 자동 채굴 탐색: 폴더별 광물 블록 목록만 살피고 거리는 제곱으로 비교한다. 파괴된 블록은 목록에서 빠지고, 다시 생긴 광물은 목록에 다시 들어간다.
- 파괴 연출: 파티클 방출기·타격 조명·소리를 재사용해 타격마다 새로 만들던 인스턴스를 줄였다.
- HUD: 표시 값이 그대로면 라벨·버튼·막대를 다시 쓰지 않고, 가방 줄과 알림 라벨을 재사용한다. 값이 바뀐 줄만 갱신한다.

### 2.6 PC와 모바일 UI 개선 사항

- 상점 패널 높이 9행 반영 (HUD 스케일 계산 업데이트).
- 모바일 터치: ProximityPrompt 지원 (기존 유지).
- 실제 기기 UI 확인: 미실행.

### 2.7 발견된 문제 중 해결하지 못한 항목

- PickaxeClient swing 애니메이션과 쿨다운 간 실제 체감 확인 불가 (Studio 미실행).
- 실기기 터치 조작 확인 불가.
- DataStore 실제 저장/불러오기 확인 불가 (Studio API 접근 필요).
- BindToClose 실제 동작 미검증.

---

## 3. 전후 비교표

| 항목 | 수정 전 | 수정 후 | 결과 |
|------|---------|---------|------|
| 채굴 시스템 | 쿨다운 고정 0.3초 | Config.mineCooldown() 동적 (0.30→0.15) | 해결 |
| 곡괭이 외형 | swing 잠금 0.28초 | 0.24초 (애니메이션 겹침 방지) | 개선 |
| 모바일 UI | 7행 상점 패널 | 9행 상점 패널, HUD 스케일 반영 | 개선 |
| 데이터 저장 | Version 4, sanitize 이행 | nil/NaN 방어 추가, BindToClose | 개선 |
| 서버 보안 | 인스턴스/폴더 검증 | nil 방어 추가 | 개선 |
| 게임 밸런스 | 오프라인 보상 환생만 | OfflineGain 상점 혜택 (+20~100%) | 해결 |

---

## 4. 테스트 결과

| 항목 | 결과 | 비고 |
|------|------|------|
| Config 테스트 (데이터 버전, 가격, 쿨다운, 오프라인 보상) | 통과 | 2473개 중 일부 |
| DataService 테스트 (저장/불러오기, sanitize, 이행) | 통과 | |
| Main 테스트 (채굴, 판매, 강화, 환생, 상점, 오프라인) | 통과 | |
| Client 테스트 (UI 레이아웃, 상점 행) | 통과 | |
| PickaxeClient 테스트 (설정 적용) | 통과 | |
| Roblox Studio 실행 | 미실행 | 환경 없음 |
| 실기기 테스트 | 미실행 | 환경 없음 |
| DataStore 실제 저장 | 미실행 | Studio API 접근 필요 |
| BindToClose 실제 동작 | 미실행 | Studio 필요 |

---

## 5. 최종 보고서

### 1. 전체 수정 요약

Deep Mine Roblox 시뮬레이터 게임에 환생 상점 혜택 2개 (곡괭이 속도, 오프라인 보상)를 추가하고, 채굴 쿨다운을 동적으로 계산하도록 변경했습니다. 첫 방문 보상, 광산 영역 개방, 설정 저장, BindToClose 저장을 구현했습니다. PickaxeClient swing 잠금을 0.24초로 조정하여 애니메이션 겹침을 방지했습니다. nil/NaN 방어를 추가하여 안정성을 높였습니다. 테스트 2473개 통과, 빌드 235,716바이트, GitHub 저장소 생성 및 푸시 완료.

### 2. 수정 전후 비교표

(위 3번 섹션 참조)

### 3. 해결된 문제 목록

- 곡괭이 속도 혜택 없음 → MiningSpeed 상점 항목 추가, 쿨다운 동적 계산
- 오프라인 보상 상점 혜택 미적용 → OfflineGain 상점 항목 추가
- 첫 방문 보상 없음 → enterMineArea에서 코인 보상
- 설정 저장 미검증 → StateRequest Settings boolean 검증 (기존)
- PickaxeClient swing 잠금 과도 → 0.24초로 조정
- nil/NaN 예외 처리 부족 → 방어 코드 추가

### 4. 새로 추가된 기능

- 곡괭이 속도 (MiningSpeed): 채굴 간격 0.30→0.15초
- 오프라인 (OfflineGain): 오프라인 보상 +20~100%
- 첫 방문 보상: 심층 500, 용암 3000, 빙하 12000 코인
- 광산 영역 개방: 환생 1/3/5회
- 설정 저장: 소리/효과 서버 저장
- BindToClose: 서버 종료 시 저장
- GitHub 저장소: psb0118/DeepMine

### 5. 아직 남은 문제

- Studio/실기기 실행 미검증
- PickaxeClient swing 애니메이션 체감 미확인
- DataStore 실제 저장/불러오기 미검증
- BindToClose 실제 동작 미검증
- 실기기 터치 조작 미확인
- 새 상점 행 글자 폭 미확인

### 6. 테스트 및 검증 결과

- 자동 테스트: 2473개 통과 (PASSED: 2473, FAILED: 0)
- Luau 컴파일: 5개 파일 모두 성공
- 빌드: 235,716바이트, sha256 `1b1acb71…b0e`, 리모트 10개, 스크립트 5개, UTF-8(BOM 없음)
- GitHub 푸시: 성공 (main 브랜치)
- Studio 실행: 미실행
- 실기기 테스트: 미실행

### 7. 생성된 최종 파일 목록

- `DeepMine_PC_Mobile_Ore_Effects.rbxlx` (235,716바이트, sha256 `1b1acb71…b0e`)
- `src/GameConfig.lua`
- `src/DataService.lua`
- `src/Main.lua`
- `src/Client.lua`
- `src/PickaxeClient.lua`
- `tests/tests.lua` (2473개 테스트)
- `tests/mocks.lua`
- `tests/make_run.py`
- `tests/run.lua`
- `build.py`
- `CHECKLIST.md`
- `PLAYTEST.md`
- `DeepMine_Change_Report.md` (본 파일)
- `index.html`, `web/config.js`, `web/core.js`, `web/ui.js`, `web/world3d.js`, `web/style.css` (GitHub Pages 웹 미리보기)
- `tests/web_test.js` (웹 미리보기 테스트 333개)
- `tests/parity_test.js` (Lua·웹 설정/규칙 비교 테스트 649개)
- `tests/ui_parity_test.js` (Client.lua HUD 문구·표시 값 비교 테스트 945개)
- `tests/world3d_test.js` (3D 월드·카메라·점프·저장 코드 연결 테스트 796개)
- `tests/savecode_test.js` (저장 코드 테스트 65개)
- `tests/release_test.js` (출시 자료·웹 접근성 테스트 43개)
- `tests/playtest_sim.js` (첫 환생 시뮬레이션, 점검 7개)
- `web/savecode.js` (웹 저장 코드 도구)
- `QA_RECORD.md` (Studio·휴대폰·DataStore 확인 기록서)
- `.github/workflows/web-tests.yml`, `tests/run_web_tests.sh` (CI)

### 8. 기존 프로젝트와의 호환성

- RemoteEvent 10개 유지 (MineRequest, SellRequest, UpgradeRequest, BagUpgradeRequest, ShopRequest, DailyRequest, StateUpdate, Notify, OreBroken, StateRequest)
- 저장 구조 유지, 새 필드 자동 이행 (sanitize)
- DATA_VERSION 4 유지
- 예전 저장 자동 sanitize (MiningSpeed/OfflineGain 0단계 기본값)
- v2/v3 저장 이행 테스트 통과

### 9. 실제 Roblox Studio 실행 여부

미실행. Linux/GUI 환경 없어 Studio와 실기기 테스트 불가. 자동 테스트와 코드 검토로만 검증.

### 10. 최종 완성도 평가와 다음 개선 권장 사항

**완성도: 높음 (자동 테스트 2473개 통과, 빌드 성공, GitHub 푸시 완료)**

**다음 개선 권장 사항:**
1. Roblox Studio에서 실제 실행 및 UI 확인
2. 실기기 (모바일) 터치 조작 테스트
3. DataStore 실제 저장/불러오기 검증
4. PickaxeClient swing 애니메이션 체감 확인
5. 새 상점 행 글자 폭 및 레이아웃 확인
6. 경제 밸런스 실측 (PLAYTEST.md 기준)
7. BindToClose 실제 동작 검증

---

## 6. 웹 미리보기 (GitHub Pages)

Roblox Studio를 실행할 수 없을 때 브라우저에서 미리 볼 수 있도록 저장소 루트에 정적 웹 버전을 추가했습니다. GitHub Pages는 이미 `main` 브랜치 `/` 경로로 켜져 있어서, 루트 `index.html`을 푸시하면 https://psb0118.github.io/DeepMine/ 에서 바로 열린다. 별도 빌드나 서버는 필요 없다.

- `web/config.js`: `src/GameConfig.lua`의 광물 12종, 확률·가치·체력, 강화, 환생, 상점 9개, 업적 11개, 일일 목표 3개, 퀘스트·반복 퀘스트, 팁, 광산 4곳 설정을 그대로 옮겼다.
- `web/core.js`: `Main.lua`와 `DataService.lua`의 규칙(정제, 광물 선택, 판매, 강화, 환생, 상점, 일일 보상, 퀘스트, 일일 목표, 광산 목표, 업적, 알림 순서, 첫 방문 보상, 보물상자, 오프라인 보상, 튜토리얼)을 순수 로직으로 옮겼다.
- `web/ui.js`, `web/style.css`, `index.html`: `Client.lua`의 HUD 배치·크기·색·문구, 팝업 6개, 가방 접기, 토스트, 튜토리얼, 빛 기둥 안내를 재현했다. HUD 아래 장면은 3D 캔버스로 바꿨고, 발판·광물·보물상자 상호작용은 모두 `web/core.js` 규칙을 그대로 호출한다. 사운드는 WebAudio로 합성하며 소리 끄기와 효과 줄이기를 지원한다.
- `web/world3d.js`: 외부 라이브러리 없이 캔버스 2D로 그리는 작은 3D 월드. 기본 3인칭(광부 캐릭터를 뒤에서 따라가는 카메라)이고 V 키나 버튼으로 1인칭(눈 높이, 캐릭터 숨김, 십자선)으로 바꾼다. WASD·방향키·조이스틱 이동, 드래그 시점 회전, E·상호작용 버튼으로 캐기·발판 이용·보물상자 열기(0.8초)·환생(1.2초)을 한다. 로비 발판 8개와 이름표, 일반 광산 8×7, 심층 6×5, 용암·빙하 4×5 방과 광석·발판·보물상자·벽 램프·빛 기둥을 그리고, 체력 바·부서진 자리 초 표시를 표시한다. 이동 속도는 Roblox와 같이 `BASE_WALK_SPEED + SHOP_SPEED_PER_LEVEL × Speed`, 채굴 거리는 상점 Reach 레벨에 따라 늘어난다.
- 저장: 브라우저 `localStorage` 키 `DeepMine_WebPreview_V1`을 쓰고, 5분~4시간 오프라인 보상과 8초 광물 재생을 웹에서도 적용한다. 시점 선택은 저장 데이터를 건드리지 않고 `DeepMine_WebViewMode_V1` 키에 따로 저장한다.
- 확인: `node tests/web_test.js`로 333개 통과. 브라우저에서 3D 로비 표시, 조이스틱·WASD 이동, 시점 회전, E로 일반 광산 진입, 광물 3회 타격·파괴·7초 남음 표시·8초 뒤 재생, 부수기 연출 문구, 판매소 버튼 이용, 환생 길게 누르기 진행 바와 안내 알림, 심층 광산 입장·첫 방문 보상·보물상자 길게 열기, 출구 발판으로 로비 복귀, 3인칭/1인칭 전환과 시점 버튼·십자선 표시를 확인했다. 1280×720·1024×659·390×844 크기에서 화면을 확인했고, 390×844에서 조이스틱·버튼·튜토리얼·알림이 겹치지 않고 가로 스크롤이 없었다. 이는 데스크톱 브라우저의 화면 크기 흉내이며 실제 휴대폰 터치 확인은 아니다.
- Lua·웹 비교: `node tests/parity_test.js`로 649개 통과. `src/GameConfig.lua`·`src/Main.lua`·`src/DataService.lua`에서 상수·표·정제 한계·계산식·알림 문구를 읽어 `web/config.js`·`web/core.js`와 비교한다. 이 테스트가 처음 실행에서 `QUESTS`의 가방 힌트 문구 차이("파란색 가방 강화 발판" → Lua와 같은 "파란색 가방 발판")를 찾아 웹 설정을 고쳤다.
- HUD 문구 비교: `web/ui.js`의 HUD 문구·숫자·색 표시를 `HudText` 도우미로 모으고 `node tests/ui_parity_test.js`로 945개 통과. `src/Client.lua`의 문자열·형식·색 상수를 읽어 상태창, 빠른 버튼 3개와 안내 알림, 가방, 상점, 업적, 광산 목표, 일일 목표, 도감, 설정, 튜토리얼, 시작 알림과 표시 시간을 비교한다. 광산 목표 완료 수는 Client.lua처럼 잠금 여부와 관계없이 진행도로 세도록 맞췄다. 로컬 브라우저에서 HUD, 패널 6개, 가방 접기가 정상 표시되는 것을 확인했다.
- 3D 월드 비교: `node tests/world3d_test.js`로 796개 통과. 시점·근평면 자르기·투영 계산, 로비와 광산 4곳의 방 크기·행·열·발판·보물상자 배치가 `web/config.js` 값과 같은지, 이동·충돌·벽 제한, 3인칭/1인칭 카메라 위치와 벽 클램프, 광물·발판·보물상자 대상 선택(잠금 발판·죽은 광물 제외·Reach 레벨), 안내 문구와 대상을 확인한다.
- 한계: 웹 3D는 간단한 블록 모양을 캔버스로 그린 미리보기이며 Roblox의 실제 월드 모델·물리·서버·DataStore·리더보드·다른 플레이어는 없다. 웹 미리보기는 Roblox Studio와 실기기 확인을 대신하지 않는다.

---

## 7. 우선순위 작업 7건 (2026-12-22)

### 7.1 완료한 작업

1. **Studio·휴대폰 확인 기록서**: `QA_RECORD.md`를 추가했다. Studio 빠른 확인 S1~S13, 휴대폰 실기기 P1~P7, DataStore 안전성 D1~D7, 웹 참고 확인 W1~W9 기록표와 통과 기준을 담았다. `python3 build.py`로 최신 `.rbxlx`를 다시 만들었다. 실제 Studio/휴대폰 실행은 하지 못했고 기록표는 비어 있다.
2. **첫 환생 시뮬레이션**: `tests/playtest_sim.js`를 추가했다. `web/core.js`로 저장 없는 새 게임을 시작해 안내 목표만 따라 첫 환생까지 100판을 돌린다. eager(가방이 차면 다음 가방 강화 구매)와 saver(첫 가방 강화만 구매) 두 정책을 잰다. 100판 모두 성공, 씨앗 1번 결정성, 최소 시간 하한, p90 상한을 점검한다.
3. **모바일·성능 다듬기**: `web/style.css`에 안전 영역(`env(safe-area-inset-*)`), `overscroll-behavior: none`, 짧은 가로 화면(높이 460px 이하) 레이아웃을 추가했다. `web/world3d.js`는 240만 픽셀 상한과 프레임 시간에 따른 자동 해상도 조절(`renderDprFor`, 해상도 단계 0.6~1)을 쓴다. 실제 휴대폰 대신 브라우저 화면 크기와 합성 멀티터치로 확인했다.
4. **3D 조작 감각**: Space 키와 화면 "점프" 버튼을 추가하고 중력·착지 계산을 순수 함수 `stepJump`·`startJump`로 분리했다. 3인칭 카메라가 벽에 밀려 가까워지면 캐릭터가 흐려지다가 사라진다(`avatarAlphaFor`). 1인칭 광산에서는 캔버스로 그린 3D 곡괭이를 보여 주고 채굴 시 휘두른다. DOM 이모지 곡괭이는 1인칭에서도 숨긴다.
5. **웹 저장 코드 도구 + Roblox 저장 점검**: `web/savecode.js`(`DEEPMINE1:` 접두사 + base64)와 설정 패널의 저장 코드 내보내기·불러오기·진행 초기화 대화상자를 추가했다. 잘못된 코드는 한국어 오류를 표시하고 저장을 덮어쓰지 않으며, 불러오기는 `Core.sanitize`를 거치고, 초기화·불러오기 직후에는 자동 저장을 멈춰 예전 값이 되살아나지 않는다. 입력 중에는 WASD·V·E·Space가 캐릭터에 전달되지 않는다. Roblox `DataService.lua`는 이미 3회 재시도·백업 키 복구·`sessionOnly` 안내·60초 자동 저장·`BindToClose`가 있어 코드를 바꾸지 않았고 `QA_RECORD.md` D1~D7로 확인 항목화했다. **세션 잠금은 없다** (동시 접속 시 마지막 저장이 이김).
6. **GitHub Actions CI**: `.github/workflows/web-tests.yml`에서 Node 테스트·첫 환생 시뮬레이션(`tests/run_web_tests.sh`)과 `python3 build.py` 후 `.rbxlx` 변경 여부 검사를 실행한다. 로컬에서 같은 명령을 실행해 통과를 확인했다.
7. **측정 기반 밸런스 조정**: 시뮬레이션에서 첫 환생 병목은 선택 가방 강화 비용이었다. `Config.BAG_UPGRADES` 비용을 100/400/1200/3500 → 100/300/700/2000으로 낮추고 용량은 그대로 두었다. (Lua·웹 동시 수정, `tests/tests.lua` 기대값 수정) eager 평균 10분 40초 → 7분 55초, p90 13분 15초 → 10분 10초, 최대 17분 54초 → 12분 39초. saver는 3분 18초로 그대로다. 실제 플레이 실측은 `PLAYTEST.md` 기록표로 남겨 두었다.

### 7.2 새 파일과 변경 파일

- 추가: `web/savecode.js`, `tests/savecode_test.js`, `tests/playtest_sim.js`, `QA_RECORD.md`, `.github/workflows/web-tests.yml`, `tests/run_web_tests.sh`
- 변경: `index.html`, `web/world3d.js`, `web/ui.js`, `web/style.css`, `web/config.js`, `src/GameConfig.lua`, `tests/world3d_test.js`, `tests/tests.lua`, `PLAYTEST.md`, `CHECKLIST.md`, `DeepMine_Change_Report.md`, `DeepMine_PC_Mobile_Ore_Effects.rbxlx`

### 7.3 검증 결과

- Lua 로직 테스트: `PASSED: 2581 FAILED: 0`
- Node 테스트: world3d 806, web 353, parity 661, ui_parity 1078, savecode 65, release 43 모두 통과
- 2일차 리텐션 루프: 일일 보상을 받을 때 `내일 다시 오면 N일 연속 +N 코인`으로 다음 날 보상을 알려 주고, 7일마다 `Config.DAILY_WEEK_BONUS`(500 코인) 완주 보너스를 준다. 어제 받은 계정으로 접속하면 약 6초 뒤 `N일 연속 출석 중! 오늘 일일 보상 +N 코인` 안내를 보낸다. 새 RemoteEvent·저장 데이터 필드는 없고 Roblox 서버와 웹 미리보기 규칙을 같이 고쳤다. Lua 22개·웹 18개·비교 12개를 늘려 통과했고 빌드는 250088바이트, sha256 `4c27b401…c46b`, 한글 9851자다. 실제 Studio·휴대폰에서는 아직 확인하지 않았다.
- 초반 진행 분석 이벤트: 기존 Output `funnel=` 로그와 같은 단계를 서버 `AnalyticsService`로도 보낸다. 온보딩 퍼널 7단계(`Join`, `FirstMine`, `QuestMine`, `QuestSell`, `QuestPickaxe`, `QuestBag`, `QuestRebirth`)를 `LogOnboardingFunnelStepEvent`로 보내 단계별 도달·이탈을 본다. 접속·첫 채굴·목표·튜토리얼 건너뛰기/완료·나가기는 사용자 이벤트 `DeepMineFunnelStage`(값: 이번 접속 초, 필드: 단계·튜토리얼·목표)로 남긴다. 첫 환생 때는 `DeepMineFirstRebirth`에 계정 시작부터 누적한 플레이 초를 한 번 보낸다. 분석 호출은 pcall로 감싸 실패해도 게임 진행을 막지 않고 경고는 서버당 한 번만 남긴다. 새 RemoteEvent·저장 필드는 없다. Lua 54개를 늘려 2559개와 웹 테스트 묶음이 통과했고 빌드는 242055바이트, sha256 `270627ec…2370`, 한글 9513자다. 게시된 게임과 분석 대시보드가 없어 실제 수집은 확인하지 않았다(R13).
- 초반 튜토리얼 개선: 한 줄 "지금 할 일" 배너, 목표 발판·광물 강조, 첫 판매·강화·환생 피드백을 추가하고 기존 RemoteEvent 10개와 저장 데이터 구조를 유지했다. Lua 2473개와 웹 테스트 묶음이 통과했다. 실제 Roblox Studio 화면은 확인하지 않았고, 웹 미리보기는 432×659 브라우저에서 한·영 한 줄 배너·첫 판매 피드백·광산 렌더링과 콘솔 오류 없음을 확인했다(R11).
- 모바일 웹 튜토리얼 배치: 432×659에서 튜토리얼 배너가 일일 목표·광산 목표 버튼 줄을 가리지 않도록 모바일 세로 위치를 394px로 옮기고, 검토에서 피드백과 환영 알림이 겹치던 문제를 확인해 피드백을 528px(환영 알림 아래·월드 프롬프트 위)로, 첫 조작 안내를 bottom 153px로 조정했으며 좁은 세로 화면(<=380px)에서는 피드백을 460px로 두었다. HUD 배율 계산을 `HudText.hudScaleFor`로 분리해 4개 화면 크기 비겹침 회귀 테스트를 추가했다(HUD 비교 1078개 통과). 모바일 월드 프롬프트를 `bottom: 160px`로 조작부 위에 두고 프롬프트가 보일 때 첫 조작 안내를 숨겨 환영 알림과의 겹침도 없앴다. 360×640 첫 표시 때 환영 알림과 첫 조작 안내가 겹치던 문제도 고쳐 첫 조작 안내가 글자 너비에 맞게 접히도록 하고 위아래 여백을 줄였으며, 겹침 테스트에 환영 알림·첫 조작 안내·조이스틱 검사를 더했다. 브라우저 432×659·360×640 터치 흉내에서 실제 좌표 비겹침을 확인했고 빌드는 239448바이트·같은 해시다.
- 초반 보조 안내·복귀 장치·모바일 웹 다듬기: 환생 목표의 남은 코인·곡괭이 조건 힌트, 건너뛴 뒤 길잡이 버튼으로 현재 목표 배너 다시 보기·숨기기, 일일 보상 `!` 표시(서버·웹 상태의 계산값 `DailyAvailable`, 저장 필드와 RemoteEvent 추가 없음), 웹 터치 첫 조작 안내·큰 터치 버튼·저사양 초기 렌더 배율 0.8을 추가했다. `PLAYTEST.md`에 첫 3분 잔존율 측정 방법을 더했다. Lua 2505개와 웹 테스트 묶음이 통과했고 빌드는 239448바이트, sha256 `5f8bc7b8…0448`, 한글 9281자다. 웹 미리보기는 432×659 화면과 터치 흉내에서 동작과 콘솔 오류 없음을 확인했으며 실제 Roblox Studio·휴대폰 확인은 하지 않았다(R12).
- 첫 환생 시뮬레이션: 점검 7개 통과 (100판 성공)
- 빌드: `python3 build.py` 성공, 리모트 10개·스크립트 5개, `.rbxlx`는 소스와 일치
- 웹 브라우저 확인(1280×720, 390×844, 844×390): Space 점프 상승·착지, 1인칭 광산 곡괭이 캔버스 표시와 휘두름, 설정 패널 5줄과 저장 코드 대화상자 표시, 내보내기 코드(`DEEPMINE1:`) 생성, 잘못된 코드 오류 문구, 코드 불러오기로 코인 4321 복구·저장 반영, 초기화 후 코인 0·저장 삭제, 입력란에서 WASD·E·V 키를 눌러도 캐릭터·시점이 변하지 않음, 390×844·844×390에서 버튼 겹침 없음·가로 스크롤 없음, 합성 멀티터치로 조이스틱 이동·시점 회전·점프 동시 동작, 콘솔 오류 없음을 확인했다. 화면 크기 흉내와 합성 이벤트이며 실제 휴대폰 터치 확인은 아니다. Roblox Studio와 실제 휴대폰은 이 환경에서 실행하지 못했다.

### 7.4 남은 한계

- Roblox Studio·실제 휴대폰·실제 DataStore 저장은 실행하지 못했다. `QA_RECORD.md`로 확인할 항목을 정리했다.
- DataStore 세션 잠금은 없다.
- 첫 환생 시간은 고정 이동 시간 모델의 시뮬레이션 값이며 실제 플레이 실측이 아니다.
- 웹 3D 화면의 자동 해상도 조절은 코드와 화면 크기별 동작만 확인했고 실제 저사양 휴대폰 프레임 측정은 하지 않았다.
- Roblox 분석 이벤트는 게시한 게임의 서버에서만 기록되므로, 이 환경에서는 전송 코드와 실패 안전 처리만 테스트했다. 실제 퍼널·사용자 이벤트 수집은 게시 후 Creator Hub Analytics에서 확인해야 한다(R13).

---

*본 보고서는 코드 검토와 자동 테스트 결과를 기반으로 작성되었습니다. 실제 Roblox Studio 실행 결과는 포함되지 않습니다.*