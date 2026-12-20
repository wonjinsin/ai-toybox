import PhotosUI
import SwiftUI

/// DESIGN.md "빈 상태 (카메라 권한 없음)", shown instead of the camera when access is denied.
/// Correcting an album photo needs no camera, so that path stays open here.
struct PermissionView: View {
  /// The slashed camera from design/permission.html. There is no `camera.slash` symbol.
  static let glyph = "video.slash"

  /// The same picker selection the camera screen's album button uses. `nil` while no photo is
  /// being handed over.
  @Binding var pickedItem: PhotosPickerItem?
  @Environment(\.openURL) private var openURL
  /// Grows with the glyph, which follows Dynamic Type.
  @ScaledMetric(relativeTo: .largeTitle) private var glyphCircle: CGFloat = 76

  var body: some View {
    VStack(spacing: 0) {
      Image(systemName: Self.glyph)
        .font(.largeTitle)  // 34pt at the default text size.
        .foregroundStyle(Palette.label.color)
        .frame(width: glyphCircle, height: glyphCircle)
        .background(Palette.grouped.color, in: Circle())
        .accessibilityHidden(true)
        .padding(.bottom, Spacing.edge)
      Text("카메라 권한이 필요해요")
        .font(TypeToken.title2.font)
        .foregroundStyle(Palette.label.color)
        .padding(.bottom, Spacing.sm)
      Text("설정에서 카메라 접근을 허용하면 바로 찍을 수 있어요. 앨범 사진 보정은 권한 없이도 쓸 수 있어요.")
        .font(TypeToken.subheadline.font)
        .foregroundStyle(Palette.label2.color)
        .padding(.bottom, Spacing.lg)
      Button(action: openSettings) {
        Text("설정 열기")
          .font(TypeToken.headline.font)
          .foregroundStyle(Palette.onAccent.color)
          .frame(maxWidth: .infinity, minHeight: Size.primaryButton)
          .background(Palette.accent.color, in: Capsule())
      }
      // The system picker needs no photo library permission.
      PhotosPicker(selection: $pickedItem, matching: .images) {
        AlbumButtonLabel()
      }
      .padding(.top, Spacing.sm)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, Spacing.lg)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.bg.color)
  }

  private func openSettings() {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    openURL(url)
  }
}

/// DESIGN.md "보조 텍스트 버튼". Its own view because the picker's label closure is Sendable
/// and cannot read the main-actor tokens itself.
private struct AlbumButtonLabel: View {
  var body: some View {
    Text("앨범 사진 보정하기")
      .font(TypeToken.subheadlineStrong.font)
      .foregroundStyle(Palette.accent.color)
      .padding(.horizontal, Spacing.md)
      .frame(minHeight: Size.secondaryButton)
  }
}

/// Component sizes from DESIGN.md, in points.
private enum Size {
  static let primaryButton: CGFloat = 50
  static let secondaryButton: CGFloat = 44
}
