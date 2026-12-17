---
paths:
  - "ios/SimpleCamera/**/*.swift"
---
# Errors and logging

## AppError 하나

- 규칙: 영역을 넘는 오류는 `Shared/AppError.swift`의 `AppError`다. 두 번째 오류 체계를 만들지
  않는다. `code`는 테스트와 로그용이고 화면에 보이지 않는다.
- 원인은 오류 타입 이름만 남긴다. 사진 경로, 이미지 내용, 랜드마크 값은 담지 않는다.

```swift
// Shared/AppError.swift
nonisolated struct AppError: Error, Sendable, Equatable {
  enum Code: String, CaseIterable, Sendable {
    case captureFailed, modelMissing, photoUnreadable, renderFailed, saveDenied, saveFailed
  }

  let code: Code
  /// Type name of the underlying error only, so no user data reaches logs.
  let causeType: String?

  init(_ code: Code, causedBy cause: (any Error)? = nil) {
    self.code = code
    self.causeType = cause.map { String(describing: type(of: $0)) }
  }
}
```

## 누가 만드나

| 위치 | 하는 일 |
|---|---|
| MediaPipe, Metal, PhotoKit, AVFoundation 구현 | 알아본 실패를 타입·상태로 분류해 `AppError`로 |
| `CorrectionPipeline` | 받은 오류를 그대로 올린다. 새로 감싸지 않는다 |
| 화면 모델 | `CancellationError`는 무시, `AppError`는 상태로, 나머지는 단계 코드로 감싼다 |
| `Design/ErrorText.swift` | `AppError.Code` → 한국어 문장. 화면 문구의 유일한 주인 |

- 분류는 오류 메시지 문자열을 비교하지 않는다. 모르는 실패는 그 단계의 코드
  (`renderFailed`, `saveFailed`)로 감싼다.
- 코드를 추가하면 `ErrorText`의 switch와 테스트를 같은 변경에서 고친다.
- 확인: 실패 테스트는 `code`를 비교한다. `error != nil`만 보는 테스트는 증명이 아니다.

## 오류가 아닌 것

- 얼굴 없음: 원본을 그대로 돌려준다(correction.md).
- 카메라 권한 거부: 권한 없음 화면 상태다. 알림을 띄우지 않는다.
- 사용자가 고른 방식의 취소: 조용히 끝난다.

## 로그

- `os.Logger`만 쓴다. `Shared/Log.swift`에 subsystem(번들 ID)과 영역별 category
  (`correction`, `camera`, `photos`, `ui`)를 둔다. `print`는 커밋하지 않는다.
- 실패는 처리하는 곳(화면 모델)에서 한 번만 `error` 수준으로 남긴다. Correction, Photos,
  Camera 구현은 오류를 던질 뿐 로그를 쓰지 않는다.
- 예외: 카메라 방식 썸네일은 1초마다 다시 렌더하므로 그 실패는 남기지 않는다(concurrency.md
  "프레임마다 로그를 쓰지 않는다"). 같은 원인은 그 방식으로 촬영하면 오류 알림과 로그로 나온다.
- 예외: 실시간 미리보기(`LiveCorrector`)는 마스크 요청이 실패한 프레임과, 답이 0.5초 넘게 끊긴 뒤의 프레임을
  원본으로 보이고, 렌더가 실패하면 그 프레임을 원본으로 보인다. 둘 다 로그를 남기지 않는다. 이유와 다시 나오는
  곳은 썸네일과 같다.
- 남기는 값: `code.rawValue`, `causeType`. 사용자 사진에서 나온 값과 경로는 남기지 않는다.
  보간 값이 사용자 정보일 수 있으면 `privacy: .private`를 붙인다.
- 성능 측정은 로그가 아니라 `OSSignposter` 구간으로 한다(프레임 처리, 촬영 보정, 저장). 구간은
  `Log.signposter`(Points of Interest)에 남긴다. 지금은 실시간 프레임 경로에만 있고(concurrency.md),
  촬영 보정과 저장 구간은 아직 없다.
