---
paths:
  - "ios/SimpleCamera/Edit/**"
  - "ios/SimpleCamera/Camera/**"
  - "ios/SimpleCamera/Permission/**"
  - "ios/SimpleCamera/Photos/**"
  - "ios/SimpleCamera/Design/**"
  - "ios/SimpleCameraTests/Edit/**"
  - "ios/SimpleCameraTests/Camera/**"
  - "ios/SimpleCameraTests/Photos/**"
---
# Screens: 편집, 카메라, 권한, 사진

## 화면과 모델

- 규칙: 화면마다 `@Observable final class XxxModel` 하나가 상태와 동작을 갖고, View는
  모델 상태를 그리고 모델 메서드만 부른다. 모델은 기본 격리(MainActor)로 둔다.
- View에서 `CorrectionPipeline`, MediaPipe, Metal, PhotoKit을 직접 부르지 않는다.
- 편집 화면은 `PickedPhoto.screenCopy`(긴 변 2048)에 모든 방식을 미리 한 번씩 돌려 두고, 방식을 고르면
  저장해 둔 결과로 바로 바꾼다. 아직 없거나 실패한 방식만 앞 작업이 끝난 뒤 다시 돌린다.
- 저장은 화면 사본이 아니라 원본 크기 사진을 다시 보정한다.
- 고르지 않은 방식의 실패는 조용히 평범한 썸네일로 남고, 고른 방식의 실패만 오류로 보인다.
- 확인: 모델 테스트로 선택 기억, 결과 반영, 오류 상태를 본다(testing.md).

```swift
// Edit/EditModel.swift (save(), stopSaving, dismissFailure 생략)
/// State of the edit screen for one photo picked from the library.
@Observable
final class EditModel {
  enum SaveState: Equatable { case ready, saving, saved }

  private(set) var shownPhoto: CGImage
  private(set) var selectedMethod: CorrectionMethod
  private(set) var saveState: SaveState = .ready
  private(set) var failure: AppError?
  private(set) var isComparing = false

  /// What the photo area draws: the uncorrected copy while the user holds compare.
  var displayedPhoto: CGImage { isComparing ? preview : shownPhoto }

  private let original: CGImage
  private let preview: CGImage
  private let pipeline: CorrectionPipeline
  private let methodStore: MethodStore
  private let photoSaver: any PhotoSaver
  private let lastSavedPhotoStore: LastSavedPhotoStore
  /// Stands in for a method whose result is not ready, or failed.
  private let plainThumbnail: CGImage
  /// Each method's result on `preview`, kept so switching back is instant.
  private var previews: [CorrectionMethod: CGImage] = [:]
  private var thumbnails: [CorrectionMethod: CGImage] = [:]
  /// The latest preview pass; `nil` only before the first one starts.
  private var renderTask: Task<Void, Never>?

  init(
    photo: PickedPhoto, pipeline: CorrectionPipeline, methodStore: MethodStore,
    photoSaver: any PhotoSaver, lastSavedPhotoStore: LastSavedPhotoStore
  ) {
    original = photo.image
    preview = photo.screenCopy
    shownPhoto = preview
    plainThumbnail = photo.thumbnail
    selectedMethod = methodStore.load()
    self.pipeline = pipeline
    self.methodStore = methodStore
    self.photoSaver = photoSaver
    self.lastSavedPhotoStore = lastSavedPhotoStore
    renderTask = Task { await renderPreviews() }
  }

  func select(_ method: CorrectionMethod) {
    guard method != selectedMethod else { return }
    selectedMethod = method
    methodStore.save(method)
    if saveState == .saved { saveState = .ready }
    if let rendered = previews[method] {
      shownPhoto = rendered
    } else {
      // Not rendered yet, or it failed: queue a pass after the current one.
      renderTask = Task { [previous = renderTask] in
        await previous?.value
        await renderPreviews()
      }
    }
  }

  func thumbnail(for method: CorrectionMethod) -> CGImage {
    thumbnails[method] ?? plainThumbnail
  }

  func beginComparing() {
    isComparing = true
  }

  func endComparing() {
    isComparing = false
  }

  /// Lets tests await the latest render without sleeping.
  func waitForRender() async {
    await renderTask?.value
  }

  /// Renders every method on the screen copy, so thumbnails show real results.
  private func renderPreviews() async {
    for method in CorrectionMethod.allCases where previews[method] == nil {
      do {
        let corrected = try await pipeline.apply(method, to: preview)
        previews[method] = corrected
        thumbnails[method] = Thumbnail.make(
          from: corrected, maxPixelSize: PickedPhoto.thumbnailPixelSize)
        if method == selectedMethod { shownPhoto = corrected }
      } catch is CancellationError {
        return
      } catch {
        let failure = error as? AppError ?? AppError(.renderFailed, causedBy: error)
        Log.correction.error("render failed: \(failure.code.rawValue, privacy: .public)")
        // Only the chosen method speaks up; others keep the plain thumbnail until chosen.
        if method == selectedMethod { self.failure = failure }
      }
    }
  }
}
```

