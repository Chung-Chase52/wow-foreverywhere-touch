# WoWForeverywhere Touch Project Rules

## 1. 배포 전 필수 자동 검증 (Pre-Release Gate)
- `addon/GenshinTouchBar/` 또는 `app/src/main/java/app/gamenative/wow/touch/` 코드를 수정한 뒤, **APK 빌드·커밋·릴리즈 배포 전에 반드시 아래 검증을 실행하고 100% 통과를 확인한다:**
  ```bash
  python3 tools/verify_addon.py
  ```
- `verify_addon.py`는 정적 회귀 검사 + Mock WoW Lua 런타임 실행 테스트(`lua tools/test_addon_runtime.lua`)를 함께 수행한다.
- 실패하면 원인을 해결하고 다시 통과할 때까지 절대 배포하지 않는다.
- 새로운 기능이나 버그 수정을 추가할 때는 해당 시나리오를 검증하는 테스트를 `tools/test_addon_runtime.lua` 또는 `tools/verify_addon.py`에도 함께 추가한다.

## 2. 기존 코드 상충(회귀) 점검 및 방향성 제시
- 변경을 적용하기 전과 검증 단계에서 **이전에 구현한 기능·제약 사항과 상충하는 부분이 있는지 반드시 확인**한다:
  1. `QuestieTracker:Disable()` 호출 금지 — 내부에 강제 `ReloadUI()`가 있어 설정 변경 시마다 리로드됨 (`trackerEnabled = false` + `Hide()`/`Update()` 사용).
  2. `MainMenuBar` / `MultiBarBottomLeft` 등 보호 프레임에 `Show()`/`Hide()`/`SetScale()` 호출 금지 — 전투 진입 시 Taint로 하단 스킬바가 사라짐.
  3. 일반 `OnClick`에서 직접 `ReloadUI()` / `C_UI.Reload()` 호출 금지 — 반드시 `SecureActionButtonTemplate` + `macrotext="/reload"` 사용.
  4. `WorldMapFrame` 위 커스텀 버튼·오버레이는 `TOOLTIP` Strata 사용 — `FULLSCREEN_DIALOG` 및 Questie/Polestar 고레벨 핀에 가려지지 않도록 유지.
  5. 그래픽 CVar(`RenderScale`, `shadowMode` 등)는 설정 조정 중 매번 호출하지 말고 값이 다를 때 로그인 1회 또는 `적용·저장` 클릭 시에만 적용.
  6. 키 바인딩 충돌 금지 — PC 기본 바(`1~6`, `F1~F5`) 및 `NumLock` 토글 영향을 받는 넘패드 숫자와 겹치지 않는 전용 키 유지 (`1~6: F7~F12`, `7~12: HOME/END/PAGEUP/PAGEDOWN/DELETE/NUMPADMULTIPLY`).
  7. `addon/GenshinTouchBar/GenshinTouchBar.lua` 수정 시 반드시 `app/src/main/assets/bundled_addons/GenshinTouchBar/GenshinTouchBar.lua`에 동기화.
  8. WoW / Polestar / Questie API는 추측하지 말고 실제 오픈소스 코드나 공식 문서로 먼저 확인한 뒤 구현.
- **기존 기능과 상충하거나 트레이드오프가 발견되면 임의로 덮어쓰지 말고, 상충 지점과 권장 해결 방향성을 사용자에게 먼저 제시한 뒤 진행한다.**

## 3. 릴리즈 규격
- GitHub Release(`--repo Chung-Chase52/wow-foreverywhere-touch`) 업로드 에셋 파일명은 `AppUpdater.kt` 호환을 위해 항상 `WoW-Foreverywhere.apk`를 사용한다.
