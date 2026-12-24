---
paths:
  - "ios/SimpleCameraTests/**"
  - "ios/project.yml"
---
# Testing

## 어디서 무엇을 확인하나

| 대상 | 방법 | 어디서 |
|---|---|---|
| `CorrectionMethod`, `ClassicRecipe` 같은 값 | 순수 테스트 | 시뮬레이터 |
| `CorrectionPipeline` 분기 | `SkinMaskProvider` 대역 | 시뮬레이터 |
| Metal 단계(마스크 밖 불변) | 고정 사진 + 미리 만든 마스크 | 시뮬레이터 |
| `bright`의 톤 단계(전체, 얼굴, 입술, 콧대 하이라이트) | 단색 사진 + 미리 만든 지도, `BrightToneTests` | 시뮬레이터 |
| 얼굴 윤곽(콧대 음영, 콧방울 경계, 색 얼룩, 아주 밝은 피부의 자국, 머리카락 옆, 콧구멍, 하이라이트) | 부드러운 줄무늬나 점을 그린 피부색 사진, `ShadingTests` | 시뮬레이터 |
| 얼굴형(턱선과 눈이 움직이는 방향과 양, 접힘, 사진 밖 픽셀, 먼 픽셀 불변, 선명함) | 그린 얼굴 윤곽(`drawnFace`)과 자리를 색으로 적은 그림, `FaceWarpTests` | 시뮬레이터 |
| MediaPipe 마스크(얼굴 없음 → nil, 피부·눈·입술·배경 값, 얼굴 빛이 옅어지는 모양, 콧대 하이라이트 자리, 얼굴 윤곽과 눈 좌표) | 실제 모델 통합 테스트, `MediaPipeSkinMaskProviderTests`(마스크)와 `MediaPipeTasksTests`(모델 로드·카테고리 번호·입술과 얼굴 윤곽 랜드마크 번호)에만 | 시뮬레이터, 안 되면 실기기 |
| 화면 모델(선택 기억, 결과 반영, 오류 상태) | 실제 파이프라인 + provider 대역 | 시뮬레이터 |
| 실시간 보정(프레임과 마스크 짝, 답이 없을 때 마스크 없는 프레임, 기다리는 프레임 수, 방식 변경·정지 때 버림) | `LiveCorrector` + `RecordingLiveSkinMaskProvider`, 세션 정지와 촬영 설정은 `AVFoundationCameraSessionTests`(카메라 없이 되는 것만) | 시뮬레이터 |
| 미리보기 그리기(덮어 채우기, 방향) | `PreviewDrawerTests`, 작은 프레임에 표시 점, 그리는 곳은 `MTKView`와 같은 `CAMetalLayer` drawable(픽셀 버퍼 텍스처는 위아래가 반대로 나온다) | 시뮬레이터 |
| 카메라 미리보기·촬영, 프레임 수 | 직접 조작, Instruments | 실기기만 |

- 실기기 확인은 plan의 해당 체크 항목에 날짜와 기기 이름을 적는다.
- 증거는 주장과 맞춘다. 시뮬레이터 통과는 카메라, 미리보기 프레임 수, 실제 사진 보관함 저장을 증명하지 않는다.

## 규칙

- Swift Testing을 쓴다(`import Testing`, `@Test`, `#expect`, `#require`). 경우가 여럿이면
  `@Test(arguments:)`로 나눈다.
- 테스트 폴더는 앱 폴더 구조를 그대로 따른다. 고정 입력은 `SimpleCameraTests/Fixtures/`에 두고
  사진 출처는 `Fixtures/CREDITS.md`에 적는다. 실제 지인 얼굴 사진은 넣지 않는다.
- 대역은 프로토콜마다 작은 actor 하나로 만든다. 결과와 저장 상태를 보고, 호출 횟수는
  동작을 지킬 때만 본다(예: off면 얼굴 인식을 돌리지 않는다). 카메라는 `RecordingCameraSession`
  이다. 권한 거부, 카메라 없음, 찍힌 사진 데이터, 촬영 실패를 init 인자로 고르고,
  세션이 받은 호출 순서를 `calls`로 본다. 미리보기에 알린 방식은 `previewMethods`로 본다.
