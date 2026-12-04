# [프로젝트 인수인계서] 2D 탑뷰 액션 RPG 《에테르의 광장 (Aether Plaza)》

이 문서는 이전 세션에서 진행한 개발 내역과 확정된 설계 규칙이다. 불필요한 인사말이나 칭찬·자아도취성 멘트는 생략하고, 아래 맥락을 100% 숙지한 상태에서 유저의 테스트 피드백을 받아 **클로드 코드(Claude Code)에 그대로 복붙할 수 있는 수정 프롬프트**를 작성하는 역할로 즉시 이어서 협업하라.

> 2026-12-03 저장소 상태(`410a5d0`)와 대조해 사실이 다른 부분 3곳을 고쳐 적었다. 고친 곳은 **[정정]** 으로 표시했다.

## 0-0. 지금 바로 볼 것 (클로드 코드는 새 세션 첫 답변에서 이 섹션을 유저에게 먼저 보여준다)
_마지막 갱신: 2026-12-04, Mac. 커밋 `feat: complete step 1 progression gauge, boss phase rules, and handoff` — 오늘 커밋 5개 모두 GitHub(origin/main)에 올림_

**다른 PC에서 받았다면** `git pull` 뒤 한 번 `<godot_console> --headless --path <저장소> --import` (새 스크립트 `Ultimate.gd`·`DraftPopup.gd`·`GearHub.gd`·`GearIcons.gd` 등록, 지운 암컷 그림 정리).

**오늘(2026-12-04) 끝낸 1단계 작업 — 순서대로**
1. 자동 사냥 사냥터 루프 · 5펫 · 실시간 골드 성장 · 스테이지 보스 (`0d34a97`)
2. 무한 몹 러시 · 지속 스킬 · 완전 자동 전투 · 2펫 동행 (`79a8dde`)
3. 주무기 하나 + 무기별 궁극기 · 6부위 장비 합성/레벨업 창 · 3단계 보스 · 판 한정 3지선다 카드 (`bb6eccc`)
4. 성별 구분 삭제 · 상단 진행 게이지(33/66/100% 보스 마커) · 보스전에도 잡몹 유지 (`9a250cc`)
5. 이 인수인계 문서 정리 + GitHub 업로드 (이번 커밋)

**다음 할 일 — 2단계: 비주얼/속도 개편** (유저가 다음에 구체적으로 줄 예정. 아래는 지금 알려진 할 거리)
- 지금까지 **헤드리스 검사만 하고 화면으로 못 본 것**을 영상으로 확인하고 다듬기: 궁극기 3종 그림, [장비 · 성장] 창 배치, 3지선다 카드 창, 상단 게이지 마커(해골·왕관·체크·발바닥), 최종 보스 결계 테두리, 하단 12칸 아이콘, 타이틀 한 명 카드, 새 부위 아이콘(16×16 코드 그림).
- **속도(FPS)**: 실제 창에서 몹 90마리 + 보스 + 궁극기 이펙트가 겹칠 때 60FPS가 나오는지 재기. 보스전에도 잡몹이 남게 되어 최악의 경우가 전보다 무거워졌다. 느리면 `idle.arena.max_alive`, 이펙트 수를 줄인다.
- 전투 템포(몹 처치 속도·게이지 차는 속도·보스 체력) 밸런스 재측정 — 아직 안 했다.
- 화면 확인은 창을 띄우기 전에 유저에게 먼저 묻고, 정지 캡처 대신 연속 프레임(영상)으로 본다.

**가장 최근 기능 작업 (`9a250cc`)**
- **남/여 구분 완전 삭제**: 주인공은 '치즈냥 용사' 한 명. 타이틀의 성별 카드 2장 → 주인공 한 명 그림, 옷장 '성별' 줄 삭제, 마을 거울의 W/S 성별 삭제, `Game.gender` 변수·세이브 키·`--gender=` 개발 인자 삭제, `CatHero.frames(외형, 머리염색, 의상염색)`·`CatHero.ears()`로 단순화, `assets/sprites/cat/*female*` 그림 11장(+import) 삭제, `tools/build_cat_hero.py`는 한 명만 만든다. 데이터 `gear.looks`의 male/female 경로는 `sprite` 하나로. 예전 세이브에 gender가 있어도 그냥 무시된다.
- **상단 진행 게이지 0% → 100%**: 위 카드 가운데 굵은 바. 단계마다 1/3씩 차고, 마커 3개 — 33% 1차 중간 보스(뿔 해골), 66% 2차 중간 보스, 100% 최종 보스(금 왕관). 닿으면 바로 그 보스(100%는 WARNING! 배너). 잡은 마커는 초록 체크로 바뀌고, 진행 끝에 고양이 발바닥이 따라 움직인다. 보스전 중인 마커는 붉게 깜빡인다. 오른쪽 위 글씨는 `37%  ·  1단계`.
- **보스가 나와도 잡몹을 지우지 않는다**: 예전 WARNING 충격파(잡몹 정리) 코드 삭제. 보스전 중에도 웨이브·몹 러시가 계속 온다. 최종 보스전에는 화면 가장자리에 붉은 금빛 결계 테두리만 은은하게 숨 쉰다(가운데는 안 가림). 돌파 후 다음 스테이지로 넘어갈 때만 필드를 비운다(예전과 같음).

**확인한 것 (헤드리스만)**
- `--scene=town --geartest`: 통과 175 / 실패 0 / 스크립트 오류 0 (두 번 연속). 사냥터만 `-- --arena --arenatest` 52개, 4번 연속 전부 통과.
  새 검사: 성별 제거(Game 변수·세이브 키·타이틀·옷장 줄·그림 파일), 게이지 실시간(24/25 처치 = 32%, 마커 전), 33%→1차 중간 보스 + 잡몹 그대로, 보스전 중 웨이브 계속, 처치 → 33% 체크, 66%→2차 + 잡몹 그대로, 100%→WARNING 최종 보스 + 잡몹 그대로 + 결계 테두리, 돌파 → 100% 체크·테두리 꺼짐, 다음 스테이지 0%.
- 타이틀 화면을 헤드리스로 열어 오류 0. 특수 던전 왕복·예전 던전 오류 0.
- **화면으로는 못 봤다**: 게이지 마커 그림(해골·왕관·체크·발바닥 — 코드로 그린 작은 그림), 결계 테두리 밝기, 타이틀의 한 명 카드.

**이번에 확인할 것**
- 게이지 마커 아이콘이 작아도 알아보는지, 발바닥이 마커에 가려지지 않는지.
- 보스전 + 몹 떼 동시 난전이 너무 어렵거나 화면이 복잡하지 않은지(잡몹 정리가 없어졌으니 최종 보스전이 전보다 빡셀 수 있다).
- 결계 테두리가 '은은한지'(너무 밝거나 안 보이면 `ArenaRun._draw_barrier` 투명도 조절).

---
**(그 전 작업) '고양이 용사 한 명' 구조로 개편**
 (사냥터 기준)
- **주무기 하나**: 전투 중 무기 자동 순환을 없앴다. 장비 칸에 낀 무기(대검·활·지팡이)만 쓴다. 쥐기·활 당기기·지팡이 영창 모션은 그대로.
- **무기별 궁극기**(쿨 11초, 자동 발동 또는 R키/하단 버튼): 대검 「패왕의 참격」 화면을 가로지르는 폭 280px 초승달 참격 ×12 + 넉백 · 활 「천공 집중사격」 보스/엘리트를 노려 1.1초 동안 관통 황금 화살 24발(0.5×24=×12) · 지팡이 「종말의 뇌전·유성 폭풍」 화면 전체 1.2초, 적마다 합 ×4(= 대검·활의 정확히 1/3).
- **HUD 정리**: 하단 성장 카드 삭제. 위: 스테이지 + `[1단계] ▶ 2단계 ▶ 3단계 최종보스` 게이지, 판 레벨·경험치 바, 골드(K/M/B/T), [자동전투][카드자동][보스직행]. 아래: 보조 무기 6칸 + 패시브 6칸(별 = 레벨), 궁극기 버튼, [장비 · 성장].
- **[장비 · 성장] 창**(E키, 열면 전투 멈춤, 크림/금색): ① 장비 6칸(무기·투구·갑옷·목걸이·장갑·신발) — 무기 바꾸면 손의 무기·궁극기 즉시 변경, 칸 레벨업(골드+장비 도면, 칸마다 ×1.04, 장비를 바꿔 껴도 칸 레벨 유지), 같은 이름·등급 3개 [합성]/[일괄 합성] → 다음 등급, 무기는 합성 등급에 따라 고유 옵션(검기 폭 +15% / 추가 화살 +4 / 스킬 범위 +15%, 등급마다)과 희귀 이상 발광. ② 영구 성장 카드 5종(x1/x10/MAX) + 스탯 4종. ③ 펫(2마리 동행·먹이·보유 패시브) + 옷장/염색.
- **보스 제한시간 없음, 스테이지마다 3단계**: 1단계 처치 → 1차 중간 보스 → 황금 보급 상자(3지선다) → 2단계(몹 더 셈) → 2차 중간 보스 → 3단계 클라이맥스 러시 → WARNING 최종 보스 → 다음 스테이지. (이번 커밋부터 잡몹 정리 없음) **쓰러지면 그 스테이지 1단계부터 다시**(판 빌드 초기화).
- **판 한정 3지선다**: 경험치 보석으로 판 레벨업하거나 보급 상자를 열면 카드 3장(전투 멈춤). 보조 무기 6(회전검·번개 역장·드론·화염병·부메랑·주무기 강화) + 패시브 6(자석 코어·고폭약·에너지 큐브·날개 운동화·강화 장갑·생체 갑옷), 최대 Lv.5, 무기 Lv.5 + 짝 패시브가 있으면 다음 카드에 **초월 진화**(예: 회전검+강화 장갑 → 붉은 심연의 무한 회전검 8자루). [자동 선택] 켜면 0.55초 뒤 알아서 고름. 판이 끝나면(다음 스테이지·사망) 빌드 초기화.
- **깜짝 드랍**: 초강력 자석(맵 전체 보석 흡수) · 대폭발 폭탄(화면 안 일반 몹 즉사) · 통구이 고기(체력 35%).
- **F1 → 스테이지 탭**: [필살 궁극기 즉시 발동] [1차/2차 중간 보스 소환] [3지선다 카드 즉시 열기] [합성 테스트용 대검·활·지팡이 세트 & 장비 도면 +500].
- 수치: `data/combat_build_master.json`의 `idle.ultimate` · `idle.skills` · `idle.draft` · `idle.phases` · `idle.field_items` · `idle.gear6`.

