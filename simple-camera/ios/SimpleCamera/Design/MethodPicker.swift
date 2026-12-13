import CoreGraphics
import SwiftUI

/// The correction method row: one photo thumbnail per method, in `CorrectionMethod` order.
struct MethodPicker: View {
  let selected: CorrectionMethod
  /// `nil` draws an empty grouped square, as on the camera before the first live snapshot.
  let thumbnail: (CorrectionMethod) -> CGImage?
  let onSelect: (CorrectionMethod) -> Void

  /// DESIGN.md `components.method-thumb`.
  private static let thumbSize: CGFloat = 56
  /// Room for the selection ring, so the scroll view does not clip it.
  private static let ringInset: CGFloat = 4
  /// DESIGN.md: thumbnails sit this far below the sheet top on the camera and the editor alike.
  private static let thumbnailsBelowSheetTop: CGFloat = 56
  /// Space to leave above the picker in a sheet; the picker adds `ringInset` itself.
  static let sheetTopPadding: CGFloat = thumbnailsBelowSheetTop - ringInset

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(alignment: .top, spacing: Spacing.methodGap) {
        ForEach(CorrectionMethod.allCases, id: \.self) { method in
          item(method)
        }
      }
      .padding(.horizontal, Spacing.edge)
      .padding(.vertical, Self.ringInset)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("보정 방식")
  }

  private func item(_ method: CorrectionMethod) -> some View {
    let isSelected = method == selected
    let shape = RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
    return Button {
      onSelect(method)
    } label: {
      VStack(spacing: Spacing.labelGap) {
        Palette.grouped.color
          .overlay {
            if let image = thumbnail(method) {
              Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
            }
          }
          .frame(width: Self.thumbSize, height: Self.thumbSize)
          .clipShape(shape)
          .overlay {
            if isSelected {
              RoundedRectangle(cornerRadius: Radius.thumb + Self.ringInset, style: .continuous)
                .strokeBorder(Palette.accent.color, lineWidth: 2)
                .padding(-Self.ringInset)
            }
          }
        Text(method.title)
          .font((isSelected ? TypeToken.captionStrong : TypeToken.caption).font)
          .foregroundStyle((isSelected ? Palette.accent : Palette.label2).color)
          .lineLimit(1)
      }
      .frame(width: Self.thumbSize)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
