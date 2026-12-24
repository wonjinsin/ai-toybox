---
paths:
  - "ios/SimpleCamera/Correction/**"
  - "ios/SimpleCameraTests/Correction/**"
---
# Correction: 보정 방식, 마스크, 레시피

## 보정 방식 목록
- 규칙: 방식은 `CorrectionMethod` 하나에 둔다. 선언 순서가 화면 순서, 기본값은 classic,
  화면 이름(`title`)과 레시피(`recipe`, `nil` = 보정 없음)도 여기다. 새 방식은 case 하나와 컴파일러가 요구하는 switch를 고치고,
  카메라 방식 줄의 고정 그림을 하나 더한다(`Resources/MethodSamples/`, ios/README.md. 없으면
  `MethodSampleTests`가 실패한다).
- 기억: 모르는 저장값(지운 방식, 빈 값)은 기본값으로 돌아간다. 저장 형식은 rawValue.
  끄기는 `off`다. `none`은 Optional의 `.none`과 헷갈린다.
- 확인: 모르는 ID 테스트, 목록 순서 테스트.

```swift
// Correction/CorrectionMethod.swift
nonisolated enum CorrectionMethod: String, CaseIterable, Sendable {
  case off
  case classic
  case bright

  static let defaultMethod: CorrectionMethod = .classic

  /// Restores a remembered ID. An ID this build does not know falls back to the default.
  init(storedID: String?) {
    self = storedID.flatMap(CorrectionMethod.init(rawValue:)) ?? .defaultMethod
  }

  var title: String {
    switch self {
    case .off: "없음"
    case .classic: "classic"
    case .bright: "bright"
    }
  }

  /// How this method corrects. `nil` leaves the picture as shot.
  var recipe: ClassicRecipe? {
    switch self {
    case .off: nil
    case .classic: .standard
    case .bright: .bright
    }
  }
}
```

## 파이프라인 (앨범 편집과 촬영이 같이 쓴다)

- 규칙: `apply(_:to:)`가 순서를 정한다. 레시피가 없는 방식(off)이면 그대로, 있으면 마스크를 구한다. 얼굴이
  있으면 그 레시피로 보정하고, 없으면 사진 전체 톤(`tone`)이 있는 레시피만 톤을 입히고 나머지는 그대로다. 단계 사이에서 취소를 확인한다.
- 실패 경로: 얼굴 없음은 오류가 아니다. 모델 파일이 없으면
  provider가 `AppError(.modelMissing)`을 던진다.
- 확인: `photoWithoutFaceComesBackUnchanged`, `brightTonesAPhotoWithoutAFace`, `offNeverRunsFaceDetection`(testing.md).

```swift
// Correction/SkinMask/SkinMask.swift
/// Per-pixel skin weight (0 = untouched, 1 = full correction) covering the whole photo.
/// It may be smaller than the photo; the corrector stretches it to the photo's size.
nonisolated struct SkinMask: Sendable {
  let image: CGImage
  /// Weight of the extra light on faces and skin, lips included. It fades slowly toward eyes and
  /// brows, so they keep their depth without dark rings, and ends where skin ends. `nil` means no
  /// extra light.
  var face: CGImage?
  /// Weight of the lips, without the opening between them. `nil` means no lip colour.
  var lips: CGImage?
  /// Weight of the highlight along the bridge of the nose and on its tip. `nil` means none.
  var nose: CGImage?
  /// Outline and eyes of each face, for a recipe that changes their shape.
  var faceShapes: [FaceShape] = []
}

// Correction/SkinMask/SkinMaskProvider.swift
/// Finds skin in one still photo. Returns nil when the photo has no face.
nonisolated protocol SkinMaskProvider: Sendable {
  func skinMask(for photo: CGImage) async throws -> SkinMask?
}

// Correction/CorrectionPipeline.swift
nonisolated final class CorrectionPipeline: Sendable {
  private let skinMaskProvider: any SkinMaskProvider
  private let classicCorrector: ClassicCorrector

  init(skinMaskProvider: any SkinMaskProvider, classicCorrector: ClassicCorrector) {
    self.skinMaskProvider = skinMaskProvider
    self.classicCorrector = classicCorrector
  }

  @concurrent
  func apply(_ method: CorrectionMethod, to photo: CGImage) async throws -> CGImage {
    guard let recipe = method.recipe else { return photo }
    let mask = try await skinMaskProvider.skinMask(for: photo)
    // Without a face there is no skin to correct, only a whole-picture tone if the method has one.
    guard mask != nil || recipe.tone != nil else { return photo }
    try Task.checkCancellation()
    return try await classicCorrector.render(photo, mask: mask, recipe: recipe)
  }
}
```

