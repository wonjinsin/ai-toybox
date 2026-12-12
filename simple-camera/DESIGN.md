---
name: simple-camera
description: 자연스러운 피부 보정을 상용 뷰티 앱과 나란히 비교하기 위한 iOS 카메라
colors:
  oled-black: "#000000"
  toast-surface: "#1C1C1E"
  overlay-light: "rgba(255,255,255,0.12)"
  overlay-dark: "rgba(0,0,0,0.55)"
  text-primary: "#FFFFFF"
  text-secondary: "#A3A3A3"
  text-inactive: "#8A8A8A"
  apricot: "#F5B48C"
  on-apricot: "#1C1410"
typography:
  heading:
    fontFamily: "SF Pro Display"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: "28px"
  title:
    fontFamily: "SF Pro Text"
    fontSize: "17px"
    fontWeight: 600
  label:
    fontFamily: "SF Pro Text"
    fontSize: "15px"
    fontWeight: 600
  body:
    fontFamily: "SF Pro Text"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: "22px"
  chip:
    fontFamily: "SF Pro Text"
    fontSize: "13px"
    fontWeight: 500
  caption:
    fontFamily: "SF Pro Text"
    fontSize: "12px"
    fontWeight: 400
rounded:
  album-thumb: "10px"
  preset-thumb: "12px"
  pill: "999px"
spacing:
  xs: "6px"
  sm: "8px"
  md: "12px"
  edge: "20px"
  lg: "24px"
  xl: "32px"
components:
  button-primary:
    backgroundColor: "{colors.apricot}"
    textColor: "{colors.on-apricot}"
    rounded: "{rounded.pill}"
    height: "50px"
  button-save:
    backgroundColor: "{colors.apricot}"
    textColor: "{colors.on-apricot}"
    rounded: "{rounded.pill}"
    height: "36px"
    padding: "0 16px"
  chip-status:
    backgroundColor: "{colors.overlay-light}"
    textColor: "{colors.text-primary}"
    typography: "{typography.chip}"
    rounded: "{rounded.pill}"
    height: "28px"
  button-icon:
    backgroundColor: "{colors.overlay-light}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.pill}"
    size: "44px"
  shutter:
    backgroundColor: "{colors.text-primary}"
    rounded: "{rounded.pill}"
    size: "72px"
  toast:
    backgroundColor: "{colors.toast-surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.pill}"
    height: "40px"
---

<!-- SEED: 구현 전에 ui-ux-pro-max로 잡은 첫 디자인이다. SwiftUI 코드가 생기면 /impeccable document 로 실제 토큰과 컴포넌트를 다시 캡처한다. -->

# Design System: simple-camera

## Overview

**미리보기가 주인공이고, UI는 그 둘레의 검은 액자다.** 이 앱은 피부 보정 결과를 BeautyPlus, SODA와 눈으로 비교하려고 만든다. 그래서 화면에서 색을 가진 것은 사진뿐이어야 하고, UI 색이 피부색 판단을 흐리면 안 된다.

