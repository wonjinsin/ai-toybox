import SwiftUI

/// Camera screen skeleton from design/camera.html: a 3:4 photo slot on top and a white sheet
/// holding the album, shutter and flip slots. Preview, capture and flip come in later tasks.
struct CameraView: View {
  var body: some View {
    VStack(spacing: 0) {
      Palette.grouped.color
        .aspectRatio(3 / 4, contentMode: .fit)
        // The frame takes its full 3:4 height first; the sheet gets what is left.
        .layoutPriority(1)
        .accessibilityElement()
        .accessibilityLabel("카메라 미리보기")
      sheet
    }
    // The grouped band behind the sheet's top corners keeps the photo frame uncovered.
    .background(Palette.grouped.color)
    .ignoresSafeArea(edges: .top)
  }

  private var sheet: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      captureRow
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous
      )
      .fill(Palette.bg.color)
      .ignoresSafeArea(edges: .bottom)
    }
  }

  private var captureRow: some View {
    HStack {
      AlbumSlot()
      Spacer()
      ShutterSlot()
      Spacer()
      FlipSlot()
    }
    .padding(.horizontal, Spacing.edge)
    .frame(height: Size.captureRow)
  }
}

/// Component sizes from DESIGN.md `components`, in points.
private enum Size {
  static let captureRow: CGFloat = 92
  static let albumThumb: CGFloat = 48
  static let roundButton: CGFloat = 48
  static let shutter: CGFloat = 76
  static let shutterRing: CGFloat = 4
  static let shutterCore: CGFloat = 58
}

/// Shows the photo icon; the last photo this app saved replaces it in Task 2.
private struct AlbumSlot: View {
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
    shape
      .fill(Palette.grouped.color)
      .overlay { shape.strokeBorder(Palette.separator.color, lineWidth: 1) }
      .overlay {
        Image(systemName: "photo")
          .font(.title3)
          .foregroundStyle(Palette.label.color)
      }
      .frame(width: Size.albumThumb, height: Size.albumThumb)
      .accessibilityElement()
      .accessibilityLabel("앨범에서 사진 고르기")
  }
}

private struct ShutterSlot: View {
  var body: some View {
    Circle()
      .strokeBorder(Palette.accent.color, lineWidth: Size.shutterRing)
      .overlay {
        Circle()
          .fill(Palette.accent.color)
          .frame(width: Size.shutterCore, height: Size.shutterCore)
      }
      .frame(width: Size.shutter, height: Size.shutter)
      .accessibilityElement()
      .accessibilityLabel("촬영")
  }
}

private struct FlipSlot: View {
  var body: some View {
    Circle()
      .fill(Palette.grouped.color)
      .overlay {
        Image(systemName: "arrow.triangle.2.circlepath.camera")
          .font(.title3)
          .foregroundStyle(Palette.label.color)
      }
      .frame(width: Size.roundButton, height: Size.roundButton)
      .accessibilityElement()
      .accessibilityLabel("전면·후면 카메라 전환")
  }
}