## 누가 무엇을 정하나
| 판단 | 주인 |
|---|---|
| 피부로 볼 분할 카테고리, 뺄 랜드마크(눈, 눈썹, 입술), 입술과 입 안 윤곽, 콧대와 코끝 | `SkinMask/SkinRegion.swift` 상수 |
| MediaPipe 결과 → `SkinMask` 변환, 가장자리 부드럽게, 얼굴 빛이 옅어지는 넓이, 콧대 하이라이트의 폭 | `SkinMask/SkinMaskBuilder.swift` |
| 얼굴 윤곽과 눈의 좌표(`FaceShape`, 사진 폭과 높이의 비율) | `SkinMask/SkinRegion.swift`의 번호, `SkinMaskBuilder`가 채움 |
| 얼굴형을 바꿀 때 픽셀이 어디서 오나 | `Classic/FaceWarp.swift`(순수 계산), 옮기는 것은 셰이더 `movePixels` |
| 분석 크기(정지 사진 긴 변 1024, 실시간 640) | 각 provider(`MediaPipeSkinMaskProvider`, `MediaPipeLiveSkinMaskProvider`) |
| 마스크를 기다리는 프레임 수(2), 답이 끊겼다고 보는 시간(0.5초) | `LiveCorrector`의 `maxWaiting`, `patience` |
| classic 값(스무딩·디테일 반경, 질감 비율, 음영 되돌리기, 미백, 혈색, 콧대 하이라이트, 얼굴형 두 값) | `Classic/ClassicRecipe.swift`의 `standard` |
| bright 값(미백·혈색 대신 톤 여섯 값, 나머지는 `standard`의 값을 그대로 쓴다) | `Classic/ClassicRecipe.swift`의 `bright` |
| 스무딩·음영·질감·미백·혈색은 마스크 안, 톤은 사진 전체(얼굴 빛은 `face`, 입술은 `lips`, 윤곽은 마스크 안), 콧대 하이라이트는 `nose`, 얼굴형은 얼굴과 그 둘레 | `Classic/`의 Metal 셰이더 |
| 방식과 얼굴 유무에 따른 분기 | `CorrectionPipeline`(정지 사진), `LiveCorrector`(실시간 미리보기) |

- 카테고리·랜드마크 번호는 모델 카드에서 확인해 상수 한 곳에 둔다. 카테고리 번호는
  `MediaPipeTasksTests`가 모델의 label 이름과 맞는지 확인한다.
- 마스크는 분석 크기로 만들고 사진 크기로 늘리는 일은 corrector가 한다. 사진마다 큰 마스크를
  만들지 않기 위해서다.
- classic 값은 Task 4 비교 세트로 정한다. 상용 앱 설정값을 쓰지 않는다. 지금 값은 임시다(2026-12-17, 인물
  사진 한 장과 그것을 어둡게, 밝게 바꾼 사진으로 정함).
- 미백은 세 채널에 같은 비율을 곱한다. 채널마다 따로 올리면 피부색이 빠져 허여멀겋게 보인다(2026-12-17 사용자
  피드백, `classicKeepsTheColorOfRealSkin`, `classicNeverPalesOrDarkensASkinTone`). 비율은 밝은 쪽이 더 커서
  음영(대비)도 커지고(`classicDeepensTheShadingOfSkin`), 흰색에 가까워지면 0으로 줄어 하이라이트가 뭉치지
  않는다(`highlightsOnBrightSkinStayApart`). 대신 가장 밝은 채널이 약 0.84를 넘는 피부는 음영이 준다(0.90에서
  약 10%, 0.96에서 약 25%).
