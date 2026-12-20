import SwiftUI

/// Type scale from DESIGN.md `typography`. Each token rides an iOS text style so it follows
/// Dynamic Type; the DESIGN.md pixel sizes are those styles at the default text size.
enum TypeToken: String, CaseIterable {
  case title2
  case headline
  case subheadline
  case subheadlineStrong = "subheadline-strong"
  case footnoteStrong = "footnote-strong"
  case caption
  case captionStrong = "caption-strong"

  var textStyle: Font.TextStyle {
    switch self {
    case .title2: .title2
    case .headline: .headline
    case .subheadline, .subheadlineStrong: .subheadline
    case .footnoteStrong: .footnote
    case .caption, .captionStrong: .caption
    }
  }

  /// CSS weight as written in DESIGN.md.
  var cssWeight: Int {
    switch self {
    case .title2, .captionStrong: 700
    case .headline, .subheadlineStrong, .footnoteStrong: 600
    case .caption: 500
    case .subheadline: 400
    }
  }

  var font: Font {
    .system(textStyle, weight: fontWeight)
  }

  private var fontWeight: Font.Weight {
    switch cssWeight {
    case 700: .bold
    case 600: .semibold
    case 500: .medium
    default: .regular
    }
  }
}
