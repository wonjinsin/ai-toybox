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
  불러 담아 둔다). 예외는 동기 호출로 이어지는 실시간 프레임 경로다(아래 절). extension 안에 선언한 타입도 기본 MainActor이니 `nonisolated`를 붙인다.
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
  모델 파일이 없어도 앱이 열리도록 provider가 처음 쓸 때 한 번 만들어 담아 둔다.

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
- 프레임은 전용 큐에서 받아 처리하고, 처리 중이면 새 프레임은 버린다(지연보다 최신 프레임).
- 미리보기는 프레임마다 그 프레임의 마스크로 보정해 보여 준다(아래 절). 직전 마스크를 새 프레임에 씌우지
  않는다.
- 프레임마다 로그를 쓰지 않는다. 시간 측정은 `OSSignposter` 구간으로 한다(errors-logging.md).

## 실시간 프레임 경로 (프레임과 마스크 짝짓기)

프레임을 자기 마스크가 올 때까지 쥐고 있다가 같이 보여 준다(사용자 결정, 2026-12-17). 전에는 마스크를
100ms마다 묻고 그 사이 프레임에 직전 마스크를 씌웠는데, 움직이는 얼굴에서 보정이 밀려 보였다. 대신 화면이
카메라보다 늦고(앞 프레임을 기다리는 시간 + 마스크 계산 + 그리기), 화면 프레임 수는 마스크 계산 속도를 넘지 못한다.
실기기에서 재니 화면은 초당 28.2프레임이었고(아래 2026-12-20 측정), 사용자가 "일단 이정도면 될듯"이라고
해 이 구조를 그대로 쓴다(2026-12-20, 처음 기준은 30프레임). 다시 볼 조건은 구현 쪽에서 정했다: 눈에 띄게
끊기거나 이보다 느려질 때.

- 비디오 출력은 하나다. `VideoFrameRouter`가 유일한 델리게이트이고, 직렬 프레임 큐에서 프레임마다
  `LiveCorrector.correct`를 부른다.
- 프레임은 BGRA `CVPixelBuffer`로 받는다(`videoSettings`). 크기는 출력 기본값
  (`automaticallyConfiguresOutputBufferDimensions` true)이라 화면 크기 정도로 줄어들 수 있고, 실기기에서
  실제 크기를 확인한다(iPhone 13에서 1170×1560). Metal에는 `CVMetalTextureCache`로 복사 없이 텍스처로 감싸 넘기고, `packFrame`이
  셰이더 버퍼로 한 번 옮긴다. 결과는 풀에서 꺼낸 `CVPixelBuffer`이고 카메라 프레임의 색공간 태그를
  그대로 옮겨 단다(`ClassicFrameRenderer`, 원본과 같은 색으로 그려지게).
- 프레임 처리의 주인은 actor가 아니라 직렬 큐다. 델리게이트 콜백은 동기라서 결과를 await할 수 없다.
  `LiveCorrector`는 방식과 기다리는 프레임을 자기 큐에서만 만지고(`@unchecked Sendable`), `correct`는
  `queue.sync`로 프레임을 받아 두었다가 보일 그림이 생기면 `show`를 부른다. `MediaPipeLiveSkinMaskProvider`도 같은
  이유로 큐에서만 만지는 class다. 마스크는 별도 큐에서 한 번에 하나만 만든다. 프레임을 보내는 쪽은
  그 계산을 기다리지 않고, 만드는 동안 두 답이 다 온 프레임은 답 없이 버린다(밀린 마스크가 쌓이지 않게).
- GPU는 `waitUntilCompleted`로 기다린다. 그동안 들어온 프레임은 `alwaysDiscardsLateVideoFrames`로
  카메라가 버린다(지연보다 최신 프레임).
- 프레임마다 `MediaPipeLiveSkinMaskProvider`(`.liveStream`)에 마스크를 묻고, 답이 오면 `LiveCorrector` 큐에서 그
  프레임을 그 마스크로 그려 보여 준다. 그보다 먼저 물은 프레임은 답을 잃은 것이라 보이지 않고 놓는다.
- 기다리는 프레임은 2개까지다(`maxWaiting`). MediaPipe는 한 프레임을 처리하고 한 프레임만 대기시킨다. 기다리는
  프레임은 카메라의 버퍼라서 더 쥐면 카메라가 버퍼 부족으로 프레임을 버린다. 자리가 없으면 새 프레임을
  건너뛴다.
- 화면은 답이 끊겨도 0.5초(`patience`) 넘게 멈추지 않는다. 첫 답이 오기 전, 보내지 못한 프레임, 마지막으로 답이
  온 프레임보다 0.5초 넘게 앞선 프레임은 마스크 없이 바로 보인다(`classic`은 원본,
  `bright`는 전체 톤만). 시간은 프레임 시각으로 세어 테스트가 기다리지 않는다. 0.5초 넘게 답이 없는
  프레임은 자리를 내놓는다.
