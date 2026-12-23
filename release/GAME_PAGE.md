# Deep Mine 게임 페이지 자료

Roblox 체험 페이지에 올릴 아이콘·썸네일·게임 설명과 출시 순서를 정리했다. 실제 업로드와 공개는 Roblox Creator Hub에서 사용자가 한다.

## 파일

| 파일 | 규격 | 올리는 곳 |
| --- | --- | --- |
| `icon.png` | 512×512 PNG, 317KB | 체험 아이콘 |
| `thumbnail.jpg` | 1920×1080 JPG, 338KB | 체험 썸네일 |
| `game_description_ko.txt` | 한국어 설명 (1,000자 이하) | 체험 설명 (한국어) |
| `game_description_en.txt` | 영어 설명 (1,000자 이하) | 체험 설명에 덧붙이거나 영어 로케일 설명에 사용 |
| `PRIVATE_TEST.md` | 2계정 비공개 테스트 순서 | 테스터에게 공유 |

![아이콘](icon.png)

![썸네일](thumbnail.jpg)

## 체험 이름과 분류 제안

- 이름: `Deep Mine` (50자 이하)
- 장르: 시뮬레이션 (Simulation)
- 기기: PC, 휴대폰

## 올리는 순서

1. Roblox Studio에서 최신 `.rbxlx`를 열고 `File > Publish to Roblox`로 게시한다. 체험 이름은 `Deep Mine`으로 한다.
2. Creator Hub의 `Creations > Experiences`에서 체험을 연다.
3. `Configure > Basic Info`에서 아이콘으로 `release/icon.png`, 썸네일로 `release/thumbnail.jpg`를 올린다. 설명에는 `release/game_description_ko.txt` 내용을 넣는다.
4. 영어 설명도 함께 보여 주려면 `release/game_description_en.txt` 내용을 설명 아래에 덧붙인다. (설명 전체 1,000자 제한을 넘지 않게 한쪽만 골라도 된다.)
5. `Configure > Permissions`에서 공개 범위를 `Playtest`로 두고 `PRIVATE_TEST.md` 순서로 2계정 테스트를 한다.
6. QA_RECORD.md의 F5~F7(Studio, 실제 DataStore, 실제 휴대폰)을 모두 통과하면 공개 범위를 `Public`으로 바꾼다. 공개 전에 성숙도·규정 질문 답변을 마친다.

규격은 2026-12-23 Roblox Creator Hub 문서 기준이다. 화면 이름은 Roblox 업데이트로 바뀔 수 있으니 Creator Hub의 실제 메뉴를 따른다.

## 영어 지원 결정

- 게임 화면과 알림은 한국어와 English를 모두 지원한다. 기본은 한국어이고, 설정(Settings) 패널의 언어 버튼을 누르면 HUD·버튼·상점·업적·목표·도감·툴팁·알림·3D 간판·프롬프트가 즉시 바뀐다. 고른 언어는 저장 데이터의 `Language`에 남아 다시 접속해도 유지된다.
- 게임 페이지에는 한국어 설명과 영어 설명을 함께 올린다. 영어 설명에는 게임 화면도 Korean and English를 지원한다고 적는다.
- Roblox 자동 번역을 쓰는 경우에도 원문 문구가 기준이 되므로, 영어 화면은 Studio와 휴대폰에서 설정 언어를 English로 바꿔 확인한다. (PRIVATE_TEST.md T10)
