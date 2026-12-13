---
paths:
  - "ios/SimpleCamera/**/*.swift"
  - "ios/project.yml"
---
# Concurrency: 격리, 취소, 스레드

## 빌드 설정 (Xcode 27.2 Swift.xcspec에서 확인)

| 설정 | 값 | 이유 |
|---|---|---|
| `SWIFT_VERSION` | `6.0` | Swift 6 언어 모드, 데이터 경쟁 검사 전체 |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` | 표시 없는 코드는 MainActor. 앱·테스트 타깃 모두 |

- `SWIFT_APPROACHABLE_CONCURRENCY`, `SWIFT_STRICT_CONCURRENCY`는 Swift 5 모드에서만 적용되므로
  넣지 않는다.

## 기본은 MainActor, 예외는 명시

- 규칙: 화면 모델, View, UserDefaults 저장소는 기본 격리(MainActor) 그대로 둔다.
- 메인 밖에서 도는 타입은 선언에 `nonisolated`를 붙인다: `CorrectionPipeline`,
  `SkinMaskProvider` 구현, `ClassicCorrector`, 카메라 프레임 처리, 그 사이를 오가는 값.
  바뀌는 상태를 가진 구현은 `actor`로 둔다(`MediaPipeSkinMaskProvider`는 처음 쓸 때 모델을
  불러 담아 둔다). extension 안에 선언한 타입도 기본 MainActor이니 `nonisolated`를 붙인다.
- 무거운 이미지 작업(MediaPipe, Metal, 큰 이미지 변환)은 `@concurrent` async 함수로 만들어
  어떤 호출자에서 불러도 메인 액터에서 돌지 않게 한다. actor의 메서드는 이미 그 actor에서
  돌므로 `@concurrent`가 필요 없다(`MediaPipeSkinMaskProvider.skinMask(for:)`).
- 사진을 고르면 원본 디코딩, 화면 사본(긴 변 2048), 썸네일을 `PhotoDecoder`가 한 번에 메인
  밖에서 만든다. 화면 모델의 init에서 큰 이미지를 줄이지 않는다.
- 예시: correction.md의 `CorrectionPipeline`(nonisolated 타입, `@concurrent func apply`)과
  screens.md의 `EditModel`(MainActor 모델이 `await`로 넘김)이 이 설정에서 빌드된다.
- 확인: 앱 타깃이 경고 없이 빌드되고, 무거운 함수에 `@concurrent`가 붙어 있다(리뷰).

## 취소

- 긴 단계 사이에서 `Task.checkCancellation()`을 부른다(correction.md `CorrectionPipeline.apply`).
- 편집 화면은 방식마다 결과를 미리 만들어 두므로 방식 선택이 작업을 취소하지 않는다(screens.md).
  새 작업이 이전 결과를 무효로 만드는 곳은 결과를 화면에 넣기 전에 취소를 다시 확인한다.
- `CancellationError`는 오류 문구로 보이지 않는다.
- `Task.detached`는 우선순위와 취소를 끊으므로 쓰지 않는다. 꼭 필요하면 이유를 주석에 적는다.

## 경계 넘기

- 격리를 넘는 값은 `Sendable`이다. `@unchecked Sendable`과 `nonisolated(unsafe)`는 왜 안전한지
  같은 줄 주석으로 적을 때만 쓴다.
- 콜백 API(AVFoundation 델리게이트, MediaPipe `liveStreamResultHandler`)는 임의 스레드에서
  불린다. 콜백 안에서 화면 상태를 바꾸지 않고, 주인 액터로 넘긴 뒤 바꾼다.
- 오래 사는 Metal 장치와 커맨드 큐는 한 주인이 갖고 init에서 만든다. MediaPipe 인스턴스는
  모델 파일이 없어도 앱이 열리도록 provider actor가 처음 쓸 때 한 번 만들어 담아 둔다.

## 카메라와 실시간 경로

- `AVCaptureSession` 구성·시작·정지는 전용 직렬 큐에서 한다. 메인 스레드에서 `startRunning()`을
  부르지 않는다(`AVFoundationCameraSession`, 큐에서만 만지는 상태라 `@unchecked Sendable`).
- 시작·전환·정지 호출은 `CameraModel`이 앞 호출을 기다린 뒤 넘긴다(`sessionTask`). 편집 화면을
  열고 닫거나 전환을 빠르게 눌러도 세션이 받는 순서가 화면이 요청한 순서와 같다. 그 호출에 따른
  상태(`cameraStatus`, `cameraPosition`)도 같은 큐 안에서 호출이 끝난 뒤 바꾼다.
- 촬영(`capturePhoto()`)도 같은 순서 안에 넣어 촬영 도중 전환·정지가 끼어들지 않게 한다. 디코딩,
  3:4 자르기, 보정, 저장은 순서 밖에서 하므로 그동안 다음 세션 호출이 기다리지 않는다.
- 사진 출력 델리게이트(`PhotoCaptureDelegate`)는 촬영 한 번마다 만들고, 그 촬영이 끝날 때까지 잡아 둔다
  (`inFlightCapture`, 세션 큐에서만 만진다). 처리 콜백은 결과를 담아 두기만 하고, continuation은
  요청의 마지막 콜백(`didFinishCaptureFor`)에서 한 번 재개한다. 사진이 오지 않고 끝나도 세션 순서가
  멈추지 않는다(`PhotoCaptureDelegateTests`).
- 방식 썸네일용 스냅샷은 `SnapshotMaker`가 자기 직렬 큐에서 만든다(1초 간격, 긴 변 640). 큐에서만
  만지는 상태라 `@unchecked Sendable`이다. `AsyncStream`은 `.bufferingNewest(1)`이라 모델이 렌더하는
  동안 들어온 스냅샷은 최신 하나만 남는다.
- 프레임은 전용 큐에서 받아 처리하고, 처리 중이면 새 프레임은 버린다(지연보다 최신 프레임).
- 미리보기에서는 직전 마스크를 다시 써도 된다. 재사용 간격은 상수 하나로 둔다(plan Task 7).
- 프레임마다 로그를 쓰지 않는다. 시간 측정은 `OSSignposter` 구간으로 한다(errors-logging.md).

## 미결 (Task 7에서 정한다)

- 실시간 프레임을 `CVPixelBuffer`, Metal 텍스처 중 무엇으로 넘길지, 프레임 처리의 주인을
  actor로 둘지 직렬 큐로 둘지. 실기기에서 30fps를 재고 이 절을 결정으로 바꾼다.