- 한 프레임은 한 번만 보이고, 더 새 프레임을 보인 뒤에는 보이지 않는다. 마스크 없이 먼저 보인 프레임도 마스크는
  물어서, 그 답으로 마스크가 오기 시작한 것을 안다. 답은 화면에 쓰지 않는다.
- 카메라 전환·정지(`dropWaitingFrames()`)와 방식 변경 때는 기다리는 프레임을 버리고, 그 답도 버린다. 전환은
  세션 구성을 커밋한 뒤에 버린다. 먼저 버리면 그 사이 예전 카메라 프레임이 들어올 수 있다.
- 화면으로는 `PreviewFrames`가 원본과 보여 줄 그림 한 쌍을 넘긴다. 락 하나(`OSAllocatedUnfairLock`)에
  최신 쌍만 두므로 화면이 느리면 프레임을 건너뛴다. MainActor `PreviewDrawer`(`MTKViewDelegate`)가
  화면 주기마다 최신 쌍을 그리고, 이미 그린 그림은 다시 그리지 않는다.
- 시간은 `Log.signposter`(Points of Interest)로 잰다. 구간은 `live mask`(마스크 요청에서 답까지. 보내기 실패,
  MediaPipe나 provider가 버린 프레임, 마스크 만들기 실패처럼 답이 없는 요청은 끝나지 않아, 시간은 답이 온
  요청만의 값이다), `build live mask`, `render frame`(메시지에 프레임 크기), 이벤트는 `shown frame`(미리보기에
  넘긴 그림), `dropped frame`(카메라가 버린 프레임과 이유). Instruments Time Profiler 템플릿에 Points of
  Interest를 더해 전체 프로세스로 기록한다(앱 하나에 붙이는 방식은 Release 빌드를 찾지 못했다).
- 첫 측정(2026-12-14, 마스크 재사용 구조, iPhone 13, iOS 27.2.1, Release, 전면 카메라, 실내 조명, 썸네일 갱신 중, 32초):
  카메라가 약 45ms 간격(약 22fps)으로 보냈고 버린 프레임은 2개였다(처음에 4개로 적은 것은 내보낸 기록에 같은 행이 두 번 들어 있어서다). `correct frame`(지금은 없는 구간,
  프레임 하나 보정) 중앙값 17ms, 상위 10% 41ms, `render frame` 15ms·37ms, `live mask` 238ms·303ms, `build live mask` 5ms. 마스크가 약 0.24초
  늦게 와서 움직이는 얼굴에서 보정 영역이 밀려 보인다(사용자 확인). 렌더 상위 10%는 30fps 예산 33ms를 넘는다.
- 그래서 실시간 모드의 두 MediaPipe 작업은 GPU delegate로 돈다(`MediaPipeTasks`, 정지 사진은 CPU 그대로).
  같은 날 GPU로 잰 것은 연결이 끊겨 0.6초, 마스크 4개뿐이라 방향만 본 값이다: `live mask` 약 50ms. 두 작업을
  따로 잰 얼굴 약 38ms, 피부 분할 약 45ms는 커밋하지 않은 일회용 구간에서 나왔다. 첫 GPU 준비는 실시간 실제
  모델 테스트(`liveFrameOfAPortraitGetsASkinMask`, 모델 준비 포함) 시간으로 보면 iPhone 13에서 0.5초,
  시뮬레이터에서 14초다(CPU일 때 0.4초 안). 시뮬레이터 테스트가 느리지만 1분 제한 안이다.
- 짝짓기 측정(2026-12-20, iPhone 13, iOS 27.2.1, Release, 15.6초, 앱을 켠 직후부터. 전면·후면과 조명은 적어 두지 않았다):
  `shown frame` 28.2/s(간격 중앙값 34ms, 상위 10% 49ms), `live mask` 40ms·50ms, `render frame` 22ms·27ms,
  `build live mask` 2.5ms·3.8ms, `dropped frame` 0개. 마스크 요청부터 그리기가 끝날 때까지 64ms·76ms, 최대 128ms다.
  카메라가 프레임을 넘겨주기까지와 화면에 나오기까지의 시간은 여기 들어 있지 않다. 이때는 방식
  썸네일을 1초마다 다시 만들고 있었다(코드로 본 것, 구간이 없어 기록에는 없다). 그 갱신은 이 측정 뒤에 없앴고,
  없앤 뒤의 프레임 수와 메모리는 재지 않았다.
- 위 값은 bright를 넣기 전이다(2026-12-21). 그 뒤로 모든 방식이 마스크마다 얼굴·입술·콧대 지도 세 장을 더 만들고, bright는
  프레임마다 텍스처 네 장(그 세 장과 주변 피부 밝기)과 패스 두 개(주변 피부 밝기, 톤)가
  더 있다. 2026-12-23에 얼굴형 패스 하나와 작은 격자 텍스처 한 장이 늘었다(얼굴이 있을 때만).