`MethodStore`는 `Correction/MethodStore.swift`의 UserDefaults 저장소이고(키
`correction.method`), `load()`가 `CorrectionMethod(storedID:)`로 복원한다.

## 화면 규칙 (DESIGN.md가 원본)

- 색·글자·간격은 `Design/`의 토큰으로만 쓴다. View에 hex 값이나 고정 pt 글자 크기를 쓰지 않는다.
- 글자는 iOS 글자 스타일(Dynamic Type)에 대응시킨다. 터치 영역은 44pt 이상이다.
- 보정 방식 줄은 `CorrectionMethod.allCases`를 그대로 그린다. 방식 이름을 화면에 적어 넣지 않는다.
- 얼굴 인식 표시, 색감 필터 줄, 강도 슬라이더는 만들지 않는다.
- 원본 비교는 버튼을 누르고 있는 동안만 원본을 보이고, 손을 떼면 돌아온다. 버튼과 '원본' 배지는
  `Design/CompareButton`, `Design/OriginalBadge`이고 카메라 화면도 같은 것을 쓴다.

## 사진

- 고르기는 SwiftUI `PhotosPicker`로 해서 사진 보관함 권한을 요청하지 않는다.
- 저장은 추가 전용 권한만 요청한다. 읽기 권한은 요청하지 않는다.
- 앨범 버튼은 이 앱이 마지막으로 저장한 사진의 작은 사본을 보여주고, 없으면 사진 아이콘이다.
- 저장 후 같은 상태면 저장 버튼은 "저장됨"으로 비활성, 방식을 바꾸면 다시 활성이다.

## 카메라

- 미리보기는 3:4이고 보이는 범위가 저장 범위다. 흰 시트는 사진을 가리지 않는다.
  미리보기는 `LivePreview`(MTKView)이고, `PreviewDrawer`가 프레임을 저장 사진처럼 덮어 채우고
  가운데를 남긴다(세션 preset `.photo`). 따로 뒤집지 않는다. Core Image는 레이어 drawable에는
  위에서부터 쓰지만 픽셀 버퍼 텍스처에는 위아래를 반대로 쓰므로, `PreviewDrawerTests`는 실제와 같은
  `CAMetalLayer` drawable에 그려서 본다(2026-12-14 실기기에서 미리보기가 뒤집혀 나와 찾았다).
- 미리보기는 고른 방식으로 보정한다(concurrency.md 실시간 프레임 경로). `CameraModel`이 시작할 때,
  방식을 고를 때, 편집 화면을 닫을 때 `correctPreview(with:)`로 세션에 알린다. 얼굴이 없거나
  마스크가 오고 있지 않으면(첫 답 전, 답이 0.5초 넘게 끊긴 뒤) 피부 보정이 없는 프레임이 보인다
  (`bright`는 전체 톤만 들어간다). 촬영은 이 미리보기와 상관없이 원본 크기로 다시 보정한다.
- 원본 비교 버튼은 `running`일 때만 미리보기 오른쪽 아래에 있다. 누르는 동안 `isComparing`이라
  보정 전 프레임과 '원본' 배지(상태 막대 바로 아래, 안전 영역 위 + `Spacing.sm`)가 보이고, 손을 떼면
  돌아온다. 카메라를 멈추면 버튼이 사라져 손을 뗀 신호가 오지 않으므로 `stopCamera()`가 비교를 끝낸다.
- 세션 구성·시작·정지는 메인 스레드 밖에서 한다(concurrency.md). `CameraModel`은 `CameraSession`
  프로토콜만 알고, 실제 구현은 `AVFoundationCameraSession`, 테스트 대역은 `RecordingCameraSession`이다.
- `CameraModel.cameraStatus`가 화면을 정한다: `denied`면 권한 없음 화면, `running`이면 미리보기,
  `unavailable`(카메라 없음, 시뮬레이터)이면 빈 틀을 알림 없이 둔다. 전환은 `running`일 때만 되고,
  전환에 실패하면 지금 카메라를 그대로 기억한다.
- 권한 거부는 오류 알림이 아니라 권한 없음 화면 상태다. "앨범 사진 보정하기"는 카메라 화면 앨범
  버튼과 같은 `PhotosPicker` 선택값을 써서 같은 편집 경로로 간다.