**확인한 것 (헤드리스만)**
- `--scene=town --geartest`: 통과 171 / 실패 0 / 스크립트 오류 0. 사냥터만 `-- --arena --arenatest`: 48개, 마지막 6번 연속 전부 통과.
  새 검사: 무기 자동 교체 없음, 궁극기 3종 배율(×12 / ×12 / ×4 = 1/3)·넉백·쿨 11초·쿨 중 막힘·자동 발동·지팡이 화면 안만 적중, 칸 레벨업 ×1.04·교체 후 유지, 3합성 일반→고급, 일괄 합성 →희귀(화살 24→32발)·끼던 투구 합성 후 그대로 장착·발광, 창 열면 멈춤/닫으면 풀림·창에서 무기 교체, 3지선다 멈춤→고르면 풀림·Lv.5 제외·진화 3종·상자 진화 2장·자동 선택, 화염병·부메랑 적중, 깜짝 드랍 3종, 1·2·3단계 순서(3초 지나도 보스전 유지), 다음 스테이지 빌드 초기화, 카드 창 중 사망 시 멈춤 풀림 → 1단계 재시작, 관리자 버튼 4종, 3-10 워프.
- 특수 던전 왕복(`--sidetest=ranch` / `lair`) 통과, 예전 던전(`--scene=dungeon --autoplay`) 오류 0.
- **화면(영상)으로는 아직 아무것도 못 봤다**: 궁극기 3종 그림, [장비 · 성장] 창 배치, 3지선다 카드 창, 새 상·하단 HUD, 새 부위 아이콘(코드로 찍은 16×16 픽셀).

**문제가 있거나 결정이 필요한 점**
1. 등급은 기존 5단계(일반·고급·희귀·전설·신화) 그대로 — 요청의 '에픽'은 아이콘·드랍표가 다 바뀌어서 넣지 않았다. 필요하면 말해 달라.
2. 새 4부위(투구·목걸이·장갑·신발)는 사냥터용. 마을의 예전 반지·귀걸이 칸은 그대로 남겨 뒀다.
3. 쓰러지면 스테이지 1단계부터 다시(빌드 초기화)로 정했다. 너무 가혹하면 '현재 단계부터'로 바꿀 수 있다.
4. [보스직행]은 기본 ON(게이지가 차면 바로 다음 보스).
5. 밸런스(궁극기 ×12가 너무 센지, 보조 무기 세기)는 재측정 안 했다.
6. (이전부터) 예전 사람 주인공 그림은 지우지 않고 둠. 세이브 보호를 끄고 '진행도 초기화'를 누르면 실제 기록이 지워진다.

**유저가 직접 플레이하며 확인할 것**
- 궁극기 3종이 화려하고 잘 보이는지(R키), 쿨 버튼 표시.
- E키 [장비 · 성장] 창: 6칸 배치·글씨 잘림, 합성 버튼, 무기 바꾸면 손의 무기가 바뀌는지.
- 레벨업 카드 창 글씨가 읽히는지, 진화 카드(빨간 테두리)가 눈에 띄는지.
- 위 단계 게이지(1단계 ▶ 2단계 ▶ 3단계)와 아래 12칸 아이콘이 화면을 가리지 않는지.
- 중간 보스 → 보급 상자 → 다음 단계 흐름이 자연스러운지.

## 0. 다른 PC에서 이어가기 (2026-12-04 추가)
1. `git clone https://github.com/mkkim0422/game.git C:\game` (다른 폴더여도 된다. 이미 받아 둔 PC라면 `git pull`)
2. Godot 4.7.2 Windows 64비트 표준판(.NET 아님)을 https://godotengine.org/download/archive/ 에서 받아 `C:\tools\godot\`에 압축을 푼다. 약 150MB. `Godot_v4.7.2-stable_win64.exe`와 `..._console.exe` 두 파일이 그 폴더에 있어야 한다.
3. 저장소 폴더의 `에테르의_광장_실행.bat`을 더블클릭한다. 처음 한 번은 에셋을 불러오느라 수십 초 걸릴 수 있다(화면이 깨지면 `<godot_console> --headless --path C:\game --import`를 한 번 돌린 뒤 다시 실행).
4. 세이브는 저장소의 `backup/savegame.json`에 사본이 있다(2026-12-03 기준, Lv.4). `restore_save.bat`을 더블클릭하면 `%APPDATA%\Godot\app_userdata\Aether Plaza\savegame.json`으로 복사된다(이미 세이브가 있으면 덮어쓰지 않는다). 예전 형식(버전 1)이지만 게임이 불러올 때 새 형식으로 바꾼다. 사본을 갱신하려면 그 파일을 `backup/`에 다시 복사해 커밋한다.
5. 에셋을 다시 자를 때만 Python 3 + `pip install pillow numpy`가 필요하다. 게임 실행에는 필요 없다.
6. 클로드 코드의 기억 파일은 PC마다 따로다. 새 PC의 클로드 코드에는 "docs/HANDOFF.md를 읽고 이어서 하자"로 시작한다.
7. 이전 작업 PC의 제약(새 PC에서는 다를 수 있으니 확인): scipy는 애플리케이션 제어 정책에 막혀 numpy + Pillow만 썼고, node가 없었고, Godot는 winget 설치라 PATH에 없었다. 헤드리스 검증은 `<godot_console> --headless --path . -- <플래그>`로 돌리고 `grep -ac "SCRIPT ERROR"`로 오류를 센다.

### Mac에서 이어가기 (2026-12-02 추가)
1. `git clone https://github.com/mkkim0422/game.git` (이미 받아 뒀다면 `git pull`)
2. Godot 4.7.2 macOS 표준판(`Godot_v4.7.2-stable_macos.universal.zip`, .NET 아님)을 https://godotengine.org/download/archive/ 에서 받아 `~/tools/godot/`에 압축을 푼다. `~/tools/godot/Godot.app`이 있어야 한다(`/Applications/Godot.app`도 된다).
3. 저장소 폴더의 `에테르의 광장.app`을 더블클릭한다(터미널 창 없이 바로 게임이 열린다). 새로 받은 폴더면 처음 한 번 에셋을 자동으로 불러오느라 수십 초 뒤에 열린다. 실제 실행 내용은 `tools/mac_launch.sh`에 있다. 셸 스크립트만 넣은 .app은 Rosetta 없는 Apple Silicon에서 열리지 않아(-10669) `osacompile`로 만든 애플릿을 쓴다.
4. 명령줄 실행: `~/tools/godot/Godot.app/Contents/MacOS/Godot --path <저장소 폴더>`. Mac에는 console 실행 파일이 따로 없고 이 실행 파일이 터미널에 로그를 그대로 찍는다. 아래 문서의 `<godot_console>`과 `C:\game`은 이 경로와 저장소 폴더로 바꿔 읽는다.
5. 세이브 위치: `~/Library/Application Support/Godot/app_userdata/Aether Plaza/savegame.json`. Windows의 `savegame.json`을 이 위치에 복사하면 이어서 할 수 있다.
6. `.bat` 파일은 Windows 전용이다. Mac에서는 쓰지 않는다.

