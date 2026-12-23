---
name: simple-camera
description: 피부 보정 방식을 골라 찍는 iOS 뷰티 카메라 (1단계 화면)
colors:
  bg: "#FFFFFF"
  grouped: "#F2F2F7"
  label: "#111111"
  label-2: "#636366"
  separator: "#E5E5EA"
  accent: "#E0245E"
  on-accent: "#FFFFFF"
  scrim: "rgba(0, 0, 0, 0.55)"
  hud: "rgba(28, 28, 30, 0.9)"
typography:
  title2:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "22px"
    fontWeight: 700
    lineHeight: "28px"
  headline:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "17px"
    fontWeight: 600
  subheadline:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "15px"
    fontWeight: 400
    lineHeight: "22px"
  subheadline-strong:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "15px"
    fontWeight: 600
  footnote-strong:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "13px"
    fontWeight: 600
  caption:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "12px"
    fontWeight: 500
  caption-strong:
    fontFamily: '-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif'
    fontSize: "12px"
    fontWeight: 700
rounded:
  sheet: "22px"
  thumb: "12px"
  capsule: "999px"
spacing:
  label-gap: "6px"
  sm: "8px"
  method-gap: "14px"
  md: "16px"
  edge: "24px"
  lg: "32px"
components:
  sheet:
    backgroundColor: "{colors.bg}"
    rounded: "{rounded.sheet}"
  method-thumb:
    rounded: "{rounded.thumb}"
    size: "56px"
  method-label:
    textColor: "{colors.label-2}"
    typography: "{typography.caption}"
  method-label-selected:
    textColor: "{colors.accent}"
    typography: "{typography.caption-strong}"
  shutter:
    backgroundColor: "{colors.accent}"
    rounded: "{rounded.capsule}"
    size: "76px"
  icon-button-floating:
    backgroundColor: "{colors.scrim}"
    textColor: "#FFFFFF"
    rounded: "{rounded.capsule}"
    size: "44px"
  icon-button-floating-pressed:
    backgroundColor: "#FFFFFF"
    textColor: "{colors.label}"
  icon-button-round:
    backgroundColor: "{colors.grouped}"
    textColor: "{colors.label}"
    rounded: "{rounded.capsule}"
    size: "48px"
  album-thumb:
    rounded: "{rounded.thumb}"
    size: "48px"
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.on-accent}"
    typography: "{typography.headline}"
    rounded: "{rounded.capsule}"
    height: "50px"
    width: "100%"
  button-secondary:
    textColor: "{colors.accent}"
    typography: "{typography.subheadline-strong}"
    height: "44px"
    padding: "0 16px"
  button-save:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.on-accent}"
    typography: "{typography.subheadline-strong}"
    rounded: "{rounded.capsule}"
    height: "34px"
    padding: "0 16px"
  button-save-disabled:
    backgroundColor: "{colors.grouped}"
    textColor: "{colors.label-2}"
  badge:
    backgroundColor: "{colors.hud}"
    textColor: "#FFFFFF"
    typography: "{typography.footnote-strong}"
    rounded: "{rounded.capsule}"
    height: "30px"
    padding: "0 14px"
  hud:
    backgroundColor: "{colors.hud}"
    textColor: "#FFFFFF"
    typography: "{typography.subheadline-strong}"
    rounded: "{rounded.capsule}"
    height: "44px"
    padding: "0 18px 0 14px"
---

# Design System: simple-camera

## Overview

**Creative North Star: "The Well-Made Standard"**

뷰티 카메라의 표준 구성(위 3:4 미리보기, 아래 흰 시트, 가운데 셔터)을 그대로 쓰고, 정렬과 간격과 디테일로 완성도를 낸다. 장식적인 비유나 독특한 세계관은 없다. 화면의 주인공은 사진이고, UI는 흰 시트 한 장과 강조색 하나로 끝난다.

