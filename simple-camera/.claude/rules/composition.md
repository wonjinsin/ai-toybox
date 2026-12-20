---
paths:
  - "ios/SimpleCamera/App/**"
  - "ios/project.yml"
---
# Composition: 앱 구성

## 객체 그래프

- 규칙: 오래 사는 객체(파이프라인, provider, corrector, 저장소)는 `App/`에서 한 번 만들고,
  각 주인에게 쓰는 것만 init으로 넘긴다. 화면 모델은 `AppRoot`가 만든다. 다른 화면에서
  열리는 모델(`EditModel`)은 `AppRoot`가 만든 생성 클로저를 여는 쪽 모델에 넘긴다.
- 금지: `static let shared`, 전역 변수, DI 컨테이너, 환경 값에 숨긴 의존성.
  예외는 `Shared/Log.swift`의 `Logger` 상수뿐이다.
- 실패 경로: 모델 파일이 없어도 앱은 켜진다. provider는 처음 쓸 때
  `AppError(.modelMissing)`을 던지고, 화면은 그 오류 문구를 보인다.
- 확인: 앱이 시뮬레이터에서 켜지고, classic 선택이 편집 화면에 반영된다(Task 1~3).

```swift
// App/SimpleCameraApp.swift
@main
struct SimpleCameraApp: App {
  @State private var root = AppRoot()

  var body: some Scene {
    WindowGroup {
      CameraView(model: root.cameraModel)
        .preferredColorScheme(.light)  // Light-only by product decision.
    }
  }
}

// App/AppRoot.swift
/// Builds the object graph once. No singletons; every owner receives what it uses.
final class AppRoot {
  let cameraModel: CameraModel

  init() {
    let methodStore = MethodStore(defaults: .standard)
    let photoSaver = PhotoLibrarySaver()
    let lastSavedPhotoStore = LastSavedPhotoStore(directory: .applicationSupportDirectory)
    let pipeline = CorrectionPipeline(
      skinMaskProvider: MediaPipeSkinMaskProvider(bundle: .main),
      classicCorrector: ClassicCorrector(recipe: .standard))
    cameraModel = CameraModel(
      lastSavedPhotoStore: lastSavedPhotoStore,
      cameraPositionStore: CameraPositionStore(defaults: .standard),
      cameraSession: AVFoundationCameraSession(
        liveCorrector: LiveCorrector(
          skinMaskProvider: MediaPipeLiveSkinMaskProvider(bundle: .main), recipe: .standard)),
      methodStore: methodStore, pipeline: pipeline,
      photoSaver: photoSaver
    ) { photo in
      EditModel(
        photo: photo, pipeline: pipeline, methodStore: methodStore, photoSaver: photoSaver,
        lastSavedPhotoStore: lastSavedPhotoStore)
    }
  }
}
```

`CorrectionPipeline`, `MethodStore`, `PhotoSaver`는 `AppRoot.init`에서 한 번 만들고, 앨범
편집(`EditModel`)과 촬영(`CameraModel`)이 같은 인스턴스를 쓴다. 실시간 미리보기의 `LiveCorrector`와
실시간 provider는 세션만 쓰므로 세션에 넘긴다. 바뀌면 이 예시도 같은 변경에서 고친다.

## 라이트 모드 고정

- 루트 View에 `.preferredColorScheme(.light)`를 건다.
- Info.plist에 `UIUserInterfaceStyle` = `Light`를 둔다. 확인: 시스템을 다크로 바꿔도 라이트.

## Info.plist 권한 문구 (한국어)

- `NSCameraUsageDescription`: 카메라 미리보기와 촬영에 쓴다는 문구.
- `NSPhotoLibraryAddUsageDescription`: 보정한 사진을 저장한다는 문구.
- 사진 보관함 읽기 권한 문구(`NSPhotoLibraryUsageDescription`)는 넣지 않는다.

## project.yml (Task 1)

- 최소 iOS 17, 타깃 `SimpleCamera`와 `SimpleCameraTests`.
- 빌드 설정은 concurrency.md의 두 값을 프로젝트 수준에 둔다.
- MediaPipe는 Swift Package `https://github.com/google-ai-edge/mediapipe`의
  `MediaPipeTasksVision`(1.3.0 이상). 받아지지 않으면 CocoaPods로 바꾸고 이 파일을 고친다.
- MediaPipe 1.3.0 이상은 Swift 6.4로 빌드돼 Xcode 27 이상이 필요하다(26.x는 모듈을 못 읽는다).
  x86_64 시뮬레이터 바이너리가 없어서 시뮬레이터 빌드에서 x86_64를 뺀다(`EXCLUDED_ARCHS`).
- 버전은 `exactVersion`으로 고정한다(검증한 값: 1.4.0). 바이너리가 빌드한 Swift에 묶여 있으니
  MediaPipe는 Xcode를 올릴 때 함께 올리고 테스트한다.
- `Resources/Models/`의 모델 파일을 번들 리소스로 넣는다. 생성된 `.xcodeproj`는 git에 넣지 않는다.