## 0-1. 지금 상태와 다음 할 일
- **가장 최근 상태(2026-12-03, `b5d15ba` 이후)**: 3직업 · 3층 던전 · 비룡 둥지 · 황금 목장 · 5칸 장비 · 러쉬 인챈트 · 옷장까지 들어갔다. 자세한 구조는 이 문서 맨 끝 "통합 개편" 절. 아래 항목들은 그 이전 기록이다.
- **다음 할 일**: ① 3막 스테이지 수치를 +6 강화 기준으로 다시 잡기(권장 전투력이 예전 +15 강화 전제라 3막 후반이 막힌다. 3막 최종 보스는 대검 봇이 6회 전부 사망) ② 3막 보스별 직업 편차(활·지팡이가 대검 대비 −29%~+53%) ③ 가방에 쌓이는 장비 일괄 분해 ④ 포탈 왕복 때 몬스터 한 마리가 사라지는 버그 ⑤ 기본 외형이 아닌 갑옷에서 염색이 일부만 먹는 문제 ⑥ Tab·T·E·1~3·R·O 실제 키 입력 확인.
- 마지막 작업: 던전 입체 방 4종(`94ba0e8`) — 계단 단상(dais) · 해자와 다리(moat) · 외곽 회랑(gallery) · 기둥 엄폐 투기장(pillars). 한 판 안에서 섞어 차례로 나오고 평지 방은 12%. 몬스터·자동 주행은 방마다 16px 격자 길찾기(`DungeonRun.route`)를 쓴다. 기둥은 플레이어·적 투사체를 막는다(근접 베기·즉발 효과는 통과). 벽가 소품은 장식만이고 충돌이 없다.
- 확정된 결정: 보스 방은 평지 유지(보스 돌진이 지형을 무시해 갇힐 수 있음) / 기둥은 투사체만 차단, 시야 차단 없음 / 마을 광장 그림자·소품은 플레이 후 결정 / 무기 전환은 가방에서만(1~5 단축키 없음).
- 특정 방만 보기: 실행 명령 뒤에 `-- --run=a1_s02 --room=dais|moat|gallery|pillars|flat`. 누수 검사는 `--leaktest`(입체 방마다 "정상/문제" 한 줄).
- 그다음 작업(2026-12-04, 커밋 `feat: dash cancel, elemental combos, destructibles, and atmospheric polish`) — 새 이미지 없이 코드만으로 넣은 것:
  - **대시**: 시작할 때 가는 방향으로 늘어나고(1.35×0.7) 끝나면 눌렸다가(0.85×1.15) 탄성 복구. 공격 후딜레이 중 Space로 끊을 수 있다(판정 전이면 그 공격은 취소). 대시가 끝나고 0.4초 안의 첫 공격은 '대시 강타'(짧은 돌진 + 피해 ×1.3). 수치는 `combat_build_master.json`의 `player_base.dash.strike_*`.
  - **망토 트레일**: `Player.gd`의 Line2D 6마디. 발밑 입자는 마을 흙먼지 / 1지역 회색 돌먼지 / 2지역 붉은 불티 / 3지역 보라 입자.
  - **원소 반응**(`Player._react`, 수치는 `element_rules.shatter` · `toxic_blast`): 쇄빙 = 빙결된 적 + 전투 해머 또는 번개 속성 → 빙결 해제 + 최대 체력 12%(정예·보스 4%, 공격력 8배 상한). 맹독 폭발 = 중독된 적 + 화염 속성 → 중첩당 공격력 45%를 반경 62px에, 주변 적에게 화상 1중첩. 이미 걸려 있던 상태이상에만 반응한다. 확인용: `--scene=town --at=1120,415 --combotest`.
  - **카메라 킥**: 공격 방향으로 6px(막타·대시 강타 8px) 밀렸다가 복귀(`ShakeCamera.gd`, `Game.add_kick`).
  - **부서지는 소품**(`Destructible.gd`): 전투 방 벽가에 5~8개(상자·항아리·해골 더미·작은 수정). **충돌이 없어** 길을 막지 않는다. 근접·스킬·투사체·대시가 닿으면 부서지고 동전 30% / 작은 회복 구슬(5%) 8%. 수치는 `expedition.drops.breakable`.
  - **분위기**: 던전 전체를 살짝 어둡게(CanvasModulate) 하고 북쪽 벽 횃불(`Torch.gd`)·해자·수정 기둥에 PointLight2D, 주인공 주변 보조광. 가까운 광원 11개만 켠다. 화면 위 부유 입자(포자·불티·빛가루)는 HUD 아래 CanvasLayer.
  - **마을 주민**(`TownNpc.gd`): 대장간 옆 대장장이(망치질 + 불꽃, 가까이 가면 모루 소리), 온실 앞 약초상(오가다 멈춰 말풍선 이모티콘). 전용 그림이 없어 기존 갑옷·녹색 두건 캐릭터 그림을 쓴다. 충돌·대화 없음. "구출" 조건은 없고 항상 있다.
- 그다음 작업(2026-12-03, 커밋 `fix: remove red cape line, fix idle weapon pose, and replace spinning right-click skill`) — 유저가 플레이 화면을 보고 요청한 수정:
  - **망토 트레일 삭제**: `Player.gd`의 Line2D 망토를 완전히 뺐다(스프라이트에 이미 망토가 있어 뒷머리 위에 빨간 덩어리로 겹쳤음). 다시 넣지 말 것.
  - **근접 무기 대기 자세**: 공격 중이 아니면 허리 손에서 칼끝이 땅 쪽 바깥 대각선(정면 48°, 옆 50°, 뒷면 55°)을 향한다. 뒷모습은 몸 뒤에 그린다. 캡처 확인: `--scene=town --weapon=greatsword --face=down|up|side|left --shot=...`.
  - **우클릭 회전 연출 제거**: 대검 기본 스킬이 `gs_sword_wave`(검기 파동, `type: sword_wave`, `SwordWave.gd`)로 바뀌었다 — 한 번 내려찍고 관통하는 초승달 검기를 날린다. 소용돌이의 룬은 `pull_slam`(검을 내리꽂아 그 자리에 끌어당기는 소용돌이)으로 바꿨다. `channel_spin`·`channel_pull`·`_spin`은 코드에서 없앴다. 기본 공격 3타(360° 한 바퀴 베기)는 그대로다.
- 그다음 작업(2026-12-03, 커밋 `fix: complete single-click sword swing and lock weapon to hand pivot`):
  - **좌클릭 1회 = 완결된 한 번의 휘두르기**(`Player._combo_swing`): 준비 → 베기 → 대기 자세 복귀까지 약 0.23초(해머 0.26초, 쌍단검은 공격 간격에 맞춰 0.14초). 1타 위→아래, 2타 아래→위, 막타는 넓은 가로 베기(해머 막타는 내려찍기). 예전처럼 칼이 아래에 멈췄다가 다음 타에 올라가는 구조(`_rest_side`)는 없앴다.
  - **손·칼 동기화**: WeaponPivot의 위치와 각도를 `_blend`(0 대기 ↔ 1 공격) 하나로 매 프레임 계산한다. 지연 보간(lerp)과 뒤늦은 복귀 트윈은 전부 제거. 다시 넣지 말 것.
  - 막타 판정이 전방위(360°)에서 전방 220° 부채꼴로 바뀌었다(해머 충격파만 360° 유지). 확인: `--scene=town --weapon=greatsword --swingtest --testlog --testmax=40`.
- 그다음 작업(2026-12-02, Mac 120Hz 화면에서 이동 시 떨림 수정):
  - **원인**: 주인공은 60Hz 물리 틱에만 움직이는데 카메라(스무딩)는 그려지는 프레임마다 따라가서, 75·120Hz 화면에서 주인공이 화면 위에서 프레임마다 앞뒤로 약 1px씩 흔들렸다.
  - **물리 틱 = 화면 주사율**(`Game._sync_tick_rate`, 60~240, 1초마다 다시 확인). 고정하려면 `--tick=60`. 헤드리스는 60 그대로.
  - **카메라**: 두 씬의 `Camera2D.process_callback`을 Physics(0)로. 다시 Idle로 돌리지 말 것. 픽셀 스냅·물리 보간은 켜지 않았다(스냅은 스무딩 카메라와 1px 튐을 만들고, 보간은 `_process`로 움직이는 몬스터·연출과 섞여 확인할 범위가 넓다).
  - **걷기 위상 누적**(`Player._walk_ph`): 벽에 비비거나 느려져 속도가 바뀌어도 바운스·갸우뚱·발 디딤이 건너뛰지 않는다. idle↔walk 전환은 입력 기준이라 속도 때문에 깜빡이지 않는다.
  - **모자**: 몸 자세가 정해진 뒤 같은 틱에 위치·기울기·스쿼시를 따라간다(전에는 한 틱 늦고 기울기를 안 따라갔다).
  - 측정: `--scene=town --at=800,430 --press=move_right --jittertest --wait=0.9 --frames=60` → `TEST jitter` 한 줄(world 편차·멈춘프레임이 작을수록 부드럽다).