완성도 기준은 SODA, BeautyPlus, B612다. 나란히 놓았을 때 정렬, 간격, 디테일이 밀리지 않아야 하지만 그 앱들의 배치, 아이콘, 색은 가져오지 않는다. 피하는 인상은 둘이다: 아이폰 기본 카메라와 똑같아 보이는 것, 개발자 테스트 도구처럼 보이는 것. 이전 시안(검은 OLED 바탕, 살구색 강조, 강도 슬라이더)은 사용자가 거절했고, 이 문서는 그것을 처음부터 대체한다.

**Key Characteristics:**
- 사진이 화면 위 520pt(3:4)를 채우고, 보이는 범위가 곧 저장 범위다.
- 흰 시트와 시스템 회색 위 검정 글자, 강조색은 장미빛 핑크 하나.
- 보정은 썸네일로 방식을 고르기만 한다. 강도 조절이 없다.
- SF Pro와 iOS 글자 스타일, SF Symbols 선 아이콘.
- 평면에 가깝다. 깊이는 흰 면과 회색 띠의 톤 차이로 내고, 그림자는 저장 HUD 하나뿐이다.

## Colors

흰 바탕과 시스템 회색의 중성 팔레트 위에 장미빛 핑크 하나만 얹는다. 프론트매터의 hex 값이 정본이며, `design/styles.css`의 `:root`와 이름과 값이 같다.