- 중간 회색을 기준으로 벌리는 대비 곡선은 밝은 피부의 음영을 줄이고 어두운 피부를 더 어둡게 해서 쓰지 않는다.
- 혈색을 세게 주면 보정하지 않는 눈가와 색이 갈라지므로, 값을 올릴 때는 눈가를 같이 본다.

## classic과 bright는 색만 다르다 (2026-12-25)

- 사용자 결정이다. classic의 색은 "그대로 하는데 나머지 보정 기능은 다 브라이트랑 똑같이" 해 달라고 했고, 그대로 둘 것이
  무엇인지 묻자 "색깔(톤) 그대로"를 골랐다. 그래서 음영 되돌리기, 콧대 하이라이트, 얼굴형은 `standard`에 한 번만 적는다. `bright`는
  `standard`를 복사해 색만 바꾼다(미백과 혈색을 끄고 `tone`을 넣는다). 한쪽만 바꾸지 않는다(`classicShapesFacesAsBrightDoes`).
- `contour`를 classic에 넣지 않은 것은 빠뜨린 것이 아니다. 그림자 올리기와 얼굴 빛이 누른 음영을 돌려주는 값이라, 두
  빛이 없으면 넣어도 결과가 같다.
- 콧대 하이라이트는 `Tone` 밖에 있다. `tone`이 있으면 얼굴 없는 사진도 바꾸기 때문에(파이프라인), 그 안에 두면 classic이
  얼굴 없는 사진을 원본 그대로 돌려주지 못한다.
- 샤픈은 없앴다. bright에는 처음부터 없었고 classic에서도 빼니 쓰는 방식이 없다. classic의 눈썹과 머리카락은 전보다 덜
  또렷하다. 다시 필요하면 샤픈 단계를 지운 커밋을 되돌린다.
- 색이 그대로인지는 앱 결과로 쟀다(인물 사진 두 장, 얼굴형을 뺀 결과, 부위별 평균색). 콧대를 뺀 15곳 중 14곳이
  변경 전과 채널마다 0.4 안이고, 작은 사진의 아랫입술 한 곳만 파랑이 1.04 줄었다. 얼굴형까지 넣으면 밝기가 급하게
  바뀌는 볼 한 곳이 2 달라지는데, 색이 아니라 픽셀이 옮겨진 것이다.
- 하이라이트의 세기는 하이라이트만 뺀 결과와 견줘 쟀다. 코끝에서 가장 세고(R/G/B +4/+11/+13, 작은 사진은
  +1/+8/+8) 자리는 bright와 같다. 들어간 곳의 평균은 +3.2와 +2.3으로, bright(+2.9, +2.1)보다 조금 세다. classic의 피부가
  더 어두워 흰색까지 여유가 더 있기 때문이다. 자리를 눈대중으로 잡으면 하이라이트를 비껴 재기 쉽다.
- 음영을 되돌리면 볼의 옅은 점과 자국도 조금 더 보인다. 눈으로 보기에 bright와 비슷하다.

## bright의 톤 (2026-12-21)

- `applyTone`은 모든 레시피가 돈다. 순서는 빛(그림자 올리기와 얼굴 빛, 피부에서는 윤곽을 지키며), 입술, 노란 기 빼기, 콧대
  하이라이트다. classic은 `tone`이 `nil`이라 앞의 세 단계가 0이고 하이라이트만 남는다(`classicIgnoresTheAreasOfTheTone`).
- `averageNearbySkin`은 `contour`가 있는 레시피만 돈다. 없으면 반경도 0이라, 돌리면 격자가 사진 크기가 되어 프레임마다 너무
  비싸다.
