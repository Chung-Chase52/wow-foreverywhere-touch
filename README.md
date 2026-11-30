<div align="center">

# WoW Foreverywhere Touch

**안드로이드 스마트폰에서 원신식 터치 조작으로 즐기는 World of Warcraft: Forever**

[![Latest Release](https://img.shields.io/github/v/release/Chung-Chase52/wow-foreverywhere-touch?label=release&color=38bdf8)](https://github.com/Chung-Chase52/wow-foreverywhere-touch/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Chung-Chase52/wow-foreverywhere-touch/total?color=22c55e)](https://github.com/Chung-Chase52/wow-foreverywhere-touch/releases)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-a8a08f)](LICENSE)

**[최신 APK 다운로드 (Releases)](https://github.com/Chung-Chase52/wow-foreverywhere-touch/releases/latest)**

</div>

---

## 주요 특징

### 1. 원신식 모바일 터치 오버레이 (`GenshinTouchOverlay`)
- **시점 기준 360° 아날로그 이동**: 좌측 가상 조이스틱이 와우 네이티브 게임패드 스틱(`ANALOG_GAMEPAD`)으로 동작해, 카메라가 보고 있는 방향을 기준으로 360° 자유롭게 이동합니다. *(상단 메뉴에서 `W·S·Q·E` 8방향 게걸음 모드로도 전환 가능)*
- **카메라 회전 & 탭 자동 분리**:
  - **빈 화면 드래그**: 마우스 우클릭 상대 이동으로 시점과 캐릭터가 부드럽게 함께 회전
  - **짧은 탭**: 정확한 좌표로 좌클릭 전달 (몬스터 타겟팅, NPC 대화, 인게임 UI 클릭)
  - **두 손가락 핀치**: 카메라 줌 인 / 줌 아웃
- **멀티터치 지원**: 왼손 조이스틱 이동 + 오른손 카메라 회전 + 스킬 버튼을 동시에 눌러도 간섭 없이 동작합니다.
- **자유로운 위치 편집 & 캘리브레이션**: 상단 `터치 UI` 칩에서 버튼 개별 드래그 배치, 크기, 카메라 회전 감도를 실시간 조절할 수 있습니다.

### 2. 전용 인게임 Lua 애드온 (`addon/GenshinTouchBar`)
- 안드로이드 터치 버튼(`F1~F6`)과 1:1로 매칭되는 원형 부채꼴 스킬바를 인게임에 표시합니다.
- 드루이드 변신(표범/곰/은신/탈것) 및 액션바 페이지 전환을 실시간으로 동기화합니다.
- 로그인 시 `GamePadEnable 1`을 자동으로 켜서 360° 시점 기준 이동이 바로 작동하도록 설정합니다.
- 명령어: `/gtb` (설정창) · `/gtb unlock` / `lock` · `/gtb hidebar` · `/gtb quest` · `/gtb reset`

### 3. 인앱 자동 업데이트
- `Chung-Chase52/wow-foreverywhere-touch`의 GitHub Releases와 연동되어, 새 버전이 올라오면 앱 실행 시 자동으로 업데이트 팝업 → 다운로드 → 설치까지 진행됩니다.

---

## 설치 방법

1. **[최신 Release](https://github.com/Chung-Chase52/wow-foreverywhere-touch/releases/latest)**에서 `WoW-Foreverywhere.apk`를 받아 안드로이드 기기에 설치합니다.
2. *(선택)* 원형 스킬바 UI를 함께 쓰려면 이 저장소의 [`addon/GenshinTouchBar`](addon/GenshinTouchBar) 폴더를 기기의 WoW 애드온 경로(`_forever_/Interface/AddOns/GenshinTouchBar`)에 복사합니다.
3. 앱을 실행해 게임을 시작하면 상단 `터치 UI`가 자동으로 활성화됩니다.

---

## 요구 사양

| 항목 | 사양 |
| :--- | :--- |
| **칩셋** | Snapdragon 8 시리즈 (Adreno 7xx / 8xx GPU) |
| **OS** | Android 10 이상 (64-bit) |
| **저장공간** | 게임 데이터 약 80 GB + 앱/런타임 약 4 GB |

---

## 로컬 빌드

```bash
./gradlew :app:assembleModernDebug
```

빌드된 APK는 `app/build/outputs/apk/modern/debug/app-modern-debug.apk`에 생성됩니다.

---

## 라이선스 및 출처

- 라이선스: [GPL-3.0](LICENSE)
- 기반 프로젝트: [WoWForeverywhere](https://github.com/YoruDev-Ryland/WoWForeverywhere)
- 이 프로젝트는 비공식 커뮤니티 프로젝트이며 Blizzard Entertainment와 무관합니다.