- 그다음 작업(2026-12-02, 이동 답답함 해소):
  - **기본 이동속도 110 → 143**(+30%). 대검 패시브 +8%는 그대로 비율로 붙는다(154). 몬스터 속도는 건드리지 않았다.
  - **질주**(`Player._wants_sprint`, 수치는 `player_base.sprint`): 속도 +45%, 걷기 박자 1.35배, 발밑 작은 먼지. 마을에서는 항상, 던전에서는 마지막 공격·피격 뒤 1.5초가 지나면 자동. `Shift`를 누르고 있으면 전투 중에도 켜진다. 단 휘두르는 중·스킬 시전 중·활/지팡이 쏜 직후 감속 중에는 꺼진다. 이동은 전과 같이 `_physics_process`의 `velocity` 한 줄에 배율만 곱한다.
  - **장신구 이동속도 옵션**: 반지·귀걸이 옵션 풀에 `move_speed: [0.08, 0.18]`. 배열로 적힌 옵션은 `Game.roll_options`가 그 범위 안에서만 굴린다(막·등급이 높을수록 위쪽). 강화 +1마다 ×1.1은 다른 옵션처럼 그 위에 붙는다.
  - **신속의 물약**(`gear.potions.swift`, FieldDrop kind `potion`): 3분간 이동 +20%·공속 +15%. **주우면 바로 마신다**(가방에 안 쌓임, 다시 마시면 3분으로 갱신). 일반 던전의 일반 몬스터 3%(드랍률 보정 적용), 보물 방 50%(`expedition.drops.potion_chance`). 황금 목장에서는 안 나온다. 남은 시간은 신단 버프와 같은 줄에 뜬다.
  - 확인용 인자: `--sprint`(항상 질주) `--nosprint`(자동 질주 끔) `--potiondrop`(일반 몬스터·보물 방에서 무조건 드랍). `--jittertest` 줄 끝에 실제 속도(px/초)가 찍힌다.
  - 사람이 봐야 하는 것: 질주 먼지 양, 초록 물약 병 그림(화면 캡처로 확인하지 않았다), 빨라진 주인공 대비 몬스터가 너무 느리게 느껴지는지.
- **다음 할 일: 유저가 직접 플레이**하며 5번 항목(효과음, 조작감, 난이도)과 새 방(옆 계단·다리 건너기, 해자 방에서 근접 무기가 답답한지, 그림자 농도), 그리고 위 연출(던전이 너무 어둡지 않은지, 망토 띠 모양, 카메라 킥 세기, 소품을 그냥 통과해도 어색하지 않은지)을 확인하고 피드백을 준다. 그 전에는 기능을 추가하지 않는다.
- 사람이 봐야만 알 수 있어 확인 못 한 것: 대시 늘어남·망토 흔들림·카메라 킥의 움직임(정지 화면으로만 봄), 광원 일렁임, 실제 빙결 무기 + 해머/번개 조합으로 싸울 때 쇄빙이 나는 빈도(반응 자체는 허수아비로 확인).
- 확인 못 한 것: 3지역 해자(공허 균열)와 3지역 벽면 차원문 문양의 실제 화면, Lv.12 희귀 장비 봇이 2·3지역 초반에 쓰러진 원인(장비 부족인지 새 지형인지).

## 1. 협업 원칙 (필수 준수)
- **유저 작업 최소화:** 유저는 코드를 직접 짜거나 도트 툴(Aseprite 등)로 이미지를 직접 자르지 않는다. 모든 파일 생성, 에셋 슬라이싱, 코드 수정, 테스트는 터미널의 **클로드 코드(Claude Code)**가 수행하도록 복붙용 프롬프트를 제공한다.
- **쉬운 안내:** 실행 방법이나 확인 사항은 비개발자도 바로 따라 할 수 있게 쉬운 말로 단계별로 안내한다.

## 2. 프로젝트 기본 사양 및 환경
- **게임명:** 에테르의 광장 (Aether Plaza) — 《엠버빌(Emberville)》 스타일 32비트 레트로 픽셀 2D 탑뷰 액션 로그라이트 RPG
- **엔진:** Godot 4.7.2 (`C:\tools\godot\Godot_v4.7.2-stable_win64.exe`, 로그를 볼 때는 같은 폴더의 `..._win64_console.exe`)
- **프로젝트 경로:** `C:\game` (저장소 `mkkim0422/game`, 브랜치 `main`)
- **해상도 및 렌더링:** `640x360`, Stretch Mode `canvas_items`, Aspect `keep`, 기본 텍스처 필터 `Nearest`, 한글 픽셀 폰트 `Galmuri11` (`assets/fonts/`)
- **실행:** `C:\tools\godot\Godot_v4.7.2-stable_win64_console.exe --path C:\game`
- **세이브 위치:** `%APPDATA%\Godot\app_userdata\Aether Plaza\savegame.json` (직전 저장은 `.bak`)

## 3. 현재 구현 완료 상태 및 Git 커밋 내역
핵심 게임 루프 전체가 구현되었으며, 헤드리스 및 창 모드 순환 테스트에서 스크립트 오류 0건이 확인되었다.
- **초기 커밋 (`b2f024d`, `344ba47`, `928d794`):** 타이틀 화면(남캐/여캐 선택), 60×28타일 마을 광장 허브(3단 고저차·계단·Y-Sort·소품 36곳 충돌), 마스터 데이터(`data/stages_master.json`, `data/combat_build_master.json`), 5대 무기 전투 시스템, 월드맵, 3대 바이옴 던전, 런 축복.
- **커밋 `ec1b720`:**
  - **고대 연금술 제단 (`scenes/AlchemyUI.tscn`):** 중앙 마법진(`E`). 재료 3칸 + 특수 룬 1칸 투입(룬은 소모되지 않음), 실시간 등급 확률표, 천장 100% 게이지(신화 확정), 신화 당첨 시 빛기둥·잭팟 효과음·광장 버프.
  - **대장간 & 분해 용광로:** 서쪽 지구(`E`). 장비 `+0 ~ +15` 강화(단계당 공/체 `+12%` 복리, 100% 성공), 3슬롯 스킬 룬 장착/교체, 잉여 장비 일괄 분해(천장 게이지 및 강화 재료 획득). 테스트 편의를 위해 `Game.gd`의 `FACILITIES_OPEN := true`로 처음부터 열려 있다.
  - **인벤토리(`I`/`Tab`) & 세이브/로드(`scripts/SaveManager.gd`):** `user://savegame.json` 자동 저장 및 타이틀 이어하기.
- **커밋 `ec4efa1`:**
  - **필드 물리 드랍 (`scenes/FieldDrop.tscn`):** 적/상자 파괴 시 아이템이 포물선으로 튕겨 나와 `0.35초` 후 자석 흡수(방 클리어 시 전체 흡수). 즉시 회복 구슬(생명 10%, 보호막 15%), 골드, 재료, 룬, 열쇠, 장비 상자 및 희귀 이상 등급별 빛기둥 연출.
  - **원정 일차 보급 & 게시판:** 서쪽 원정 게시판(`E`). 던전 클리어 귀환마다 게임 내 일차(`Day 1~7` 반복)가 올라 보상 수령(1일차는 새 게임 직후 수령 가능), 상시 현상수배 의뢰 3슬롯, 현실 날짜 해시 기반 오늘의 에테르 폭풍 바이옴(드랍률 +25%). 월드맵은 게시판 안의 `M` 버튼 또는 차원문 기둥에서 연다.
  - **버그 수정 [정정]:** 적이 공격 예고(`Telegraph.gd`) 중 먼저 사망할 때 나던 스크립트 오류는 이 커밋에서 근접 베기 1곳만 막았고, Monster·Boss의 예고 10곳 전체 처리는 다음 커밋 `e745456`에 들어 있다.
- **커밋 `e745456` + 최종 다듬기 커밋 `410a5d0`:**
  - **절제된 고대 석조 타로카드 UI (`BlessingSelectUI`):** 방 클리어 시 `0.15초` 만에 석조 프레임(`tarot_frame.png`) 타로카드 3장이 동시 팝업. 등급은 텍스트 색상(일반: 흰색, 희귀: 하늘색, 영웅: 주황색)으로만 구분하며, 31종 축복(`b_*`)에 8종 아르카나 일러스트가 한 화면 중복 없이 배정됨. `1·2·3` 키 또는 클릭 선택. 금색(신화)은 마을 연금술 장비 전용으로 남겨 둔다.
  - 타로 시트만 다시 자를 때: `python tools/slice_assets.py --only=tarot`

## 4. 확정된 핵심 설계 규칙 (임의 변경 금지)
- **에셋 파이프라인:** 원본 시안은 `raw_images/`에 있으며 `tools/slice_assets.py`와 `raw_images/manifest.json`으로 자동 분리된다. 우측 하단 8% 워터마크 영역은 배경색으로 자동 제거 후 추출한다. 인자 없이 실행하면 sprites/icons/tiles 폴더를 지우고 전부 다시 만들므로, 한 시트만 처리할 때는 `--only=<prefix>`를 쓴다.
- **캐릭터 이동 및 무기 모션 (`Player.gd`):**
  - 주인공 본체는 16포즈(여캐 15포즈) + 좌우 반전(`flip_h`)을 쓰며, 상하 이동 시에는 절대 측면 프레임을 섞지 않고 `3°` 기울기 + `0.27초` 바운스 트윈으로 걷기를 표현한다.
  - 무기는 손 위치에 붙여 마우스 방향으로 360도 회전한다. 대검은 3단 콤보(1·2타 `120°` 판정, 3타 `360°` 전진 회전 베기 전방위 판정)를 사용한다.
- **맵 고저차 및 계단:**
  - 마을 광장과 던전(`DungeonGenerator.gd`의 단차 방)은 계단 발판 영역만 이동을 허용하고 옹벽/절벽 경계는 콜라이더로 차단하며 `Space` 대시로 단차를 넘지 못하게 유지한다.
