/// The one error that crosses areas. `code` is for tests and logs; screens map it to text.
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