- 그림자 올리기는 세 채널에 같은 비율을 곱하고, 얼굴 빛은 세 채널에 같은 값을 더한다. 목표 사진에서 배경과 옷은 색
  비율이, 피부는 붉은 기(r−g)의 크기가 그대로였기 때문이다. 그래서 bright의 피부는 원본보다 채도가
  낮다. classic에서 사용자가 싫어한 "허여멀건" 쪽이지만, bright는 사용자가 고른 목표가 그렇다.
- 두 단계 모두 가장 밝은 채널이 흰색에 가까울수록 0으로 줄어 하이라이트와 진한 색이 뭉치지 않는다. 이 보장은 값이 1
  이하일 때만 맞다(`highlightsOnFairSkinStayApart`, `vividColorsOfTheWholePictureStayApart`).
- 얼굴 빛은 `face` 지도로 준다. 눈과 눈썹을 뺀 지도를 넓게 흐리고(얼굴 긴 변의 0.13배) 그다음 피부를 곱한다. 그래서
  눈과 눈썹에 가까울수록 옅고 피부 밖으로는 나가지 않는다(2026-12-23). 전에는 얼굴 전체에 고르게 줬는데 눈썹이 목표보다
  19, 눈두덩이 15, 이마가 10 밝았고 지금은 3, −3, 6이다. 목표가 준 빛을 거꾸로 풀어 보니 볼과 턱은 우리와 같고 이마는 0.6배, 눈썹과 눈은 0.3배쯤이었다.
  스무딩 마스크로 주면 경계가 급해서 눈가에 어두운 테두리가 남는다(`portraitFaceLightFadesSlowlyFromAnEyeToTheCheek`,
  `faceLightFollowsItsOwnWeightAndNotTheSmoothing`).
  - 피부를 곱한 뒤에 흐리면 안 된다. 얼굴 옆 배경과 머리카락까지 밝아져 후광이 생기고, 턱처럼 피부가 끝나는 곳은
    어두워진다(`portraitFaceLightStaysOnSkin`).
  - 목표는 머리카락 가까이에서도 빛이 옅다. 머리카락을 눈처럼 빼면 얼굴 전체 차이가 계산으로 5.3에서 5.1로 줄지만 눈에 띄지
    않아서, 프레임마다 분할 지도를 한 장 더 읽지 않기로 했다.
  - 빼는 여백은 얼굴 크기에 맞춘다. 분석 그림 크기에 맞추면 작은 얼굴에서 여백이 볼까지 닿아 어두운 띠가 생긴다
    (`skinUnderTheEyesOfASmallFaceIsLitLikeThatOfALargeOne`). 흐림은 사진에서 가장 큰 얼굴에 맞추므로, 함께 찍힌
    작은 얼굴은 눈가가 덜 옅고 코 하이라이트가 약하다.
  - 번짐을 막은 대가가 있다. 앱 결과의 얼굴 전체 차이는 번지던 `42d7d03`이 4.7, 지금이 5.4다(그 전에는 7.8). 턱은
    9에서 6~7로 가까워졌고, 볼 바깥쪽과 이마 위쪽은 목표보다 조금 밝아졌다.
- 콧대 하이라이트(2026-12-23): 사용자가 목표 사진의 콧대가 "더 선명"하다고 한 가장 큰 이유다. 목표에서 우리 결과를
  빼면 콧대를 따라 흰 줄이, 코끝에 둥근 점이 남는다. `nose` 지도를 얼굴 랜드마크로 그리고, 흰색 쪽으로 조금 옮긴다
  (흐리기 전 무게가 코끝 1, 콧대 0.5). 피부를 곱해 마스크로 가린 코에는 넣지 않는다(`coveredNoseGetsNoHighlight`). 옮기는
  양은 그 자리 밝기에 비례한다. 고정 비율이면 어두운 피부의 코끝이 분필처럼 뜬다(`noseHighlightOnDarkSkinIsAboutAsStrongAsOnACheek`). 음영을 되돌리는 값을 키우는 것으로는 줄의 흰색이 나오지 않고 볼과 턱까지 진해진다.