- **밸런스 & 룬 구조:**
  - 적 성장은 스테이지당 체력 `×1.085`, 피해 `×1.093`. 플레이어는 에테르 레벨(`Lv.1~60`), 무기/갑옷 5등급, 대장간 강화를 통해 전 구간 10~20대 피격 내외의 난이도를 유지한다. 성장 공식의 기준은 `data/combat_build_master.json`이고 `stages_master.json`은 `python tools/build_stages.py`로 재생성한다(직접 수정 금지).
  - 개조 룬 3슬롯은 `슬롯 1(형태 변형 FORM)` / `슬롯 2(원소·특수 부여 MODIFIER)` / `슬롯 3(증폭·유틸 CATALYST)`으로 분리되어 충돌하지 않는다.
  - 연성·분해·강화 수치는 `combat_build_master.json`의 `alchemy`, 드랍·보급·의뢰 수치는 `expedition` 항목에 모여 있다(초안, 플레이 후 조정 예정).

## 5. 아직 검증되지 않은 항목 (유저가 직접 플레이하며 확인할 부분)
1. **16비트 프로시저럴 효과음 (`SoundManager.gd`):** 코드 호출만 확인되었고 실제 음색·볼륨은 사람이 듣지 못함.
2. **실제 손맛 & 조작감:** 마우스 조준, 5대 무기 콤보, 계단 오르내리기, 바닥 드랍 아이템 자석 흡수, 타로카드 호버/클릭 반응. **[정정]** 숫자 `1~5` 무기 전환 단축키는 `ec1b720`에서 없앴다. 무기는 가방(`I`/`Tab`)에서 장착해 바꾼다(새 게임은 일반 무기 5종을 들고 시작).
3. **체감 난이도 및 이동 속도:** 1-1 ~ 1-5 보스전 진행 시 이동 속도나 적 체력의 답답함 여부. 참고로 자동 플레이 봇은 기본 장비(Lv.1)로 1-5 보스에서 한 번 쓰러진 적이 있다.
4. **[정정] 그 밖에 실행해 보지 않은 것:** 날짜가 바뀔 때 폭풍 바이옴이 바뀌는지, 운으로 신화가 나오는 경로(천장 확정 경로만 실행), 2·3액트 재료 드랍, 헤드리스 종료 시 남는 엔진 경고 1줄(ObjectDB leaked)의 원인.

## 6. 자동 검증 명령 (클로드 코드용)
- 전체 순환: `<godot_console> --path C:\game -- --autostart --loop --autoplay --speed=3 --save=looptest --give=scrap:80,mana:30,ember:8,heart:4,gold:600 --snaps=loop --testlog --testmax=0` → 끝에 `TEST digest …` 한 줄. 이어서 `--continue --save=looptest --digest`의 digest가 같아야 한다. 개발용 인자가 있으면 `--save=<이름>`을 줄 때만 저장하므로 실제 세이브는 건드리지 않는다.
- 화면별 확인: `--scene=town --ui=alchemy|inventory|forge|furnace|board`, `--run=<스테이지> --droptest`, `--run=<스테이지> --autoplay --holdbless [--hovercard=N]`
- "된다"는 보고는 실행 화면 캡처(`--shot=` / `--snaps=`, `.shots/`)를 직접 확인한 뒤에만 한다.

---
**인수인계 끝.** 유저가 첫 메시지를 보내면 위 내용을 바탕으로 바로 이어서 도와줘.

## 연결 던전 개편 (스테이지 선택 폐기)
- 월드맵은 3대 막 입구만 보여 준다(`WorldMapUI.gd`). 세부 스테이지 버튼은 없고 막마다 '깊이'(= `stages_master.json`의 스테이지 1~20)가 있다. 기본은 가장 깊은 곳, A/D로 얕은 깊이 선택. 열쇠 던전은 지도에서 빠져 있다(데이터는 그대로).
- 던전은 방 8~10개(시작 + 전투 4~5 + 끝 보스 방 + 측면 제단 방 2~3)가 복도로 이어진 한 맵. 몬스터는 처음부터 서 있다가(`Monster.awake`) 다가가면 깨어나 복도 너머까지 쫓아온다. 문 잠김·방 클리어 팝업 없음.
- 이동/길찾기는 던전 전체 격자 한 장(`DungeonRun._build_grid`: 4px 이동 격자 `_mgrid` + 16px `_nav`). 방별 nav는 없앴다.
- 보스가 없는 깊이의 끝 방은 정예 수문장 무리(체력 2.2배 엘리트 1 + 일반 몹).
- 타로 제단: 측면 방에서 E. 귀환 포탈: T로 열고 E로 탄다. 마을에 있는 동안 던전 노드는 `Game.parked`에 멈춘 채 살아 있다(`set_parked`). 저장 파일에는 안 남는다 — 게임을 끄면 사라진다. 새 원정을 떠나면 버려진다.
- 지도: `Minimap.gd`(우상단 104px + Tab 전체 지도). 인벤토리는 I 전용.
- 개발 플래그: `--portaltest`(자동 왕복) `--portalgo` `--portal` `--mapopen` `--atshrine` `--revealall` `--shrines=N`.

## 통합 개편: 3직업 · 3층 던전 · 비룡 둥지 · 황금 목장 · 5칸 장비 · 러쉬 인챈트 · 옷장

**직업**: 대검·활·지팡이 3종(쌍단검·해머 삭제). 숫자 키 1~3으로 그 직업의 가장 좋은 무기를 든다(`Game.switch_class`).
예전 저장의 쌍단검·해머는 같은 등급·강화의 대검으로, 장신구는 치명타 반지로 바뀐다(`Game.from_save`, 저장 버전 2).

**던전**: 한 판 = 지하 1→2→3층. 층마다 본길(시작 → 전투 방 4 → 계단/보스) + 측면 방(타로 제단 2, 필드 신단 2, 보물 방, 정화의 샘,
피의 석상, 2~3층은 비룡 둥지)으로 13~14방. 층 이동은 `DungeonRun._next_floor()`가 `Game.run["carry"]`에 전리품·체력을 싣고 씬을 다시 연다.
3층 보스를 잡으면 방 가운데에 귀환 차원문(`DungeonSpot` kind `exit`)이 열리고 E로 정산한다. 보스가 없는 깊이는 그 막의 **진짜 최종 보스**가 그대로 나온다(이름·패턴·페이즈 동일, 수치는 `stages_master`의 `floor3_boss` — 아래 '2026-12-03 개편' 참고).
길찾기는 NavigationRegion2D가 아니라 기존 AStarGrid2D 격자를 그대로 쓴다.

**E로 쓰는 것**: `scripts/DungeonSpot.gd` 한 클래스(fshrine·fountain·treasure·blood·stairs·exit·sign). 신단 버프는 `Game.run["buffs"]`(초 단위).

**비룡 둥지**: `gear.dragons`(붉은·푸른·폭풍). 막 최종 보스 그림을 1.7배로 키우고 `Boss.PATTERNS["dragon_*"]`(breath/breath3 추가)를 쓴다.
고유 장비(`gear.uniques`, `item["unique"]`)와 저주받은 주문서를 떨어뜨린다. 자동 봇은 `--lair`를 줘야 들어간다.

**황금 목장**: `Game.start_ranch()`(히든 던전 열쇠 1개, 월드맵의 R 버튼). 스테이지 사전은 `Game.ranch_stage()`가 만들며 `mode: "ranch"`.

**장비**: 장착 칸 `weapon·armor·ring1·ring2·earring`. 옵션은 `item["opts"]`, 합계는 `Game.gear(key)`(강화 +1마다 ×1.1, 옷장 도감 보너스 포함).
장비 상자는 없어지고 `FieldDrop` kind `gear·scroll·cosmetic`이 바닥에 직접 떨어진다(장비는 밟아야 줍는다).

**인챈트**: `Game.enchant(uid, scroll)`. 바르기 직전 수치가 안전 수치(무기·갑옷 6, 장신구 3) 이하면 실패 없음, 그 위는 확률 판정 → 실패면 파괴.
통과하면 주문서 변동폭 적용(하한 +0). 결과는 함수 안에서 곧바로 저장한다. 테스트용 `--enchantroll=`, `--enchantdelta=`.

**옷장**: `scripts/Wardrobe.gd`(모자 6종 픽셀 그림, 염색은 마스크 굽기), `scripts/WardrobeUI.gd`(옷장 거울 또는 O 키).
염색은 셰이더가 아니라 외형별 마스크 PNG(`assets/sprites/dye_masks/`, R=머리 G=옷 B=금속)로 CPU에서 미리 구워 모든 외형에 먹는다.

**검증**: `--scene=town --geartest`(자가 검사 30항목), `--run=<stage> --floor=3 --bossonly`(보스전 시간), `--run=ranch --unlockall`, `--goto=sign --dropshow`(캡처).

## 2026-12-03 개편: 안전 강화 기준 재밸런스 · 3층 진짜 보스 · 쓰는 염색약 · 일괄 분해 · 그림 수정

