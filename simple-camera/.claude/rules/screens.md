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
- 새 선택이 오면 이전 작업을 취소하고, 취소된 결과는 화면에 반영하지 않는다.
- 확인: 모델 테스트로 선택 기억, 결과 반영, 오류 상태를 본다(testing.md).

```swift
// Edit/EditModel.swift
@Observable
final class EditModel {
  private(set) var shownPhoto: CGImage
  private(set) var selectedMethod: CorrectionMethod
  private(set) var failure: AppError?

  private let original: CGImage
  private let pipeline: CorrectionPipeline
  private let methodStore: MethodStore
  private var renderTask: Task<Void, Never>?

  init(original: CGImage, pipeline: CorrectionPipeline, methodStore: MethodStore) {
    self.original = original
    self.shownPhoto = original
    self.selectedMethod = methodStore.load()
    self.pipeline = pipeline
    self.methodStore = methodStore
  }

  func select(_ method: CorrectionMethod) {
    selectedMethod = method
    methodStore.save(method)
    renderTask?.cancel()  // A newer choice wins; the stale render must not land.
    renderTask = Task { [original, pipeline] in
      do {
        let corrected = try await pipeline.apply(method, to: original)
        try Task.checkCancellation()
        shownPhoto = corrected
        failure = nil
      } catch is CancellationError {
        return
      } catch let error as AppError {
        failure = error
      } catch {
        failure = AppError(.renderFailed, causedBy: error)
      }
    }
  }

  /// Lets tests await the latest render without sleeping.
  func waitForRender() async {
    await renderTask?.value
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
- 원본 비교는 버튼을 누르고 있는 동안만 원본을 보이고, 손을 떼면 돌아온다.

## 사진

- 고르기는 SwiftUI `PhotosPicker`로 해서 사진 보관함 권한을 요청하지 않는다.
- 저장은 추가 전용 권한만 요청한다. 읽기 권한은 요청하지 않는다.
- 앨범 버튼은 이 앱이 마지막으로 저장한 사진의 작은 사본을 보여주고, 없으면 사진 아이콘이다.
- 저장 후 같은 상태면 저장 버튼은 "저장됨"으로 비활성, 방식을 바꾸면 다시 활성이다.

## 카메라

- 미리보기는 3:4이고 보이는 범위가 저장 범위다. 흰 시트는 사진을 가리지 않는다.
- 세션 구성·시작·정지는 메인 스레드 밖에서 한다(concurrency.md).
- 권한 거부는 오류 알림이 아니라 권한 없음 화면 상태다. "앨범 사진 보정하기"는 편집 경로로 간다.
- 마지막에 쓴 카메라(전면·후면)는 `Camera/`의 저장소가 기억한다.
