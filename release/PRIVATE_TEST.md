# 비공개 테스트 2계정 시나리오

Roblox Studio와 실제 휴대폰에서 저장·세션 잠금·모바일 조작을 확인할 때 쓰는 순서다. 결과는 `QA_RECORD.md`의 §0, §1, §2, §3과 `PLAYTEST.md` 기록표에 적는다.

## 준비

- **계정 A**: 체험 소유자 계정. PC(Studio 또는 Roblox 앱)에서 사용한다.
- **계정 B**: 새 계정. 테스트용 휴대폰에서 사용하고, 진행 기록이 없는 상태로 시작한다.
- 최신 빌드 `DeepMine_PC_Mobile_Ore_Effects.rbxlx`를 Studio에서 열고 `File > Publish to Roblox`로 게시한다.
- Studio에서 `File > Invite early testers`(또는 Creator Hub의 `Configure > Permissions > Collaborators`)로 계정 B를 초대한다. 2026-12 기준 초대는 최대 10명이고, 소유자 계정은 나이 확인을 마쳐야 한다. 계정 B는 소유자와 비슷한 나이의 친구 또는 신뢰 친구여야 하며, 그룹 소유 체험이면 그룹 멤버여야 한다.
- 공개 범위는 `Playtest`로 둔다. `Copy link`로 받은 링크를 계정 B에 보낸다.
- Studio Output 창을 연다. 첫 환생 시간은 `PLAYTEST.md` 방법으로 잰다.

Roblox 메뉴 이름과 초대 조건은 2026-12-23 기준 문서를 따랐다. 화면 이름이 다르면 Creator Hub의 Permissions 메뉴에서 같은 설정을 찾는다.

## 시나리오

| # | 할 일 | 기대 결과 | 기록 |
| --- | --- | --- | --- |
| T1 | 계정 A로 PC에서 접속한 뒤, 계정 B로 휴대폰에서 초대 링크로 접속한다 | 둘 다 오류 없이 접속한다. 계정 B는 새 계정이라 코인 0, 튜토리얼 Mine 단계로 시작한다. 계정 A의 기존 진행은 그대로다 | QA_RECORD §0, §2 P1 |
| T2 | 계정 B가 광물을 캐고 팔고 강화한다. 계정 A는 가만히 둔다 | 계정 A의 코인·가방·진행은 바뀌지 않는다 (계정별 저장 분리) | QA_RECORD §2 메모 |
| T3 | 계정 B를 휴대폰에서 60초 이상 두고 나갔다가 다시 접속한다 | 코인·가방·도감·설정·튜토리얼 단계가 유지된다 | QA_RECORD §2 P7, §3 D5 |
| T4 | 계정 A를 두 기기에서 동시에 접속한다 (가능하면 PC와 다른 기기) | 두 번째 접속이 세션 잠금 안내로 거부되고 첫 접속은 유지된다. 첫 접속을 정상 종료한 뒤 다시 접속하면 바로 들어가지고 마지막 저장 값이 남는다 | QA_RECORD §3 D8, D9 |
| T5 | 계정 B가 튜토리얼을 건너뛰고 바로 플레이한 경우와, 안내 목표를 끝까지 따라간 경우를 각각 확인한다 | Output에 `[DeepMine][Progression] <이름> | funnel=join`, `first_mine`, `quest_*`, `tutorial_skip` 또는 `tutorial_done`, `leave`가 단계마다 한 번씩 나온다. 게시 후에는 Analytics > Explore에서 `DeepMineFunnelStage`의 단계별 이벤트와 `leave` 마지막 튜토리얼·목표 필드를 본다(최대 24시간 지연) | PLAYTEST.md |
| T6 | 계정 B로 안내 목표만 따라 첫 환생을 마친다 | Output에 `[DeepMine] B 첫 환생: N분 N초 ...`가 한 번 나온다. 타이머와 5초 이상 차이 나면 Output 값을 쓴다. 게시 후에는 Analytics > Funnel의 7단계와 Explore의 `DeepMineFirstRebirth` 값(누적 플레이 초)을 확인한다 | PLAYTEST.md 기록표 |
| T7 | 계정 B로 비행기 모드를 10초쯤 켰다가 끈다 | 저장 실패 안내가 나오고, 연결이 돌아온 뒤 다시 저장된다. 재접속 시 진행이 유지된다 | QA_RECORD §2 P6 |
| T8 | 계정 A로 Studio Play를 중지한 뒤 다시 Play한다 | 마지막 진행이 저장되어 있다 | QA_RECORD §1 S5, §3 D6 |
| T9 | 휴대폰을 세로·가로로 돌리고, 이동·시점·채굴 버튼을 동시에 누른다 | 노치·홈 바에 가리지 않고 버튼이 겹치지 않으며 멀티터치가 각각 동작한다 | QA_RECORD §2 P1~P4 |
| T10 | 설정 패널에서 언어 버튼을 눌러 English로 바꾸고, 나갔다가 다시 접속한다. 다시 눌러 한국어로 되돌린다 | HUD·버튼·상점·업적·목표·도감·튜토리얼·툴팁·알림·3D 간판·프롬프트가 영어로 바뀌고, 다시 접속해도 English가 유지된다. 되돌리면 한국어로 돌아온다. English 상태에서 중복 접속·세션 만료 Kick 창도 영어로 나온다 | QA_RECORD §2 P8 |

## 남은 확인

- D1~D4, D7, D10~D12(DataStore 재시도·백업 복구·잠금 상실·퇴장 저장 재시도)는 실제 장애를 만들기 어려우므로 Studio API 접근 또는 모의 장애로 따로 확인한다. 방법은 `QA_RECORD.md` §3을 따른다.
- 테스트가 끝나면 `QA_RECORD.md`의 F5~F7과 `CHECKLIST.md`를 확인한다. 높음 심각도 열린 문제가 없을 때만 공개 범위를 `Public`으로 바꾼다.
