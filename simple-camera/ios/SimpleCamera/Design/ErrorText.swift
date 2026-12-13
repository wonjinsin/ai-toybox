/// The only owner of user-facing error sentences. `AppError.code` never reaches the screen.
enum ErrorText {
  static func message(for error: AppError) -> String {
    switch error.code {
    case .captureFailed: "사진을 찍지 못했어요. 다시 찍어 주세요."
    case .modelMissing: "보정에 필요한 파일이 없어서 보정할 수 없어요."
    case .photoUnreadable: "이 사진을 열 수 없어요. 다른 사진을 골라 주세요."
    case .renderFailed: "보정하지 못했어요. 다시 시도해 주세요."
    case .saveDenied: "사진을 저장할 권한이 없어요. 설정에서 사진 추가를 허용해 주세요."
    case .saveFailed: "사진을 저장하지 못했어요. 다시 시도해 주세요."
    }
  }
}