**밸런스 기준이 바뀌었다(+15 → 안전 강화 +5).** `progression.expected_build.enhance_cap: 5`. 21번째 스테이지부터 적 성장률이 완만하다
(`enemy_growth.hp_per_stage_late / damage_per_stage_late`). 보스 수치는 "기초 체력 × 성장률"이 아니라 **목표값**에서 나온다:
`progression.boss_targets`의 `seconds_to_kill`(기대 장비로 몇 초 만에 잡는가)과 `hits_to_die`(몇 대 맞으면 쓰러지는가).
바꾸려면 이 두 숫자만 고치고 `python3 tools/build_stages.py`. 여러 마리 중간 보스는 한 방 피해를 마리 수로 나눈다.
- 대검: 3타 마무리가 적중하면 최대 체력 2.5% 회복(`finisher_heal`, 0.3초 내 1회), 휘두르는 동안 받는 피해 25% 감소(기존 `swing_damage_reduction`).
- 활·지팡이: 기본 공격 계수 약 0.75배(활 탭 2.4 / 완충 3.6 / 연사 0.75, 지팡이 탄 2.4 / 폭발 3.9).
- 보스가 만든 용암(`lava` 패턴)은 0.9초 깜빡이며 예고한 뒤 피해를 주고, 틱 피해 3.5%, 8초 뒤 사라진다(`Hazard.warm / ratio / life`). 전에는 예고 없이 영구히 쌓였다.
- 자동 봇(`--autoplay`)은 이제 독·용암 위에 서 있지 않고 돌아간다(`Hazard.escape_dir`, `DungeonRun._auto_avoid`). `--nododge`면 끈다.
- 검증 결과(헤드리스, 기대 장비, 18개 깊이 × 3직업 × 4판 = 216판): 214판 클리어, 스크립트 오류 0. 진 2판은 2막 활(a2_s20, a2_s03 각 1판).
  막 보스 30~45초, 중간 보스 20~28초. +7 장비면 약 25% 더 빨리 잡는다.

**3층 보스 방**: 그 막의 진짜 최종 보스. 전설 이상 장비 1점 + 축복받은 주문서 확정(`gear.drops.boss_blessed_scroll`) + 귀환 차원문.
중간 보스·막 보스가 있는 깊이(5·10·15·20)는 원래 보스가 그대로 나온다.

**염색약**: 주우면 가방(I)의 '염색약' 탭에 쌓인다(`Game.materials`). 클릭 후 Enter=머리 / C=옷에 사용(소리 + 팔레트 영구 해금 + 즉시 적용), X=판매.
`Game.use_dye / sell_dye / dyes_in_bag`. 외형이 추가되면 `python3 tools/build_dye_masks.py`로 마스크를 다시 만든다(pillow, numpy 필요).

**일괄 분해**: 용광로의 `[일반~희귀 일괄 분해] (R)`. +1 이상 강화 장비, 전설·고유·신화, 착용 중인 장비는 항상 제외(`Game.bulk_dismantle_targets`).

**그림**: 독 웅덩이를 돌 테두리 + 깊이 음영 + 일렁이는 액체 + 기포 + `CPUParticles2D` 안개로 다시 그렸다(`Hazard._draw_poison`).
마을 마법진 5시 방향 깨짐은 `tools/repair_circle.py`(opencv 필요)로 반대편을 거울 복사해 고쳤다. `clean_town_map.py`를 다시 돌리면 이것도 다시 돌린다.
대시 프레임에서 모자가 머리를 따라간다(`Player.gd` 대시 오프셋).

**아직 눈으로 못 본 것(헤드리스로는 화면을 볼 수 없다. 유저가 플레이하며 확인)**: 독 웅덩이 모양, 물약 병·질주 먼지, 대시 중 모자 위치,
게임 안에서의 염색 결과(마스크와 미리보기 이미지는 오프라인으로 확인함), 보스 용암의 깜빡임 예고, 3직업 체감 난이도.
새 셰이더는 추가하지 않았다(염색 셰이더는 삭제). 헤드리스는 셰이더를 컴파일하지 않으므로 기존 `hit_flash` 셰이더는 창을 띄워야 확인된다.

## 2026-12-04 개편: 공격 흔들림 제거 · 2·3막 몰이사냥 물량 · 1차 전직(기사·호크아이·아크메이지)

**화면 흔들림**(`player_base.camera`, `ShakeCamera.gd`, `Player._deal`)
- 전투 중 `Game.add_shake`는 1.5~2.5px로 눌러 담고 처음 세기와 상관없이 0.12초 안에 0이 된다. 연성·강화 같은 화면 연출은 `add_shake(세기, true)`로 제한 없이 흔든다.
- 흔드는 경우: 콤보 막타 적중 2.0 / 치명타 2.5 / 우클릭 기술 적중 2.2 / 피격 1.8(보스에게 맞으면 2.5). 기본 공격 1·2타·헛스윙은 흔들지 않는다. 장판 틱·궤도 구체처럼 잘게 여러 번 맞는 기술(`shake` 2 미만)도 흔들지 않는다.
- 기본 공격의 카메라 킥(`add_kick`)을 뺐다. 보스·몬스터 공격 착지 때의 흔들림도 뺐다(맞았을 때만 흔든다).
- 역경직: 기본 0.03초, 막타 0.04, 우클릭 0.03, 각성기 0.035(`camera.hitstop`).
- 공격 전진 스텝: `Player.cam_lag`에 전진한 거리의 65%를 거꾸로 쌓아 카메라를 뒤에 남겼다가 초당 9 속도로 따라잡는다(`lunge_lag`, `lunge_catchup`). 카메라 `process_callback`은 Physics(0) 그대로.

**물량**(`expedition.horde`, `tools/build_stages.py`)
- `stages_master`의 `enemies_per_room`(보통 몬스터 4~6, 모든 막 같음) + `swarm_per_room`(무리 1막 0 / 2막 3~4 / 3막 6~9) → 합계 1막 4~6, 2막 7~10, 3막 10~15.
- 무리(`DungeonRun.spawn_swarm`): 그 막 풀의 몬스터를 체력 40%·피해 50%·속도 1.4배·크기 0.76배로. 이름 뒤에 " 무리". 4마리씩 뭉쳐서 나오고 자리는 반드시 걸을 수 있는 칸. 전리품 확률 40%, 골드는 절반 확률로 1닢.
- 경험치는 처치 수가 늘어난 만큼 한 마리당 경험치가 줄어 막 전체 경험치는 같다(`build_stages.py`의 `kills`).

**전직**(`player_progression.advancement`, `Game.can_advance / advance / adv / adv_class / class_title / skill_awakened`)
- 조건: Lv.15 이상 + `a1_s20` 클리어. 저장된 진행으로 그때그때 판정하므로 이미 조건을 채운 옛 저장도 마을에 오면 바로 전직할 수 있다. 저장 키 `advanced`.
- 「전직의 제단」(`town_plaza.json`의 `advance_altar`, ref 좌표 1560,655, 광장 마법진 오른쪽): 돌 받침 + 떠 있는 수정. 조건을 채우면 빛기둥이 서고 화면 위에 "★ 전직할 수 있습니다" 알림. E로 의식(빛기둥 3개·충격파·불꽃·화면 번쩍·전광판 문구), 조건이 안 되면 E로 조건표를 본다.
- 세 계열이 한꺼번에 전직: 전사→기사, 궁수→호크아이, 마법사→아크메이지. 우클릭이 각성기로 바뀐다. **형태 룬을 끼우면 룬 스킬이 우선**한다.
- 패시브: 기사 최대 체력 +12%·받는 피해 -10% / 호크아이 치명타 배율 +0.3·관통 타격 피해 +15% / 아크메이지 범위 +15%·마나 회복 +20%.
- 기념 모자 3종(`hat_knight` 기사 지휘관 투구, `hat_hawkeye` 호크아이 정찰 후드, `hat_archmage` 대마법사 모자): `Wardrobe.HATS`의 20x16 픽셀 그림 → ImageTexture. 드랍되지 않고 전직으로만 열린다(`gear.hats.*.source: advance`).

**각성기**(`Player._cast`의 `havoc_shock` / `piercing_storm` / `arcane_meteor`, 연출 부품은 `scripts/AdvanceFx.gd`, 셰이더 없음)
- 하보크 쇼크: 0.2초 뒤 반경 175px 360° 1.85배. 일반 몬스터는 바깥으로 46px 밀리며 0.35초 경직. 바닥 균열(Line2D)·붉은+황금 이중 충격파·에너지 기둥 7개(Polygon2D)·불꽃 파티클(CPUParticles2D).
- 피어싱 스톰: 바람 고리가 감긴 뒤 폭 36px·사거리 520px 일직선 관통 3.1배(기둥에 막히면 거기까지). 잔상 궤적·경로 공기 고리·관통마다 빛 파편.
- 아케인 메테오: 마우스 지점(최대 280px)에 룬 예고 링 0.45초 → 운석 착탄 반경 105px 2.6배 → 연쇄 번개 130px·최대 4번·튈 때마다 0.85배. 백열 코어·외곽 충격파·그을림·지그재그 번개(Line2D).
- 전직 전 우클릭도 시전 섬광(`AdvanceFx.cast_flash`)과 0.03초 역경직이 붙는다.