- bright 측정(2026-12-23, 같은 iPhone 13, Release, USB 연결, 앱을 켜고 5초 뒤부터 약 13초씩. 얼굴이 잡힌 프레임만
  셌고, 이전은 bright를 넣기 전 `a7f76db`다. 시간은 중앙값):

  | 온도 상태 | 버전, 방식 | `shown frame` | `live mask` | `build live mask` | `render frame` |
  |---|---|---|---|---|---|
  | Fair | 이전 classic | 26.7/s | 41ms | 3.0ms | 22ms |
  | Fair에서 시작, 1초 뒤 Serious | 지금 classic | 26.8/s | 43ms | 4.6ms | 24ms |
  | Fair | 지금 bright | 26.3/s | 41ms | 3.4ms | 21ms |
  | Serious | 이전 classic(세 번) | 15.5~21.0/s | 57~71ms | 5.2~6.9ms | 32~42ms |
  | Serious | 지금 classic(세 번) | 15.4~22.5/s | 47~70ms | 5.8~9.2ms | 31~45ms |

  bright 때문에 느려지지는 않는다. 느리게 하는 것은 열이다. 카메라를 1분쯤 쓰면 `Serious`가 되고, 그 뒤로는 어느
  버전이든 초당 15~22장이다. 2026-12-22에 잰 bright 16.6/s, classic 14.6/s도 오래 켠 뒤의 값이다. 2026-12-20의
  28.2/s는 앱을 켠 직후 값이라 오래 쓸 때의 속도가 아니다. 뜨거운 bright는 얼굴이 잡힌 프레임이 적어(41개 이하) 표에
  넣지 않았다. 이때 늘어난 얼굴·입술 지도 두 장은 식었을 때 약 1ms다. 이 표 뒤에 콧대 지도 한 장이 더 늘었고(모든 방식), 얼굴 지도를
  넓게 흐린다. 그 뒤로 다시 재니(2026-12-23 저녁, `42d7d03`, `Fair`까지) bright 28.2/s, classic 27.6·28.1/s이고,
  `build live mask`는 5.7~6.8ms로 약 2ms 늘었다. 설치 직후 첫 기록만 18.9/s였다. 카메라가 프레임을 55ms마다 보냈고
  처리 시간은 짧았다. 이유는 모른다. 설치한 뒤 첫 실행은 버리고 잰다. `27f2252`는 `Nominal`에서 한 번씩 재서
  bright 28.3/s, classic 25.2/s이고 `build live mask`는 6.0ms, 7.5ms다. 속도를 비교할 때는 `Thermal State`를 함께 기록하고, 6분쯤
  식힌 뒤 순서를 바꿔 잰다.
- 얼굴형 패스를 넣은 뒤(2026-12-23, `8c50e70`, `Nominal`): bright의 `render frame`은 24.7ms로 넣기 전(23.7ms)보다 1ms
  길다. 화면 프레임 수는 아직 비교하지 못했다. 얼굴이 잡힌 약 7초 동안 bright 22.0/s였는데 그때 카메라가 45ms마다
  보냈고, 이어서 잰 classic은 26.3/s였다. 순서를 바꾼 두 번째 bright 기록에는 얼굴이 없었다. 폰을 얼굴 앞에 든 채로
  두 방식을 번갈아 다시 잰다.
- 위의 classic 값은 모두 2026-12-25 전의 것이다. 그날 classic에 톤 패스(콧대 하이라이트만)와 얼굴형 패스가 생기고 모든 방식에서 샤픈
  패스가 없어졌다. 주변 피부 밝기 패스는 여전히 bright만 돈다. 바뀐 뒤의 속도는 실기기에서 재지 않았다.
- 기록은 `xctrace record --instrument 'Points of Interest' --instrument 'Thermal State' --attach SimpleCamera`로 한다. 12초 기록이 26초에 끝났다.
  `Time Profiler`를 `--all-processes`로 함께 켜면 6분이 지나도 저장이 끝나지 않았다.
- 모자란 프레임은 카메라가 덜 보낸 것으로 보인다(추정). 마스크를 물은 441프레임이 거의 다 화면에 나왔고, 프레임 도착은
  약 34.7ms 주기(약 28.9fps)에 맞는다. 50ms 넘게 벌어진 19곳 중 두 프레임이 기다리던 때는 3곳이다. `maxWaiting`으로
  건너뛴 프레임은 기록에 남지 않아 직접 센 값은 아니다.
- 내보낸 os-signpost 기록에는 같은 행이 두 번 들어 있을 수 있다. 이벤트를 세기 전에 중복을 뺀다.
- 아직 모르는 것: 카메라가 30fps보다 적게 보내는 이유. 후보는 둘이다. 어두우면 노출 때문에 프레임이 길어지는 것(세션은
  `activeVideoMinFrameDuration`, `activeVideoMaxFrameDuration`을 정하지 않는다), 그리고 사진용 포맷(`.photo`)에서 비디오
  출력의 방향을 돌리는 것(Apple의 `activeFormat` 문서는 이때 목표 프레임 수를 못 맞출 수 있다고 한다). 프레임 길이는
  프리셋을 새로 고르면 기본값으로 돌아간다(같은 문서 묶음).