- 윤곽(2026-12-22): 사용자가 색은 "괜찮은데" 콧대가 "희미해진 느낌"이라고 했다. 원인은 둘이라 두 곳에서 되돌린다.
  - 스무딩이 콧대 옆 경계를 편다. `shadingAmount`는 고운 결보다 넓은 음영을 밝기로만 되돌린다. 색까지 되돌리거나
    스무딩 반경을 줄이면 볼의 붉은 얼룩이 살아난다(`shadingLeavesBlotchesOfColorEvenedOut`).
  - 두 빛은 밝은 픽셀일수록 작은 비율로 올려서 음영을 누른다. 피부가 밝을수록 심하다. `contour`는 빛의 양을 주변
    피부 밝기로 정하고 그 위에 픽셀의 음영을 다시 얹는다(`noseKeepsItsShape`). 음영을 고정 비율로 키우는
    방식은 계산해 보니 밝은 피부에 모자라고 어두운 피부에 지나쳐서 쓰지 않는다.
  - 한계(앱으로 잼, 2026-12-22): 콧대 굵기(밝고 어두운 한 주기가 짧은 변의 0.08배)의 음영은 가장 밝은 채널이
    0.70~0.76인 피부에서 원본의 0.81~0.86배 남는다. 흰색에 가까운 피부는 밝아질 여유가 없어 더 준다. 0.85, 0.90,
    0.96에서 0.66, 0.56, 0.42배다(두 값을 넣기 전에는 0.48, 0.39, 0.24배). 짧은 변의 0.3배쯤 되는 넓은 음영은 주변
    피부 밝기도 함께 바뀌므로 거의 되돌리지 못한다.
  - 주변 밝기로 바꾼 값은 흰색을 넘을 수 있다. 그때 빛이 음수가 되면 밝은 피부의 붉은 자국이 원본보다 어두워지므로
    `headroom`은 0에서 멈춘다(`patchesOnFairSkinGetBrighter`).
- 주변 피부 밝기는 `averageNearbySkin`이 성긴 격자 텍스처에 구한다. 픽셀마다 넓게 훑으면 실시간 프레임에 너무 비싸다.
  스무딩 마스크로 무게를 줘서 머리카락 옆에 밝은 선이 생기지 않는다(`skinBesideHairGetsNoOutline`). 주변과의 차이는
  20%까지만 보고(콧구멍, `darkSpotsOnSkinStayReadable`), 밝은 쪽은 흰색에 가까우면 줄인다
  (`highlightsOnANoseStayApart`).
- `face`, `lips`, `nose` 지도는 작은 텍스처로 넘기고 GPU가 늘린다. 스무딩 마스크처럼 CPU에서 사진 크기로 그리지 않는다.
- 값은 사용자가 준 실내 셀카 한 쌍(classic 결과와 목표 사진)의 부위별 평균색에 맞췄다. classic 결과에서 미백과 혈색을
  거꾸로 풀어 원본을 추정하고, 앱의 실제 bright 결과가 피부 전체, 입술, 배경의 평균색에서 목표와 채널마다 6(0~255) 안에
  드는 것을 봤다. 부위를 나눠 보면 턱처럼 6을 넘는 곳이 있다(아래). 머리카락은 목표보다 8~12 밝다(어두운 부분은 같고, 빛이 비친 가닥이 밝다). 두 사진은 잇달아 찍은 다른 컷이라 픽셀 단위로는 비교하지 못했다.
- 콧대 음영은 목표의 0.96, 1.13, 1.05, 1.08배다(폭 1932 기준 3~48픽셀 네 굵기, 2026-12-23). spec 기준 0.9~1.1을 6~12픽셀에서
  조금 넘는다. 콧대 윗부분만 보면 0.80~1.13배로 오히려 약한 곳이 있어 `contour`를 낮추지 않았다.
- 윤곽 값은 같은 사진에서 classic의 스무딩까지 거꾸로 푼 원본으로 맞췄다. 스무딩을 풀지 않고 비교하면 두 번 뭉개진
  결과를 보게 된다(2026-12-21에 그렇게 비교했다). 푸는 방법은 원본이 있는 CC0 인물 사진에서 결의 세기가 원본의
  98~107%로 돌아오는 것으로 확인했다.
