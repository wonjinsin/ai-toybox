# simple-camera 아키텍처 (진입점)

simple-camera iOS 앱의 구조 규칙이다. 문서 우선순위는 PRODUCT.md(제품 사실),
spec·plan(`docs/harness-flow/`, 로컬 전용), 이 rules, DESIGN.md(화면 규칙) 순이다.
문서끼리 부딪치면 조용히 하나를 고르지 말고 사용자에게 묻는다.

## 불러오기와 상태

- 방식: Claude Code 전용 rules(이 폴더). Codex, Cursor 같은 다른 도구는 연결하지 않았다.
- `paths`가 없는 이 파일은 simple-camera 안에서 작업할 때 불러온다. 나머지 파일은
  `paths`에 맞는 파일을 Read·Write·Edit 도구로 다룰 때 불러온다.
- Bash의 `cat`, `sed`로 읽은 파일은 path 규칙을 깨우지 않는다. 구현 세션은 cwd를
  `simple-camera/`로 시작하거나, 손댈 파일을 Read 도구로 먼저 연다.
- 상태: 작성됨(2026-12-13), 로딩은 미확인. 새 세션에서 `/memory`로 확인한다.

## 작업별로 읽을 파일

| 작업 | 읽을 파일 |
|---|---|
| 계획, 리뷰 | 이 파일, 바뀌는 영역의 파일 |
| 보정 방식, 마스크, Metal | correction.md, concurrency.md, testing.md |
| 편집·카메라·권한 화면, 사진 저장 | screens.md, DESIGN.md, errors-logging.md |
| 앱 구성, Info.plist | composition.md |
| 실시간 미리보기, 세션, 스레드 | concurrency.md, screens.md |
| 테스트 추가 | testing.md |
| 프로젝트 설정, 포맷, 이름 | style.md, concurrency.md |
| rules 갱신 | 이 파일의 결정 기록과 검증 한계 |

## 폴더와 책임 (모두 `ios/` 아래, Task 1에서 만든다)

| 경로 | 책임 | 넣지 않는 것 |
|---|---|---|
| `SimpleCamera/App/` | `@main`, 객체 구성, 라이트 고정 | 화면 판단, 보정 판단 |
| `SimpleCamera/Design/` | DESIGN.md 토큰, 공용 뷰, 오류 문구 | 보정·저장 호출 |
| `SimpleCamera/Edit/` | 편집 화면, `EditModel` | MediaPipe·Metal 직접 호출 |
| `SimpleCamera/Camera/` | AVFoundation 세션, 미리보기, `CameraModel` | 보정 분기 |
| `SimpleCamera/Permission/` | 권한 없음 화면 | 권한 요청 밖의 동작 |
| `SimpleCamera/Photos/` | 사진 고르기 연결, 추가 전용 저장, 마지막 저장 썸네일 | 보정 |
| `SimpleCamera/Correction/` | 보정 방식 목록·기억, 파이프라인 | SwiftUI, AVFoundation, Photos |
| `.../Correction/SkinMask/` | `SkinMask`, `SkinMaskProvider`, MediaPipe 구현 | 보정 연산 |
| `.../Correction/Classic/` | 방식별 레시피(`ClassicRecipe`), 얼굴형 계산(`FaceWarp`), Metal 셰이더와 실행 | MediaPipe 호출 |
| `SimpleCamera/Shared/` | `AppError`, 로그 카테고리 | 제품 판단, 화면 문구 |
| `SimpleCamera/Resources/Models/` | 내려받은 모델 파일(git 제외) | 손으로 만든 파일 |
| `SimpleCamera/Resources/MethodSamples/` | 카메라 방식 줄의 고정 예시 사진(스크립트로 만듦, 원본 `design/assets/`) | 실제 지인 얼굴 사진, 상용 앱 결과 |
| `SimpleCamera/Resources/PrivacyInfo.xcprivacy` | 우리 코드가 쓰는 신고 대상 API와 그 이유(지금은 UserDefaults) | MediaPipe 몫(MediaPipe가 앱에 넣는 번들과 프레임워크에 따로 있다) |
| `SimpleCamera/Resources/Assets.xcassets/` | 앱 아이콘(라이트·다크·틴트, 원본 `design/logo/fan/`) | 색 토큰(`Design/`에 있다) |
| `SimpleCameraTests/` | 위와 같은 폴더 구조, `Fixtures/` | 앱 코드 |
| `project.yml`, `ExportOptions.plist`, `scripts/`, `README.md` | XcodeGen 설정, TestFlight 업로드 설정, 모델 받기, 비교 세트의 방식별 결과와 방식 예시 그림 만들기, 설치 순서 | 생성된 xcodeproj |