### Primary
- **Rose Accent** (`accent` #E0245E): 선택된 보정 방식의 링과 라벨, 셔터, 저장 캡슐, 주 버튼, 보조 텍스트 버튼. 흰 바탕 위 대비 4.58:1.
- **On Accent** (`on-accent` #FFFFFF): 강조색 면 위의 글자.

### Neutral
- **Sheet White** (`bg` #FFFFFF): 시트와 화면 바탕, 선택 링 안쪽의 2pt 틈.
- **System Gray** (`grouped` #F2F2F7): 사진 영역 바탕(편집 화면 레터박스), 시트 둥근 모서리 아래 띠, 전환 버튼 원, 권한 화면 아이콘 원, 비활성 저장 캡슐.
- **Ink** (`label` #111111): 제목, 본문, 아이콘.
- **Secondary Ink** (`label-2` #636366): 선택되지 않은 방식 라벨, 설명 문단, 비활성 저장 글자. 흰 바탕 5.99:1, `grouped` 위 5.37:1.
- **Hairline** (`separator` #E5E5EA): 앨범 썸네일의 1pt 테두리.
- **Photo Scrim** (`scrim` rgba(0, 0, 0, 0.55)): 사진 위에 뜨는 원형 버튼 바탕. 뒤 흐림 16pt와 함께 쓴다.
- **HUD Charcoal** (`hud` rgba(28, 28, 30, 0.9)): 원본 배지와 저장 HUD 바탕.

### Named Rules
**The One Rose Rule.** 강조색은 고른 것과 누를 것에만 쓴다. 장식, 배경 면, 사진 위에는 쓰지 않는다.

**The Untinted Frame Rule.** 사진 위에는 원본 비교 버튼, 원본 배지, 저장 HUD만 뜬다. 색 틴트, 그라디언트, 시트는 사진을 덮지 않는다. 사진이 바뀌는 것은 보정 결과뿐이다.

### 다크 모드 없음 (사용자 결정, 2026-12-13)
다크 모드는 지원하지 않는다. 앱 전체를 라이트 모드로 고정하고, 위 색 토큰을 시스템 다이내믹 색이 아닌 고정 색으로 쓴다.

## Typography

**Body Font:** SF Pro (`-apple-system, "SF Pro Text", "Apple SD Gothic Neo", system-ui, sans-serif`). 한글은 Apple SD Gothic Neo가 받는다. 따로 쓰는 디스플레이 서체는 없다.

### Hierarchy
pt 값은 시안의 기준 크기다. SwiftUI에서는 같은 크기의 iOS 글자 스타일에 굵기만 더해 Dynamic Type을 따르게 한다.
- **Title 2** (`title2`, 700, 22/28): 권한 화면 제목. `.title2` + bold.
- **Headline** (`headline`, 600, 17): 편집 내비 제목, 주 버튼 글자.
- **Subheadline** (`subheadline`, 400, 15/22): 권한 화면 설명. 줄 간격 22는 시안 값이다.
- **Subheadline Strong** (`subheadline-strong`, 600, 15): 저장 캡슐, 저장 HUD, 보조 텍스트 버튼.
- **Footnote Strong** (`footnote-strong`, 600, 13): 원본 배지.
- **Caption 1** (`caption` 500 / `caption-strong` 700, 12): 보정 방식 라벨. 선택되면 굵기가 700으로 오르고 색이 강조색으로 바뀐다.

## Layout

기준 화면은 iPhone 390×844pt다.
- **카메라:** 미리보기가 0~520pt(390×520, 3:4)를 채우고 상태 막대 뒤까지 그린다. 흰 시트는 520pt에서 시작한다. 시트 안에서 방식 썸네일 줄은 시트 위에서 56pt, 촬영 줄(높이 92pt)은 홈 인디케이터 영역 34pt 위에 앉는다. 촬영 줄은 앨범(48pt), 셔터(76pt), 전환(48pt)을 양 끝 정렬로 놓는다.
- **편집:** 내비 막대(위 54pt, 높이 44pt) 아래 100pt부터 520pt 높이의 사진 영역, 620pt부터 시트. 앨범 사진은 자르지 않고 contain으로 보여 주며, 남는 곳은 `grouped` 레터박스다.
- **권한 없음:** 세로 가운데 정렬 빈 상태, 좌우 32pt.
- **여백 리듬:** 화면 가장자리 24pt(`edge`), 썸네일 간격 14pt(`method-gap`), 썸네일과 라벨 사이 6pt(`label-gap`). 그 밖은 8/16/32pt(`sm`/`md`/`lg`).
- **터치 영역:** 모두 44pt 이상. 34pt 저장 캡슐은 위아래로 넓힌 44pt 히트 영역을 가진다.

**The Frame Is the Save Rule.** 미리보기에 보이는 범위와 저장되는 범위가 같다. 시트, 버튼 줄, 틴트가 3:4 프레임을 가리지 않는다.

**The Shared Edge Rule.** 썸네일 줄, 촬영 줄, 사진 위 원본 비교 버튼은 같은 24pt 가장자리를 쓴다. 원본 비교 버튼의 오른쪽 끝은 전환 버튼의 오른쪽 끝과 일직선이다.

## Elevation & Depth

평면에 가깝다. 시트는 그림자 없이 흰 면과 `grouped` 띠의 톤 차이로 사진과 갈라진다. 사진 위에 뜨는 버튼은 그림자 대신 반투명 `scrim`과 뒤 흐림(16pt)으로 읽힌다.

**Shadow Vocabulary**
- **HUD 그림자** (`0 6px 18px rgba(0, 0, 0, 0.18)`): 저장 HUD에만 쓰는 유일한 그림자.

선택 링, 앨범 헤어라인, 셔터 링은 CSS에서 `box-shadow`로 그렸지만 그림자가 아니라 테두리다(Shapes 참고).

**The Flat Sheet Rule.** 시트, 썸네일, 버튼에는 그림자를 주지 않는다. 그림자는 사진 위에 잠깐 떴다 사라지는 저장 HUD만 가진다.

## Shapes

- **시트:** 위 모서리만 22pt(`rounded.sheet`). 둥근 모서리 아래로는 사진이 아니라 `grouped` 띠가 보인다.
- **썸네일:** 보정 방식(56pt)과 앨범(48pt) 모두 12pt(`rounded.thumb`).
- **캡슐과 원:** 버튼, 배지, HUD는 모두 높이의 절반 반경이다(`rounded.capsule`, SwiftUI의 `Capsule`·`Circle`).
- **테두리:** 앨범 썸네일은 1pt `separator` 헤어라인. 선택된 방식 썸네일은 2pt 흰 틈 + 2pt 강조색 링. 셔터는 4pt 강조색 링 안에 58pt 원판.
- **사진 영역:** 3:4 프레임은 모서리를 둥글리지 않는다.

## Components

### 보정 방식 선택 (Signature)
썸네일 줄로 보정 방식을 고른다. 강도 조절은 없다.
- **구성:** 56pt 썸네일(12pt 반경) + 12pt 라벨. 왼쪽 정렬, 간격 14pt, 좌우 24pt. 방식이 늘면 줄이 가로로 스크롤된다.
- **목록:** `없음`(보정 끔), `classic`(기본값), `bright`(2026-12-21). 편집 화면의 썸네일은 고른 사진에 그 방식을 적용한 결과다. 카메라의 썸네일은 앱에 넣어 둔 고정 예시 사진이고 실시간 화면을 따라 바뀌지 않는다(사용자 결정, 2026-12-20). 사진은 사용자가 후보 다섯 장에서 골랐고, `없음`은 그 원본, `classic`과 `bright`는 같은 사진에 실제 보정을 건 결과다(지금 `bright` 그림은 2026-12-23의 얼굴형 보정을 넣기 전 결과다). 시안 HTML에는 예전 인물 사진이 남아 있다.
- **선택 상태:** 썸네일에 2pt 흰 틈 + 2pt 강조색 링, 라벨은 강조색 700. 선택되지 않은 라벨은 `label-2` 500.
- **위치:** 카메라 시트와 편집 시트에 같은 줄이 같은 자리(시트 위 56pt)로 들어간다.
- **접근성:** 단일 선택 그룹(시안은 radiogroup / radio, `aria-checked`).
- **시안의 대역:** 시안의 `classic` 썸네일과 미리보기는 CSS 대역(`.look-classic`)이다. 앱에서는 미리보기와 편집 화면 썸네일을 Metal 보정 패스가 만들고, 카메라 썸네일은 위의 고정 예시 사진이다. `bright`는 시안에 없고 앱에만 있다.

**The Pick, Don't Dial Rule.** 보정은 방식을 고르기만 한다. 슬라이더, 약·중·강 단계, 숫자 값을 두지 않는다.

### 셔터
76pt 원, 4pt 강조색 링 안에 58pt 강조색 원판. 촬영 줄 가운데에 놓인다.
- **미정:** 지금은 기본형(링 + 원판)이다. 더 개성 있는 셔터는 나중의 개선 후보다.

### 원본 비교 버튼
44pt 원, `scrim` 바탕 + 뒤 흐림 16pt, 흰 아이콘(`circle.lefthalf.filled`). 사진 오른쪽 아래(오른쪽 24pt, 아래 16pt), 엄지가 닿는 곳에 둔다. 누르고 있는 동안 원본을 보여 주고, 눌린 동안은 흰 바탕 + `label` 아이콘으로 바뀌며 화면 위쪽에 원본 배지가 뜬다. 카메라와 편집 화면 모두에 있다.

### 촬영 줄의 보조 버튼
- **앨범:** 48pt 사진 썸네일, 12pt 반경, 1pt `separator` 헤어라인.
- **전환:** 48pt `grouped` 원, `label` 아이콘(`arrow.triangle.2.circlepath.camera`).

### 버튼
- **주 버튼:** 전체 폭, 50pt 캡슐, 강조색 바탕 + 흰 Headline 글자(권한 화면 '설정 열기').
- **보조 텍스트 버튼:** 바탕 없이 강조색 Subheadline Strong, 높이 44pt(권한 화면 '앨범 사진 보정하기').
- **저장 캡슐:** 편집 내비 오른쪽, 34pt 캡슐(히트 영역 44pt), 강조색 바탕 + 흰 글자 '저장'. 저장 뒤에는 비활성 상태(`grouped` 바탕 + `label-2` 글자 '저장됨')가 된다.

### 내비 막대 (편집)
위 54pt, 높이 44pt. 왼쪽 뒤로 버튼(`chevron.left`), 가운데 '편집'(Headline), 오른쪽 저장 캡슐. 시스템 내비 막대의 자리와 크기를 따른다.

### 상태 표시
- **원본 배지:** 30pt 캡슐, `hud` 바탕, 흰 Footnote Strong '원본'. 원본 비교 중에만 뜬다.
- **저장 HUD:** 44pt 캡슐, `hud` 바탕, 흰 체크(`checkmark`) + Subheadline Strong '사진 보관함에 저장됨', HUD 그림자.

### 빈 상태 (카메라 권한 없음)
76pt `grouped` 원 안 34pt 아이콘, Title 2 제목, Subheadline 설명, 주 버튼 '설정 열기', 보조 텍스트 버튼 '앨범 사진 보정하기'. 권한이 없어도 앨범 보정으로 가는 길을 남긴다.

### 아이콘
앱에서는 SF Symbols를 쓴다. HTML의 SVG는 대역이고 주석에 대상 심볼 이름을 적어 두었다(`circle.lefthalf.filled`, `arrow.triangle.2.circlepath.camera`, `chevron.left`, `checkmark`). 권한 화면의 카메라 사선 아이콘은 `video.slash`다. `camera.slash`라는 심볼은 없다(iOS 27.2 시뮬레이터에서 테스트로 확인).

### 미정: 모션과 햅틱
아직 정하지 않았다. 정해야 할 순간은 셔터 누름, 선택 링 바뀜, 누르는 동안 원본으로 크로스페이드, 찍은 사진이 앨범 썸네일로 날아감, HUD 들어오고 나감이다. 햅틱 후보는 셔터에 impact, 방식 변경에 selection이다. 길이와 곡선 값은 정하지 않았다.

## Do's and Don'ts

### Do:
- **Do** 미리보기를 화면 맨 위 0~520pt(3:4)에 두고, 흰 시트를 520pt(편집 화면은 620pt)에서 시작한다.
- **Do** 보정 방식은 56pt 썸네일 줄로 보여 주고, 왼쪽 정렬하며, 방식이 늘면 가로 스크롤로 받는다.
- **Do** 선택 상태는 2pt 흰 틈 + 2pt `accent`(#E0245E) 링과 `accent` 700 라벨로 표시한다.
- **Do** 썸네일 줄, 촬영 줄, 원본 비교 버튼을 24pt 가장자리에 맞춘다.
- **Do** 편집 화면에서 앨범 사진을 자르지 않고 contain으로 보여 준다.
- **Do** 모든 터치 영역을 44pt 이상으로 둔다.

### Don't:
- **Don't** 강도 슬라이더나 약·중·강 단계를 넣지 않는다.
- **Don't** 얼굴 인식 여부를 화면에 표시하지 않는다.
- **Don't** 1단계 화면에 색감 필터(LUT) 줄을 넣지 않는다. 나중 단계에서 다시 추가할 수 있다.
- **Don't** 강조색을 장식, 배경 면, 사진 위에 쓰지 않는다. 강조색 글자는 흰 바탕에만 둔다(`grouped` 위에서는 4.11:1로 기준 미달).
- **Don't** 사진 위에 색 틴트, 그라디언트, 시트를 겹치지 않는다.
- **Don't** 아이폰 기본 카메라와 똑같아 보이게 만들지 않는다.
- **Don't** 개발자 테스트 도구처럼 보이게 만들지 않는다. 보정 방식을 맨 텍스트 목록으로 늘어놓지 않는다.
- **Don't** SODA, BeautyPlus, B612의 화면 배치, 아이콘, 색을 가져오지 않는다. 완성도만 기준으로 삼는다.