- 눈, 눈썹, 코를 비교할 때는 두 얼굴을 랜드마크로 겹친 뒤 어긋남을 먼저 잰다. 2026-12-23에 이미 겹친 그림을 한 번 더
  옮겨 10픽셀(폭 1152 기준) 어긋난 채로 쟀고, 눈 위아래에 없는 차이가 나왔다.
- 목표와 아직 다른 것(2026-12-23): 턱은 목표보다 6~7 어둡고, 이마는 4~6 밝고, 볼의 모공은 더 보인다. 턱이 약 4%
  짧고 입술이 7% 얇은 것도 보이지만, 두 컷의 표정 차이일 수 있어 넣지 않았다.
- 두 번째 쌍(2026-12-23, 역광 셀카, 앱의 `bright`와 목표): 앱이 얼굴에서 25~41, 머리카락에서 22~27 밝았다. 얼굴의
  원인은 톤 값보다 촬영으로 본다. 카메라의 기본 설정이 얼굴을 미리 밝힌 사진에 `bright`가 한 번 더 밝혔다(screens.md 촬영).
  기기에서 가까운 얼굴로 잰 비율(`.speed`가 `.balanced`의 0.75배)로 원본을 되돌려 계산하면 얼굴 다섯 곳의 차이가 26~32에서
  1~6으로 줄어서 값은 바꾸지 않았다. 작게 잡힌 얼굴에서 잰 비율은 0.87배쯤이고, 그만큼이면 12~17 넘게 남는다. 같은 역광
  자리에서 앱으로 다시 찍어 봐야 정해진다.
  - 머리카락은 설명하지 못했다. 잰 장면에서 `.balanced`는 어두운 곳을 밝히지 않았고, 첫 쌍에서도 머리카락은 8~12 밝았다. 다시
    찍은 쌍에서도 밝으면 그림자 올리기(`shadowLift`)를 본다.
  - 앨범에서 고른 사진은 카메라 앱이 이미 얼굴을 밝힌 것일 수 있어 `bright`가 두 번 밝힐 수 있다. 앱이 그 사실을 알 방법이 없어
    그대로 둔다.
  - 톤이 맞는지 볼 때는 촬영 설정부터 같은지 본다. 첫 쌍도 카메라가 밝힌 사진에 값을 맞춘 것이라, 평범한 실내에서는 전보다
    어둡게 나올 수 있다(보정 전 얼굴이 19~29 낮아진다). 값을 다시 정한다면 `.speed`로 찍은 쌍으로 한다.
  - 노란 기 빼기는 천장 기준으로 첫 쌍이 5, 이번 쌍이 2쯤을 요구한다. 화이트밸런스 차이일 수 있어 그대로 뒀다.
- 그 사진들과 결과물은 저장소에 없고, 넣지 않는다(사용자 지시).

## 얼굴형 (bright 2026-12-23, classic 2026-12-25)

- 사용자 결정이다("넣어줘"). 레시피의 `shape`가 있을 때만 맨 마지막에 `movePixels`가 돈다. 얼굴 없는 사진은 이
  단계를 거치지 않는다(`pictureWithoutAFaceOrAShapeKeepsItsBytes`). 톤 뒤에 두므로 마스크와 지도는 원래 자리 그대로 쓴다.
- 턱선은 3.3% 좁히고 눈은 가운데에서 6% 키운다. 두 사진의 랜드마크 거리로 맞췄고, 앱 코드로 계산한 광대·볼·턱의 폭과
  눈의 크기가 목표와 1% 안이다. 가운데로 갈수록 덜 움직여서 입은 1.3%, 콧방울은 0.7%만 좁아진다(`mouthMovesMuchLessThanTheJaw`). 안쪽 눈꼬리 사이는 목표보다 2% 좁다(눈을 가운데에서 키우기 때문).
