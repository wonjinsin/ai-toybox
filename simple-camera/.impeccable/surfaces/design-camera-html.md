---
version: 1
slug: "design-camera-html"
primary_target: "design/camera.html"
related_targets: ["design/camera-compare.html","design/edit.html","design/edit-saved.html","design/permission.html"]
---

# simple-camera 1단계 화면 (HTML 시안)

- 범위: 카메라, 원본 비교, 편집, 저장 완료, 카메라 권한 없음. iOS 화면을 HTML로 그린 시안이며, SwiftUI 구현 때 옮긴다.
- 모드: Operate
- 사용자: 개발자와 지인. 셀카와 남을 찍어주는 사진을 비슷하게 찍는다.
- 일: 보정 방식(없음, classic)을 고르고 찍거나, 앨범 사진에 같은 보정을 걸어 저장한다.
- 제약: 강도 조절, 색감 필터, 얼굴 인식 표시 없음 (사용자 결정). 보정 방식 목록은 늘어날 수 있어야 한다. 완성도 기준은 SODA, BeautyPlus, B612이며 그 앱들의 배치, 아이콘, 색은 가져오지 않는다.
- 다크 모드 없음, 라이트 고정 (사용자 결정). 앱 이름은 심플 카메라 (사용자 결정, 2026-12-24).

## Direction contract

THESIS: 뷰티 카메라의 표준 구성(위 미리보기, 아래 흰 시트, 가운데 셔터)을 그대로 쓰고, 정렬과 간격, 사진을 최대한 크게 보여주는 화면, 최소한의 조작으로 완성도를 낸다. 거부하는 것은 아이폰 기본 카메라 복제와 개발자 도구 같은 맨 화면이다.

OWN-WORLD: 흰 시트와 시스템 회색(#F2F2F7) 위에 검정 글자, 강조색은 장미빛 핑크 #E0245E 하나만 선택 상태와 주 버튼에 쓴다. SF Pro와 iOS 글자 스타일, SF Symbols 계열 선 아이콘, 큰 둥근 모서리의 시트와 사진 썸네일 선택지.

STORY: 사용자는 보정 방식 썸네일(없음, classic)을 고르고, 원본 버튼을 눌러 차이를 확인한 뒤 찍는다. 앨범 사진도 같은 썸네일 줄로 고쳐 저장한다.

FIRST VIEWPORT: 3:4 미리보기가 화면 맨 위 0~520pt를 채운다. 상태 막대 뒤까지 그리며, 보이는 범위와 저장 범위가 같다. 원본 비교 버튼은 사진 오른쪽 아래(엄지가 닿는 곳, 오른쪽 끝을 전환 버튼과 맞춤)에 뜬다. 흰 시트(위 모서리 22pt 둥글게)는 520pt에서 시작해 사진을 가리지 않고, 둥근 모서리 아래는 #F2F2F7 띠다. 시트 안에 보정 방식 사진 썸네일 줄(없음, classic, 사용자 요청으로 예전 필터 줄 모양을 씀, 왼쪽 정렬, 방식이 늘면 옆으로 넘김), 그 아래에 앨범, 셔터(76pt), 전환이 한 줄로 놓인다. 두 줄의 좌우 여백은 24pt로 같다. 편집 화면은 앨범 사진을 자르지 않고(contain) 보여준다.

FORM: 카테고리 표준(canon), 사용자가 직접 고른 기본 선택지. seed:edac71ed8eb13c35

FINISH: "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"
