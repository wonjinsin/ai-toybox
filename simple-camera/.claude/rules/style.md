---
paths:
  - "ios/**/*.swift"
  - "ios/project.yml"
---
# Style: 이름, 시그니처, 포맷

## 이름 (Swift API Design Guidelines)

- 타입 이름은 역할을 말한다: `XxxModel`(화면 상태), `XxxProvider`(외부 시스템에서 값을 구함),
  `XxxCorrector`(보정 실행), `XxxStore`(UserDefaults 기억), `XxxSaver`(사진 보관함 쓰기).
- `Manager`, `Helper`, `Util`, `Common`, 이름만 바꾸는 typealias를 만들지 않는다.
- 메서드는 하는 일을 말한다: `apply(_:to:)`, `skinMask(for:)`, `save(_:)`. `get` 접두어는 없다.
- 저장 프로퍼티와 init 인자는 역할 이름을 그대로 쓴다(`skinMaskProvider`, `methodStore`).
  하나로 뭉뚱그린 `service`, `repo`, `manager`는 쓰지 않는다.

## 시그니처와 타입

- 프로토콜 메서드와 영역 경계 함수(파이프라인, provider, corrector, saver)는 인자 4개까지.
  5개 이상이면 이름 있는 입력 struct로 묶는다. 같은 타입 인자가 바뀌기 쉬우면 더 일찍 묶는다.
- 값은 struct·enum, 정체성과 수명이 있는 자원(세션, Metal 장치, MediaPipe 인스턴스)은
  final class나 actor다. 상속용 base class를 만들지 않는다.
- Optional의 nil이 무엇을 뜻하는지 선언의 문서 주석에 적는다(예: `nil` = 얼굴 없음).
- 앱 코드에서 `!` 강제 언래핑, `try!`, `fatalError`로 실패를 넘기지 않는다. 테스트는 `#require`.
- 접근 수준은 기본 internal, 주입받은 의존성은 `private let`. 한 모듈이라 `public`은 쓰지 않는다.

## 파일

- 파일 하나에 주요 타입 하나, 파일 이름은 그 타입 이름이다. 그 타입의 extension은 같은 파일에.
- 파일은 400줄 안쪽을 목표로 하고 800줄을 넘기지 않는다. 길어지면 책임으로 나눈다.
- 셰이더는 `Correction/Classic/` 안의 `.metal` 파일이고, 단계마다 함수 하나다.

## 포맷과 검사

- Xcode에 들어 있는 swift-format(Xcode 27.2의 6.4.4 확인)을 기본 설정으로 쓴다.
  `.swift-format` 파일을 따로 두지 않는다. 기본값은 들여쓰기 2칸, 한 줄 100칸이다.
- 검사: `xcrun swift-format lint --strict --recursive SimpleCamera SimpleCameraTests`.
- 고치기는 이번 변경에서 손댄 파일에만 `xcrun swift-format format --in-place <파일>`로 한다.
  저장소 전체를 한 번에 다시 포맷하지 않는다.
- lint 경고를 끄는 주석이나 설정 예외를 혼자 추가하지 않는다. 코드를 고치고, 안 되면 묻는다.
- "경고 없음"은 `xcodebuild clean` 뒤의 빌드 출력으로만 말한다. 증분 빌드는 다시 컴파일한 파일의
  경고만 보여 준다. 찾을 때는 `grep -E '\.(swift|metal):[0-9]+:[0-9]+: warning:'`처럼 경로가 앞에 오는
  형식에 맞춘다.

## 주석, 문서, 커밋

- 코드 주석은 영어로, 무엇보다 왜를 적는다. 뻔한 주석은 쓰지 않는다.
- 문서(README, rules, plan)는 한국어다. 커밋 메시지는 영어 conventional commits다.
- 이름, 경로, 테스트를 바꾸면 이 rules의 예시와 경로도 같은 변경에서 고친다.