- 스타일: 미니멀 + OLED 다크. ui-ux-pro-max의 제품 분류 "Photo Editor & Filters" 추천(Minimalism & Swiss Style + Dark Mode OLED, 어두운 편집 배경 + 필터 미리보기 줄)을 따랐다.
- 다크 모드만 있다. 카메라와 사진 편집은 어두운 배경이 표준이고, 밝은 배경은 사진의 밝기 판단을 왜곡한다.
- 움직임은 결과를 설명할 때만 쓴다. 강도 스냅, 원본 비교 전환, 저장 토스트 정도다. 줄이기 동작 설정을 따른다.
- 시안: [simple-camera 첫 디자인 캔버스](https://claude.ai/artifact/BR1AkHXfyNyBA3JnpFp6qn) (비공개, 화면 6개)

ui-ux-pro-max 결과 중 버린 것과 이유:

- 보라·남색 팔레트(`#7C3AED` 등): 뷰파인더 둘레의 채도 높은 색이 피부색 판단을 방해한다.
- Inter, Playfair Display 같은 웹 폰트와 Phosphor 아이콘: 네이티브 앱이라 SF Pro와 SF Symbols를 쓴다.
- Hero, Testimonials 같은 랜딩 페이지 패턴과 hover·breakpoint 체크리스트: 웹 마케팅 페이지용이라 해당 없다.

## Colors

무채색 바탕에 강조색 하나만 쓴다.

### Primary

- **살구색 (apricot):** 선택 상태와 주 버튼에만 쓴다. 선택된 탭 아래 점, 선택된 필터 테두리, 슬라이더의 채워진 부분, 얼굴 인식 점, 저장 버튼이다. 피부 톤과 같은 계열이라 미리보기 옆에 있어도 색 판단을 덜 방해한다.

### Neutral

- **OLED 검정:** 모든 화면의 바탕이다.
- **반투명 흰색 (overlay-light):** 뷰파인더 위 칩과 아이콘 버튼 배경이다.
- **반투명 검정 (overlay-dark):** 사진 위에 올라가는 배지와 원본 비교 버튼 배경이다.
- **글자:** 주 글자는 흰색, 보조 글자는 `text-secondary`(검정 위 대비 약 8:1), 선택 안 된 탭은 `text-inactive`(약 6:1)다.

### Named Rules

**The Neutral Frame Rule.** 뷰파인더와 사진 둘레에는 살구색 외의 유채색을 쓰지 않는다. 살구색도 선택 상태를 표시하는 작은 면적에만 쓴다. 확인: 화면을 흑백으로 바꿨을 때 사진 밖에서 사라지는 정보가 없어야 한다.

## Typography

SF Pro만 쓰고, 모든 글자는 Dynamic Type 스타일로 지정한다. 고정 크기 폰트는 쓰지 않는다.

### Hierarchy

| 역할 | 크기·굵기 | SwiftUI 스타일 | 쓰는 곳 |
|---|---|---|---|
| heading | 22 / Bold | `.title2` | 권한 안내 화면 제목 |
| title | 17 / Semibold | `.headline` | 편집 화면 제목, 주 버튼 |
| label | 15 / Semibold | `.subheadline` + semibold | 슬라이더 이름, 탭, 저장 버튼 |
| body | 15 / Regular | `.subheadline` | 안내 문장 |
| chip | 13 / Medium | `.footnote` | 얼굴 상태 칩, 원본 배지 |
| caption | 12 / Regular | `.caption` | 강도 눈금, 필터 이름, 보조 안내 |

강도 값처럼 바뀌는 숫자는 고정폭 숫자(`monospacedDigit()`)로 써서 값이 바뀔 때 글자가 흔들리지 않게 한다.

## Layout

카메라 화면은 위에서 아래로 다섯 층이다. 편집 화면도 같은 순서를 따른다.

1. **상단 줄:** 가운데에 얼굴 상태 칩, 오른쪽에 원본 비교 버튼. 상단 safe area 바로 아래.
2. **뷰파인더:** 화면 폭을 꽉 채우는 3:4 사진 영역.
3. **조절 패널:** 선택한 탭에 따라 피부 보정 슬라이더나 필터 줄이 들어간다. 높이는 두 탭이 같아서 탭을 바꿔도 뷰파인더가 움직이지 않는다.
4. **탭:** 보정, 필터 2개. 1단계에는 이 둘뿐이다.
5. **촬영 줄:** 왼쪽 앨범, 가운데 셔터, 오른쪽 전면·후면 전환. 하단 safe area 위.

좌우 여백은 20pt(`edge`)이고, 간격은 6·8·12·24·32 단위만 쓴다.

## Elevation & Depth

그림자로 층을 만들지 않는다. 사진 위에 올라가는 요소는 반투명 배경으로만 구분한다. 유일한 예외는 슬라이더 손잡이의 작은 그림자다. 사진 밝기와 상관없이 손잡이가 보여야 해서 둔다.

## Shapes

- 버튼, 칩, 토스트는 모두 알약 모양이다.
- 썸네일만 각진 모서리를 쓴다. 앨범 썸네일 10pt, 필터 썸네일 12pt.
- 셔터는 흰 링(4pt) 안에 흰 원이 있는 형태다.

## Components

- **피부 보정 슬라이더:** 0–100 연속 값. 약 30, 중 60, 강 90에서 걸리고, 걸릴 때 가벼운 햅틱을 준다. 현재 값을 "중 60"처럼 단계 이름과 숫자로 항상 보여준다. 비교 실험에서 같은 강도를 다시 맞출 수 있어야 해서 숫자를 숨기지 않는다. VoiceOver에는 "중간, 60"처럼 읽힌다.
- **필터 줄:** 직접 만든 LUT 프리셋을 가로로 스크롤한다(원본, 맑게, 따뜻하게, 차분하게, 필름, 흑백). 썸네일 52pt, 선택된 것은 살구색 테두리와 굵은 이름. 한 번에 하나만 고르는 radio 의미로 접근성 정보를 단다.
- **얼굴 상태 칩:** "얼굴 인식됨"이면 살구색 점, "얼굴 없음 · 필터만 적용"이면 빈 원. 색만으로 상태를 알리지 않고 항상 글자를 같이 쓴다.
- **얼굴이 없을 때:** 피부 보정 슬라이더를 흐리게 비활성화하고, 아래에 "얼굴이 보이면 설정한 강도로 다시 켜져요"를 보여준다. 설정값은 유지한다. 색감 LUT는 계속 적용된다.
- **원본 비교:** 누르고 있는 동안만 원본을 보여주고 손을 떼면 보정본으로 돌아간다. 누르는 동안 사진 왼쪽 위에 "원본" 배지가 뜬다. 카메라와 편집 화면 모두에 있다.
- **편집 화면:** 촬영 직후와 앨범에서 고른 사진이 같은 화면을 쓴다. 왼쪽 위 뒤로, 오른쪽 위 저장.
- **저장 토스트:** "사진 보관함에 저장됨"을 사진 위 가운데에 띄우고 몇 초 뒤 사라진다. 포커스를 가져가지 않고 VoiceOver에 알린다.
- **카메라 권한 없음:** 이유 한 줄, "설정 열기" 주 버튼, 앨범 사진 보정으로 가는 보조 버튼. 앨범 보정은 카메라 권한 없이 쓸 수 있어서 출구로 둔다.
- **아이콘:** SF Symbols를 쓴다(뒤로 `chevron.left`, 원본 비교 `circle.lefthalf.filled`, 저장 완료 `checkmark` 등). 아이콘만 있는 버튼에는 접근성 이름을 단다.

## Do's and Don'ts

- **Do:** 모든 터치 영역은 최소 44×44pt로 한다. 셔터는 72pt다.
- **Do:** 탭을 바꾸거나 얼굴 상태가 바뀌어도 뷰파인더의 위치와 크기를 유지한다.
- **Do:** 글자는 Dynamic Type 최대 크기에서도 잘리지 않게 줄바꿈한다.
- **Don't:** BeautyPlus, SNOW, SODA의 화면 배치, 아이콘, 프리셋 이름, 색을 가져오지 않는다. 목표는 비교이고 복제가 아니다.
- **Don't:** 2단계 이후 기능(잡티 제거, 얼굴형, 눈 크게, 메이크업)의 자리를 미리 만들지 않는다.
- **Don't:** 이모지를 아이콘으로 쓰지 않는다.
- **Don't:** 사진 위에 그라데이션 덮개나 장식용 블러를 깔지 않는다. 사진의 색과 밝기가 바뀌어 보인다.