- 편집 화면이 열리면 카메라를 멈추고, 닫히면 권한을 다시 확인한 뒤 켠다. 권한 없음 화면에서 앱이
  다시 앞으로 오면(`scenePhase` `.active`) 권한을 다시 확인한다. 설정에서 허용하고 돌아온 경우다.
- 마지막에 쓴 카메라(전면·후면)는 `Camera/CameraPositionStore`가 기억한다(키 `camera.position`,
  모르는 값은 후면).

### 촬영과 방식 줄

- 촬영은 `CameraModel.capture()` 하나다: 세션 큐에서 `capturePhoto()`로 데이터를 받고, 큐 밖에서
  `CapturedPhoto.uprightThreeByFour`(방향 바로 세우기 + 가운데 3:4 자르기), 앨범 편집과 같은
  `pipeline.apply`, `photoSaver.save`, `lastSavedPhotoStore.save` 순서로 간다. 원본 크기 3:4
  사진에 바로 보정하고, 화면 사본을 거치지 않는다.
- 촬영 중에는 셔터를 다시 눌러도 무시한다(`isCapturing`). 실패는 단계 코드(`captureFailed`,
  `renderFailed`, `saveFailed`)로 오류 알림에 보인다. 마지막 저장 사본만 실패하면 로그만 남긴다.
- 사진 출력과 비디오 출력 연결은 `videoRotationAngle` 90(세로 고정)이고, 전면은 미러링한다.
  저장 사진이 미리보기와 같은 방향·좌우가 되게 하려는 설정이고, 실기기에서는 아직 확인하지
  않았다(spec은 전면 반전 여부를 정하지 않아 미리보기에 맞췄다).
- 촬영 설정은 `AVFoundationCameraSession.photoSettings()` 하나이고 `photoQualityPrioritization`은 `.speed`다
  (2026-12-23). 기본값 `.balanced`에서는 저장본의 얼굴이 미리보기보다 밝았다. 그 위에 `bright`가 얼굴을 또 밝혀 역광
  얼굴이 뿌옇게 나온 것으로 본다. 어느 방식이든 저장본이 미리보기와 같아야 하므로 방식에 따라 나누지 않았고, `없음`과
  `classic`의 저장본도 같이 바뀐다.
  - iPhone 13 전면 카메라로 같은 장면을 `.balanced`, `.speed` 번갈아 찍어 쟀다(보정 전, 0~255). 작게 잡힌
    얼굴에서 `.speed`는 비디오 프레임과 같고(12×16칸 평균 차이 0.4~0.7), `.balanced`는 얼굴을 19 밝히면서 가장 어두운
    곳과 가장 밝은 곳은 그대로 뒀다. 가까운 얼굴은 약 29 밝았는데, 손에 든 폰으로 찍은 `.speed` 한 장과 견준 값이다.
    후면 카메라는 재지 않았다. 걸리는 시간은 `.balanced` 0.4~0.7초, `.speed` 0.1~0.2초다.
  - 노이즈는 ISO 124에서 `.speed`가 더 적었다(중간 밝기의 평평한 곳 편차 2.4 대 3.0~3.3). 더 어두운 곳은 재지 않았다.
    어두운 곳의 저장본이 거칠다는 말이 나오면 여기부터 본다.
  - `isGlobalToneMappingEnabled`는 쓰지 않는다. 얼굴은 `.speed`와 비슷한데 어두운 곳이 더 눌리고(하위 5%가 38에서 15로)
    미리보기까지 바뀐다.
- `maxPhotoDimensions`는 기본값 그대로다. 보정이 픽셀당 약 25바이트를 쓰므로 48MP는 타일 처리
  전까지 쓰지 않는다.
- 방식 줄은 `Design/MethodPicker`로 그리고, 썸네일이 시트 위에서 56pt에 오도록 두 화면 모두
  `MethodPicker.sheetTopPadding`을 쓴다(DESIGN.md "같은 줄이 같은 자리"). 편집 화면과 같은
  `MethodStore`를 쓴다. 편집 화면을 닫으면 그 화면에서 고른 방식을 다시 읽는다.
- 카메라의 방식 썸네일은 앱에 넣어 둔 고정 그림이다(`MethodSample`, `Resources/MethodSamples/`. 사용자 결정,
  2026-12-20). 전에는 1초마다 실시간 화면을 찍어 다시 보정했다. `scripts/make-method-samples.sh`가
  예시 사진(`design/assets/method-sample.jpg`)의 원본과 방식별 실제 결과에서 자른다. 레시피를 바꾸면
  다시 만든다(ios/README.md. 지금 `bright` 그림은 얼굴형 보정을 넣기 전 결과다). 편집 화면의 썸네일은
  그대로 고른 사진의 결과다.