## 모든 변경에 적용되는 규칙

1. 참조 방향은 화면(App, Edit, Camera, Permission) → Correction, Photos → Shared다.
   Correction과 Photos는 화면 폴더의 타입을 쓰지 않는다. 한 모듈이라 컴파일러가 막지
   못하므로 리뷰에서 확인한다.
2. MediaPipe는 `SkinMaskProvider`(정지 사진)와 `LiveSkinMaskProvider`(실시간) 뒤에만 있다. Metal 단계는
   마스크를 입력으로 받는다.
3. 앨범 편집과 촬영은 `CorrectionPipeline` 하나를 같이 쓴다. 경로를 따로 만들지 않는다.
4. 객체 구성은 `App/`에서만 한다. 싱글턴, `static let shared`, DI 컨테이너를 만들지 않는다.
5. Swift 6 언어 모드, 기본 격리 MainActor. 무거운 이미지 작업은 nonisolated 타입의
   `@concurrent` 함수에서 한다(concurrency.md).
6. 영역을 넘는 오류는 `AppError` 하나다. 사용자에게 보이는 문구는 화면 쪽이 정한다.
7. 상용 앱의 값·LUT·셰이더·모델, 방식과 따로 고르는 색감 필터, 얼굴 인식 표시, 강도 조절, 다크 모드는
   만들지 않는다(spec).
8. 완료는 실제로 돌린 확인만 주장한다. 시뮬레이터 통과는 카메라와 미리보기 프레임 수를 증명하지 않는다.

## 결정 기록 (harness-flow setup의 Go 기준서 → 이 앱)

| 기준 파일 | 처리 | 이유, 다시 볼 조건 |
|---|---|---|
| source-tree, responsibilities | 변환 채택 | plan의 기능 폴더에 대응 |
| dependencies | 변환 채택 | 참조 방향과 App 구성. 자동 검사 도구 없음 |
| domain, behavior-ownership, behavior-example | 채택 | 판단은 값의 주인에게(correction.md) |
| ports | 일부 채택 | 대역이 필요한 경계만 프로토콜. use-case·command 층 없음 |
| service | 변환 채택 | `CorrectionPipeline`이 순서를 이야기처럼 보여 준다 |
| errors | 변환 채택 | `AppError` + 화면 문구. HTTP 상태는 해당 없음 |
| naming-and-signatures, types | 변환 채택 | Swift API Design Guidelines, 값 타입(style.md) |
| testing | 변환 채택 | Swift Testing, 미리 만든 마스크(testing.md) |
| logging | 일부 채택 | `os.Logger`. transaction_id·JSON 레코드는 요청이 없어 해당 없음 |
| lint-and-format | 변환 채택 | golangci 대신 Xcode 내장 swift-format |
| http-contract, http-dto, http-handler | 해당 없음 | 서버 없음(spec 범위 밖). 서버가 생기면 |
| persistence, transactions | 해당 없음 | DB 없음, UserDefaults 단일 값. 함께 써야 할 값이 생기면 |
| when/ 8개 | 해당 없음 | chi, zerolog, http-middleware, database-sql, ent-*, postgresql 안 씀 |

실시간 프레임 경로는 프레임과 그 마스크를 짝짓는 구조다. 실기기에서 잰 초당 약 28프레임을 사용자가
일단 받아들였다(2026-12-20, concurrency.md 실시간 프레임 경로).

## 검증과 한계

- 2026-12-13: 이 rules의 Swift 코드 블록을 그대로 뽑아 임시 패키지(Swift 6.2, 기본 격리
  MainActor)로 빌드했다. macOS에서 Swift Testing 3개 통과, 경고 0개. iOS 17 시뮬레이터 SDK
  타입 검사와 `swift-format lint --strict`도 통과했다. 보이지 않는 부분은 대역으로 채웠다.
- 2026-12-13 Task 1: 앱 프로젝트를 Xcode 27.2(Swift 6.4.2)로 빌드했다. MediaPipe 1.4.0이 링크되고
  두 모델을 불러오는 스모크 테스트가 시뮬레이터에서 통과했다. Metal, AVFoundation 코드는 아직 없다.