- 실시간 보정이 보여 준 그림은 `ShownPictures`로 받는다. 보정한 프레임은 나중에 다른 큐에서 나오므로
  `next()`로 기다린다. `RecordingLiveSkinMaskProvider`는 `answer(_:with:)`를 부를 때까지 답을 쥐고 있어,
  답이 늦거나 없는 경우를 만든다. 받지 않는 경우는 `refuseFrames(with:)`다.
- 예외: `RecordingLiveSkinMaskProvider`는 actor가 아니라 락(`OSAllocatedUnfairLock`)을 쓴 class다.
  `send`가 `LiveCorrector`의 `queue.sync` 안에서 동기로 불려서다. 같은 이유로
  `RecordingCameraSession`도 동기 `correctPreview(with:)`를 받는 `previewMethods`만 락에 둔다.
- 픽셀 비교 허용 오차는 테스트 안에 이름 있는 상수로 적는다. 8비트 채널 차이 1 이하에서 시작한다.
- `sleep`으로 기다리지 않는다. 작업 핸들을 await한다(`EditModel.waitForRender`,
  `CameraModel.waitForSession`).
- 작업 도중에 끼어드는 동작은 대역의 훅으로 재현한다(`RecordingPhotoSaver.onNextSave`:
  저장 중에 방식을 고르는 경우, `RecordingCameraSession.onNextCapture`: 촬영 중에 전환을 누르는 경우).
- 화면 크기 사본과 원본 크기를 구분하는 테스트는 2048보다 큰 사진을 쓰고, provider가 받은
  크기(`requestedSizes`)를 본다.
- 테스트만을 위해 앱 코드를 public으로 바꾸지 않는다. `@testable import SimpleCamera`를 쓴다.
- `CompareSetExport`는 확인이 아니라 비교 세트와 카메라 방식 예시 그림을 만드는 도구다. `COMPARE_SET_DIR`가
  있을 때만 돈다(`scripts/export-compare-set.sh`, `scripts/make-method-samples.sh`). 실제 모델을 쓰지만 위 표의 통합 테스트로 세지 않는다.
- Metal 단계 테스트는 레시피의 다른 단계를 0으로 두고 한 단계씩 본다.
  값까지 포함한 결과가 기준인 테스트(`BrightToneTests`, `ShadingTests`의 방식별 테스트, 실제 피부색 테스트, classic이 마스크
  밖을 건드리지 않는다는 테스트)는 앱의 레시피를 그대로 돌린다. 마스크 밖을 볼 때는 콧대 지도와 얼굴 윤곽을 주지 않는다.
  하이라이트와 얼굴형은 스무딩 마스크를 따르지 않기 때문이다.

```swift
actor RecordingSkinMaskProvider: SkinMaskProvider {
  private let mask: SkinMask?
  private let error: (any Error)?
  private(set) var requestedSizes: [CGSize] = []
  var requests: Int { requestedSizes.count }

  init(mask: SkinMask?, failingWith error: (any Error)? = nil) {
    self.mask = mask
    self.error = error
  }

  func skinMask(for photo: CGImage) async throws -> SkinMask? {
    requestedSizes.append(CGSize(width: photo.width, height: photo.height))
    if let error { throw error }
    return mask
  }
}

struct CorrectionPipelineTests {
  @Test func photoWithoutFaceComesBackUnchanged() async throws {
    let photo = try solidImage(width: 4, height: 4)  // Fixtures/TestImages.swift, gray 0.5.
    let provider = RecordingSkinMaskProvider(mask: nil)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: provider, classicCorrector: ClassicCorrector())

    let result = try await pipeline.apply(.classic, to: photo)

    #expect(result === photo)
    #expect(await provider.requests == 1)
  }
}
```

## 명령 (`simple-camera/ios/`에서, Task 1이 돌게 만든다)

```sh
./scripts/fetch-models.sh
xcodegen generate
xcodebuild test -scheme SimpleCamera \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
xcrun swift-format lint --strict --recursive SimpleCamera SimpleCameraTests
```

- 테스트 결과는 실제로 돌린 명령의 출력으로만 보고한다. 빌드 성공은 테스트 통과가 아니다.