**검증**(헤드리스, 창 없음)
- `--scene=town --geartest`: 49항목 PASS, 스크립트 오류 0. 새 항목: `advance_condition`, `advance_old_save_ready`, `advance_altar_placed`, `advance_ceremony`, `advance_passives`, `advance_hat_wearable`, `advance_saved`, `advance_form_rune_first`, `shake_capped_and_brief`, `shake_only_on_big_hits`, `lunge_camera_eased`, `awakening_single_target_order`(보스 1마리: 호크아이 약 3.4 > 아크메이지 약 2.5 > 기사 약 1.9, 공격력 배수), `awakening_horde_order`(둘러싼 8마리: 기사 8명·아크메이지 6명·호크아이 1명), `horde_counts_by_act`, `horde_extra_is_light_swarm`, `nine_hat_textures`.
- 던전 통째(3층, `--autoplay --skill`, 기대 장비, 2막부터 `--adv`): 마지막 묶음 12판 중 11판 클리어(3막 18 활 1번 사망), 멈춤 0, 오류 0. 그 전 묶음까지 합쳐 1막 3판 전부 클리어.
- 보스만(`--floor=3 --bossonly --skill`): 전직 후 a2_s20·a3_s20·a2_s12 18판 전부 클리어 25~39초, 전직 전 a1_s20 6판 전부 클리어 26~45초.
- 새 개발 인자: `--adv`(전직한 상태로 시작). 던전 자동 테스트가 시간 초과로 끝나면 `TEST STUCK` 한 줄.
- 확인용 스크립트(Mac): 보스전 행렬 `bosstest.sh`, 던전 통째 `fulltest.sh`는 세션 임시 폴더에만 있었다. 다시 필요하면 위 인자로 `--run=<깊이> --floor=3 --bossonly --autoplay --speed=4 --level=N --grade=G --agrade=G --enh=N --weapon=W --testlog --untiltown --maxtime=150`을 직업별로 돌린다.


## 2026-12-03 (Mac) 개편: 포탈 버그 · 공용 HUD · 스탯 4종 · 수호 펫 5종
- 요청서는 b5d15ba 기준이었지만 Mac 최신(8246bee) 위에서 했다. 질주·신속 물약·+5 재밸런스·대검 막타 회복·3층 진짜 보스·염색약·일괄 분해·독 장판 개편은 이미 들어가 있어 다시 만들지 않았다.
- **포탈 버그**: `Game.portal_to_town`이 페이드 시작 때 던전 `process_mode = DISABLED`. SceneTree 타이머(`_wait`)는 멈춘 노드에서도 돌기 때문에 `EnemyBase.take_hit`·`Player.take_damage`가 `can_process()`가 아니면 무시한다. 검사: `--portalfight`(적 2마리 이상 깬 상태에서 포탈) → `portal_open`/`portal_return`의 살아 있는 적 수 비교, 어긋나면 `portal_lost`.
- **스탯**: `combat_build_master.json` → `player_progression.stats`(포인트당 수치, `expected_split` 고르게 0.25씩). `Game.stats`·`stat_points`·`stat(key)`·`stat_add`·`stat_reset`. 적용: 공격(`attack`), 최대 HP·방어(`max_hp`·`armor_value`), 치명(`crit_chance`), 공속·이속·회복 효율·스킬 피해·마나 최대·재생(`Player.gd`, `_res_max()`). 저장에 `stats`·`stat_points` — 없으면 (레벨-1)×3 소급(`stats_migrated` 로그).
  - `tools/build_stages.py`: `stat_dps_mult`·`enemy_hp_scale`·`enemy_dmg_scale` — 기대 스탯만큼 적 체력·피해와 보스 수치를 올렸다. 지혜의 스킬 피해는 계산에 안 넣었다(스킬 비중이 작아서).
  - 테스트 플래그: `--level=N`이면 그 레벨의 포인트를 고르게 찍는다(`--stats=none`이면 안 찍음).
- **펫**: `combat_build_master.json` → `pets`(defs·feed·eggs). `scripts/Pet.gd`(Node2D, 충돌 없음, 글자 지도 픽셀 그림, 따라가기·순간이동·줍기·능력). `Game.pets_owned`·`pet`·`pet_mult`·`pet_bonus`·`unlock_pet`·`check_pet_unlocks`·`feed_pet`·`hatch_egg`. 송아지 보너스: `FieldDrop` 자석 범위, `DungeonRun._drop_rate`와 주운 골드. 알: 비룡 둥지 처치 때 `pets.eggs.*.chance`(0.35), 줍는 즉시 부화.
  - 테스트 플래그: `--pets=all|dog,fairy`, `--pet=id|none`, `--petlv=N`, `--chartest`(던전에서 C 창 일시정지 검사).
- **HUD**: `scripts/PlayerHud.gd` — `Game.feed(text, color)` 신호로 로그를 받는다(경험치·골드·재료·희귀 장비·레벨업·펫). 던전 골드 표시는 `Game.gold + 아직 정산 안 한 주운 골드`.
- **캐릭터 창**: `scripts/CharacterUI.gd`(UiPanel). 마을은 `_open_ui("character")`, 던전은 `DungeonRun.open_character()`(트리 일시정지, 창만 `PROCESS_MODE_ALWAYS`).
- 검증(헤드리스): geartest 71 PASS / 0 FAIL / 스크립트 오류 0(새 검사 22개: 옛 저장 소급·레벨 조건 펫·레벨업 포인트·스탯 분배·마나·저장 왕복·초기화·C 창·가방 안 C·HUD 골드/경험치/로그·펫 충돌 없음·순간 따라오기·레벨 성장·최대 레벨·알 부화·송아지 보너스·펫 저장). 펫 능력 던전 발동 확인(강아지 13·붉은 비룡 19·푸른 비룡 13·요정 6회), 비룡 둥지 알 → 아기 붉은 비룡 해금. 보스만(고른 스탯): 1막 19~37초, 2막 20~37초, 3막 20~38초. 던전 통째 a1_s10·a2_s15·a3_s05 × 3직업 9판 모두 클리어, 사망 0.


## 2026-12-03 (Mac) 2차: 가산 이펙트 · 탄성 · WARNING · 스킬 처치 연쇄 폭발 · 타격 시 벼락/유성
- 이미 있던 것(c96e420): 흔들림 규칙(`player_base.camera`), 2·3막 물량(`expedition.horde`, 무리 체력 0.4), 전직·각성기 3종·패시브·제단·모자, 대시 잔상·대시 착지 탄성. 그대로 두었다.
- 설정: `player_base.glow`(WorldEnvironment는 `Game._setup_glow`, `project.godot` `rendering/viewport/hdr_2d=true`), `camera.hitstop`(basic 0, 나머지 0.035), `player_base.skill_kill_chain`(95px·0.6배·3단계), `gear.on_hit_proc`(0.18·0.45초·75px·0.85배, `expected_dps_bonus` 0.06).
- `CombatFx`: 새 종류 `star`(✦)·`core`(HDR 순백 코어), 도우미 `impact`·`crescents`·`callout`. `EnemyBase._popup`: `crit` 또는 info `big`(각성기)이면 큰 숫자.
- `Player`: `_deal`이 큰 타격(막타·치명타·흔드는 기술)만 역경직, `proc_ready`·`try_proc`·`proc_blast`·`chain_blast`, `bounce`(스윙·시전), 질주 잔상, `_ghost(color, dur)`.
- `DungeonRun.warning(who)`: 막 20번째 보스(`_wake_boss`)와 비룡 깨어남(`_wake_lair`). 소리 `warning`(SoundManager).
- `tools/build_stages.py`: `proc_mult(grade)` — 전설·신화 기대 구간의 적 체력·보스 체력에 6%.
- 테스트 플래그: `--noproc`(벼락·유성 끄기, 비교용).
- 검증(헤드리스): geartest 78 PASS / 0 FAIL / 오류 0(새 7개: 전직 수치표, 글로우 설정, 역경직 규칙, 가산 이펙트 층, 타격 시 발동 마법 조건·피해·쿨타임, 스킬 처치 연쇄 3단계, +5 강화 막 보스 처치 시간 계산 32/33/39초). 보스만: 1막 19~44초, 2막 25~36초, 3막 21~36초. 던전 통째 a2_s10·a3_s10·a3_s18 × 3직업: 8판 클리어·사망 0, 1판은 봇이 길을 못 찾아 시간 초과(`TEST STUCK`, 전투와 무관). 판마다 연쇄 폭발 27~96회, 벼락·유성 20~38회(3막). WARNING은 막 20번째 보스와 비룡 깨어남에서만.



## 2026-12-03 (Mac) 3차: 캐릭터 0.78 · 줌 0.82 · 보스 1.3 · Mobile 렌더러 · 관리자 패널(F1)
- 1번(HUD·스탯·펫)은 1차 커밋에 이미 있었다. 이번에 다른 점만 고쳤다: 알을 가방에서 사용(`Game.use_egg`, InventoryUI 재료 탭 버튼), 송아지 드랍(`gear.ranch.calf_chance` 0.01), 마을 골드 위치.
- 크기: `player_base.visual_scale`(0.78, hurt_radius 7, center_y -13). `Player._ready`가 `Look` 노드를 만들어 `Sprite`·`WeaponPivot`·모자를 옮긴다(몸 스케일 1). `hurt_radius()`는 `EnemyBullet`이 쓴다. 잔상은 CombatFx `ghost`의 `scale`.
  - 주의: 무기를 몸 앞뒤로 바꿔 그리는 `move_child`는 `pivot.get_parent()`(Look) 기준이다. 노드 구조를 바꾸면 여기를 같이 본다.