- 2026-12-14 Task 5·6: AVFoundation 세션, 촬영, 스냅샷 코드가 생겼다. 시뮬레이터에는 카메라가 없어
  `RecordingCameraSession` 대역 테스트와 화면 배치만 확인했다. 회전 90도, 전면 미러링, 미리보기와
  저장 범위가 같은지는 실기기 확인 전이다(screens.md 카메라 절).
- 2026-12-14 Task 7: 실시간 보정(`LiveCorrector`, MediaPipe `.liveStream`, `ClassicFrameRenderer`)과
  Metal 미리보기를 만들었다. 실시간 마스크는 실제 모델로, 프레임 렌더와 그리기 방향은 고정 이미지로
  시뮬레이터에서 확인했다(그리기 방향 테스트는 화면과 다른 텍스처에 그려서 틀렸다, 아래 실기기 줄).
  대역 세션으로 카메라 화면을 그려 재 보니 비교 버튼은 목업과 같은 자리
  (오른쪽 24pt, 아래 16pt)이고, '원본' 배지는 안전 영역 위 + `Spacing.sm`(iPhone 17 Pro에서 70pt)이다
  (앱을 그냥 켜면 카메라가 없어 나오지 않는다). 30fps와 실제 카메라 프레임의 보정·원본 전환은
  실기기 확인 전이다.
- 2026-12-14 Task 7 리뷰: 증분 빌드는 다시 컴파일한 파일의 경고만 보여 줘서, 앞 단계에서 생긴 Swift 6
  캡처 경고 7개를 놓쳤다. clean build로 0개를 확인했다(style.md 포맷과 검사).
- 2026-12-14 실기기(iPhone 13, iOS 27.2.1): 미리보기가 위아래로 뒤집혀 나왔다. Core Image가 레이어
  drawable과 픽셀 버퍼 텍스처에 위아래를 반대로 쓰는데 테스트가 픽셀 버퍼에 그렸다. 뒤집기를 빼고 테스트를
  drawable에 그리게 바꿨고, 사용자가 똑바로 보이는 것을 확인했다(screens.md). `OSSignposter` 첫 측정과
  실시간 MediaPipe GPU 전환은 concurrency.md에 있다. 전면 미러링과 저장 범위 = 미리보기 범위는 아직 실기기에서
  보지 않았다.
- 2026-12-17: Xcode 27.3(27C47)에서 전체 테스트를 다시 돌렸다. 새 Xcode에 Metal 컴파일 도구가 없어, 맥에
  남아 있던 27.2용 도구로 빌드했다. 실시간 미리보기를 프레임과 마스크 짝짓기로 바꿨고(concurrency.md),
  실기기 측정은 아직이다.
- 2026-12-20 실기기(iPhone 13, iOS 27.2.1): 짝짓기 미리보기를 쟀고(초당 28.2프레임, concurrency.md), 사용자가
  classic으로 고개를 움직여 보고 "괜찮다"고 했다. 전면 미러링과 저장 범위 = 미리보기 범위는 아직 보지 않았다.
- 2026-12-21: `bright`를 더했다(correction.md). 시뮬레이터에서 실제 모델과 셰이더로 확인했고, 실기기의 프레임 수와
  실제 카메라 색은 아직 보지 않았다. 마스크를 만들 때 얼굴·입술 지도가 늘었고(모든 방식), `bright`는 셰이더 단계도
  하나 많다(2026-12-22에 콧대 윤곽을 살리면서 둘이 됐다).
- 2026-12-23: `bright`에 콧대 하이라이트와 얼굴형 보정을 더했다(correction.md). 얼굴형은 얼굴이 있을 때만 도는 마지막
  셰이더 단계다. 시뮬레이터에서 그린 무늬로, 맥에서 좌표로 확인했다. 실제 얼굴에 건 모습은 사용자 확인 전이다.
- 2026-12-23 실기기(iPhone 13): 카메라의 기본 촬영 설정이 저장본의 얼굴을 미리보기보다 밝게 만드는 것을 재고, 저장본이
  미리보기와 같은 밝기가 되도록 바꿨다(screens.md 촬영). 바꾼 앱으로 찍은 사진은 사용자 확인 전이다.
- 2026-12-25: classic에 bright의 음영, 콧대 하이라이트, 얼굴형을 넣고 샤픈 단계를 없앴다(correction.md). 시뮬레이터에서
  실제 모델과 셰이더로 확인했다. 실기기의 프레임 수와 실제 카메라로 본 모습은 사용자 확인 전이다.
- 빌드 설정 이름과 값은 Xcode 27.2의 Swift.xcspec에서 다시 확인했다(concurrency.md).
