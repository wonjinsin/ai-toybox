# SimpleCamera (iOS)

피부 보정 방식을 골라 찍는 개인용 iOS 카메라 앱이다. 제품 사실은 `../PRODUCT.md`,
화면 규칙은 `../DESIGN.md`, 코드 구조 규칙은 `../.claude/rules/architecture.md`에 있다.

## 필요한 것

- Xcode 27 이상(Swift 6.4). MediaPipe 1.3.0 이상의 바이너리가 Swift 6.4로 빌드돼 있어서
  Xcode 26.x(Swift 6.2)로는 MediaPipe를 읽지 못한다. Xcode 27은 macOS Tahoe 26.6 이상에서 돈다.
- Homebrew와 XcodeGen: `brew install xcodegen`

## 처음 설치

`simple-camera/ios/`에서 순서대로 실행한다.

```sh
./scripts/fetch-models.sh   # MediaPipe 모델 두 개를 받는다
xcodegen generate           # project.yml로 SimpleCamera.xcodeproj를 만든다
open SimpleCamera.xcodeproj
```

- 모델 파일(`SimpleCamera/Resources/Models/`)과 `SimpleCamera.xcodeproj`는 git에 넣지 않는다.
- 내려받기 스크립트는 Hugging Face 커밋을 고정한 URL로 받고 SHA-256을 확인한다. 이미 받은
  파일이 맞으면 다시 받지 않는다.
- 모델 파일을 처음 받거나 소스 파일을 추가·삭제하면 `xcodegen generate`를 다시 실행한다.
  생성 시점에 있던 파일만 프로젝트에 들어간다.

## 테스트와 검사

```sh
xcodebuild test -scheme SimpleCamera \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
xcrun swift-format lint --strict --recursive SimpleCamera SimpleCameraTests
```

- 디자인 토큰 테스트는 `../DESIGN.md`를 Mac 디스크에서 직접 읽는다. 그래서 시뮬레이터에서만
  통과하고 실기기에서는 실패한다.
- 카메라, 실시간 보정, 미리보기 프레임 수는 시뮬레이터로 확인할 수 없다. 실기기에서 확인한다.

## TestFlight에 올리기

`simple-camera/ios/`에서 실행한다. 이 맥의 Xcode에 로그인된 Apple 계정으로 서명하고 올린다.

```sh
./scripts/fetch-models.sh   # 모델이 없어도 빌드는 되고 보정만 안 된다
xcodegen generate
xcodebuild archive -scheme SimpleCamera -destination 'generic/platform=iOS' \
  -archivePath build/SimpleCamera.xcarchive DEVELOPMENT_TEAM=<팀 ID> -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/SimpleCamera.xcarchive \
  -exportOptionsPlist ExportOptions.plist -exportPath build/upload -allowProvisioningUpdates
```

- 다시 올릴 때는 `project.yml`의 `CURRENT_PROJECT_VERSION`을 올린다. 같은 버전에 같은 빌드 번호는 받지 않는다.
- App Store Connect에 `com.wonjinsin.SimpleCamera` 앱이 먼저 있어야 한다.
- 우리 코드가 신고 대상 API(파일 날짜, 디스크 공간 등)를 새로 쓰면 `PrivacyInfo.xcprivacy`에 이유를 더한다.
- TestFlight 빌드는 90일 뒤에 만료된다.

## 카메라 방식 예시 그림

카메라 화면의 방식 줄(없음, classic, bright)은 앱에 넣어 둔 고정 사진을 보여 준다
(`SimpleCamera/Resources/MethodSamples/`, git에 넣는다). 레시피를 바꾸면 다시 만든다.
지금 `method-bright.png`는 얼굴형 보정(2026-12-23)을 넣기 전에 만든 그림이다.

```sh
./scripts/make-method-samples.sh   # 예시 사진의 원본과 지금 방식별 결과를 같은 자리에서 자른다
```

- 예시 사진은 `../design/assets/method-sample.jpg`다(출처는 그 폴더의 `CREDITS.md`).
- 임시 폴더에서 만들므로 `../compare-set/`은 건드리지 않는다.
- 방식을 더하면 그 방식의 그림도 더한다. `CompareSetExport`는 모든 방식의 결과를 만들므로
  `make-method-samples.sh`에 자르는 줄만 더한다. 그림이 없으면 `MethodSampleTests`가 실패한다.

## 비교 세트

같은 원본으로 이 앱(classic, bright)과 상용 앱 결과를 나란히 보는 로컬 폴더다(`../compare-set/`, git 제외).

```sh
./scripts/export-compare-set.sh   # compare-set/originals/의 사진을 방식마다 보정해 classic/, bright/에 쓴다
```

- 시뮬레이터에서 실제 모델과 셰이더로 돌린다(`CompareSetExport`). `COMPARE_SET_DIR`가 없으면
  보통 테스트 실행에서는 건너뛴다.
- 상용 앱 결과는 휴대폰에서 만들어 같은 파일 이름으로 `beautyplus/`, `soda/`에 넣고, 항목별 판단은
  `NOTES.md`에 적는다. 상용 앱의 값이나 결과물을 앱 코드에 쓰지 않는다.