- 카메라: `ShakeCamera._ready`가 `camera.zoom`(0.82)을 넣는다. 마을 `--zoom` 캡처 옵션이 그 뒤에 덮어쓴다.
- 보스: `gear.drops.boss_size`(final 1.3, dragon 1.3). `Boss.configure_boss`가 `size_mult`를 scale에 곱함(Monster가 scale로 hit_radius도 키움). 로그 `boss_size`. 몬스터는 발밑 점으로 벽을 판정해서 1.3배로 커져도 끼지 않는다.
- 렌더러: `project.godot` `rendering_method="mobile"`(+ `.mobile`), `viewport/hdr_2d=true`.
- 관리자: `scripts/AdminPanel.gd`(UiPanel, 층 30, 열면 플레이어 `can_move=false`), `Game._input`(F1·`)·`toggle_admin()`·`cheat`(저장 안 함)·`warp(act, target, go)`. 워프는 `run["warp"]`(도착 후 지움)·`run["warp_dragon"]`, `DungeonRun._warp_arrive`, DungeonGenerator가 lair 워프면 둥지를 만든다. WARNING 띠는 `scripts/WarningBand.gd`로 분리.
  - 테스트 플래그: `--warp=3:boss`(floor1|floor2|boss|lair_red|lair_blue|ranch).
- 검증(헤드리스, Mobile 렌더러): geartest 93 PASS / 0 FAIL / 스크립트 오류 0 / 엔진 ERROR 0(새 15개: 그림 0.78·몸 1·피격 판정, 잔상 배율, 줌 0.82·경계, Mobile 렌더러, 175px 하보크 적중, 보스 1.3배 판정, 가방 알 부화/결정, F1 열기·입력 차단·아이템 생성·강제 강화·치트 런타임 복귀(저장에 없음)·레벨/펫·워프 준비·F1 닫기). 워프 6곳 실제 도착·펫 28px 옆. 보스만: 18~40초, 막 보스 9판 모두 WARNING. 던전 통째 a1_s10·a2_s15·a3_s18 × 3직업 9판 클리어·사망 0·오류 0.

## 2026-12-03 (Mac) 4차: 스팀 화면 비율(캐릭터 1.0 · 줌 0.90 · 보스 1.25) · 세이브 보호 · 런타임 줌
- 3차의 0.78/0.82/1.3을 요청서대로 바꿨다: `player_base.visual_scale.scale` 1.0(Look 노드 구조는 그대로 둬서 숫자만 바꾸면 된다), `camera.zoom` 0.9, `gear.drops.boss_size` final·dragon 1.25.
- 세이브 보호: `Game.admin_save_guard`(패널을 처음 열 때 true, `admin_seen`), `Save.write_allowed()`가 저장만 막는다(불러오기·has_save는 그대로). 저장 형식은 바뀌지 않았다.
- 런타임 줌: `Game.cheat["zoom"]`(0 = 기본), `Game.camera_zoom()`, `ShakeCamera._ready`, `AdminPanel.set_zoom`. 저장 안 됨.
- 검증(헤드리스, Mobile + hdr_2d): geartest 95 PASS / 0 FAIL / 스크립트 오류 0 / 엔진 ERROR 0(바뀐·새 검사: 캐릭터 원본 1.0·피격 7px, 잔상 1.0, 기본 줌 0.90·경계가 0.80까지 수용, 보스 판정 22.1→27.6·그림 1.00→1.25, 세이브 보호 기본 ON·끄면 저장 허용, 줌 0.80/1.00/0.90 전환). 보스만: 막 보스 27~40초, 9판 모두 WARNING, 로그 `boss_size ×1.25 판정 28px`. 던전 통째 a2_s10·a3_s18 × 3직업 6판 클리어·사망 0·오류 0.


## 2026-12-04 (Mac) 6차: 밝은 캐주얼 개편(고양이 용사 · 햇살 필드 · 크림 UI) + 하보크 쇼크 연사
- 고양이 용사: `scripts/CatHero.gd`(시트 자르기·염색 굽기·머리 위치 메타), 그림 생성 `tools/build_cat_hero.py`. Player는 `_frames[묶음][0|1]`(down/up/side, *_idle, attack, dash, jump_*)을 쓰고 `_place_hat()`이 모자·귀를 프레임에 맞춘다.
- 밝은 타일·마을·제목·연금 패널: `tools/build_sunny_tiles.py`. 막 타일 경로·막 이름은 `tools/build_stages.py`에서 → `python tools/build_stages.py`.
- 몬스터 톤업: `tools/build_bright_monsters.py`(원본 → `*_bright`). 펫은 `Pet.pop()`·`Pet._outline()`.
- UI: `Game.panel_style`(어두운 바탕 → 크림, 회색 테 → 금테), `Game.button_style`, `Game.ui_ink`(밝은 글씨 → 진한 색), `Game._style_ui`(화면 위 글씨·버튼 자동 칠하기 + 쫀득 버튼), `UiPanel._header`(로열 블루 제목 띠), `PlayerHud._build_profile`.
- 그림 도구는 pillow·numpy가 필요하다(Mac에는 기본으로 없어 임시 가상환경으로 돌렸다).
- 자가 검사 추가: `cat_all_views`, `cat_hdr_safe`, `cat_hat_ears`, `havoc_fast_unlock`, `havoc_spam_stable`, `skill_input_buffer`, `sunny_act_themes`, `hdr_split`, `casual_ui_windows`, `ui_button_bounce`, `cat_profile_hud`. 전체 123 PASS / 0 FAIL / 스크립트 오류 0.

## 2026-12-03 (Mac) 5차: 우클릭 3단계 2.5D 스킬 · 펫 애니메이션/AI/진화 · 관리자 맵·필드 해금
- Player: `look`(Visual) `position.y` = 높이(`z_lift`, `lift()`·`reset_z()`), 땅 그림자 `shadow`(Sprite2D, 높이에 따라 작고 옅게). `_z_hold`가 0이 되면 무조건 땅으로(안전장치). `cancel_cast()`(무기 클래스가 바뀌면 `refresh_loadout`에서, `Game.portal_to_town`, `DungeonRun._next_floor`, `_die`) — `_cast_gen`이 바뀌면 남은 단계가 멈춘다. `_armor_t` 슈퍼아머(움찔·흔들림 없음). `zoom_punch()` → `ShakeCamera.punch()`(시작할 때 줌을 기준으로 상대값, 끝나면 정확히 복귀, 관리자 줌은 `set_base_zoom`). `_deal` opts `no_proc`: 벼락·유성·연쇄 폭발 안 함(다단 후속타·장판). `test_aim`: 자가 검사용 조준점.
- 스킬 수치는 `player_progression.advancement.classes.*.skill`(하보크 `rings`·`leap`·`pull_radius`·`field_*`, 피어싱 `backstep`·`pillars`·`pillar_damage`, 메테오 `vortex_radius`·`hover`·`chain_damage`·`crater_*`). 활 기본은 `weapon_classes.bow.skill` = `backstep_fan`. 지팡이 기본에 `bolts`·`bolt_damage`.
- `scripts/SkillField.gd`: 잔류 장판(group `skill_fields`, Fx 밑, 시전자가 없어지면 스스로 사라짐). 포탈·층 이동 때 `call_group("skill_fields","queue_free")`.
- `scripts/Pet.gd` 새로 씀: `frames(id)` 절차 프레임, `_body`(높이)·`_deco`(눈·왕관·뿔·구슬·말풍선), 상태 기계(follow·fetch·return·bark·heal_fly·heal_spin·windup·shake), `EVOLVE`. 데이터: 강아지 `skill.range` 110, 송아지 `wave_interval` 6, `pets.evolve`.
- 관리자: `Game.progress_view`("all"/"fresh", 저장 안 함)·`all_unlocked()`·`admin_progress()`(보호 OFF면 `unlocked.admin_all` 또는 `cleared` 비우기), `Game.start_ranch(free)`, `DungeonRun.reveal_all()`, `scripts/RanchGate.gd`. 테스트 플래그 `--admintest`(던전), `--skillpettest`(geartest 마지막 묶음만).
- 검증(헤드리스): geartest 112 PASS / 0 FAIL / 스크립트 오류 0 / 엔진 ERROR 0(새: 하보크 3단 링 각 1번·균열 5틱·장판 동안 벼락 0, 무기 교체 시 높이 0, 피어싱 백스텝·관통·화살기둥, 메테오 부양·분화구, 장판 정리, 줌 펀치 0.80/0.90/1.00 복귀, 펫 프레임·진화·달리기·강아지 안전장치·요정 치유 비행·한 마리, 관리자 해금/초기화·마을 지도 예외·황금 차원문). 던전 `--admintest`: 지도 0.04→1.00, 차원문 → 목장 입장, 목장 안 중복 방지. 막 최종 보스(스킬·붉은 비룡 Lv.5) 20~35초·WARNING 9/9·오류 0. 던전 통째 9판 클리어·사망 0·오류 0·층마다 펫 1마리.