- 옮기는 양은 `FaceWarp`가 긴 변에 점 192개를 놓은 격자에 순수 Swift로 계산하고, GPU는 격자를 늘려 읽는다. 얼굴 수와 상관없이
  셰이더 비용이 같다. 점이 96개면 폭 4032 사진의 400픽셀짜리 얼굴에서 눈이 0.7픽셀 어긋나 두 배로 늘렸다
  (`gridFollowsTheEyesOfASmallFace`). 이보다 더 작은 얼굴은 눈이 덜 커진다. 접힘은 GPU 없이 확인한다(`pictureNeverFolds`: 기울인 얼굴, 돌린 얼굴, 나란한 얼굴, 잘린 얼굴).
- 픽셀 계산은 비율이 아니라 픽셀 좌표로 한다. 폭과 높이의 비율 그대로 재면 기울인 얼굴이 찌그러진다.
- 가장자리 처리 세 가지: 많이 돌린 얼굴에서 가려진 쪽 윤곽이 가운데를 넘어가면 그쪽은 움직이지 않는다. 턱 끝에서는
  윤곽을 끝까지 따라가지 않고 폭을 고정해 천천히 없앤다(바로 아래 옷깃이 급하게 휘지 않게). 사진 가장자리에서는 가져올
  픽셀이 없으므로 0으로 줄인다(`colorsComeFromInsideThePicture`).
- 옮긴 픽셀은 둘레 16개로 섞는다(Catmull-Rom). 가까운 4개만 섞으면 눈썹과 속눈썹이 흐려진다(`fineLinesOnTheFaceStaySharp`).
- 한계: 얼굴 옆의 곧은 선과 볼에 댄 손가락은 턱선과 함께 조금 휜다. 폭 1152 사진에서 가장 많이 움직인 곳이 6.4픽셀이다.
- 확인은 좌표 계산과 그린 무늬로 했고, 2026-12-25에 예시 인물 사진 두 장의 결과를 눈으로 봤다. 실제 카메라로 찍은 얼굴은
  사용자가 iPhone에서 본다.
- 얼굴형을 넣은 뒤로 앱의 결과는 원본과 픽셀 자리가 다르다. 부위별 색을 목표와 다시 비교하려면 `shape`를 뺀 결과로 한다.

## MediaPipe와 Metal 구현
- 정지 사진은 running mode `.image`(CPU), 실시간은 `.liveStream`(GPU delegate)이다. 실시간 답이 CPU로는
  움직이는 얼굴을 따라가지 못해 GPU로 돌린다(concurrency.md 첫 측정). 모델은 번들에서 읽는다.
- MediaPipe 호출은 쓰기 전에 공식 문서(Context7 `/websites/developers_google_edge_mediapipe`)로
  확인한다(여기엔 컴파일 못 한 API 예시가 없다). 결과 타입은 `SkinMask/` 밖으로 내보내지 않는다
  (provider와 `SkinMaskBuilder`만 다룬다).
- `ClassicCorrector`는 nonisolated final class, 렌더는 `@concurrent`, Metal 상태는 init에서 한 번.
- 실시간 미리보기는 `LiveCorrector`가 맡는다(Camera가 아니라 Correction에 둔다). 프레임마다 그 프레임의
  마스크로 보정해 보여 준다(concurrency.md). 마스크는
  `LiveSkinMaskProvider`(`send(_:timestampInMilliseconds:answer:)`, 답의 `nil` = 얼굴 없음) 뒤에 있고,
  `MediaPipeLiveSkinMaskProvider`는 얼굴과 분할 두 작업의 답을 timestamp로 짝지어 한 마스크로 만든다.
  한쪽이 실패한 프레임은 버린다.
- `ClassicFrameRenderer`는 사진 경로와 같은 셰이더 단계를 카메라 프레임에 돌린다. 프레임을
  넣고 빼는 `packFrame`·`unpackFrame`만 더했고, 같은 사진이면 결과가 채널 차이 1 안이다
  (`liveFrameMatchesThePhotoPath`).
- GPUPixel 코드를 가져오면 그 파일 머리 주석과 `NOTICE`에 Apache-2.0 출처를 적는다.
