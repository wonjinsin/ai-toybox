import PhotosUI
import SwiftUI

/// Camera screen from design/camera.html: the 3:4 live preview on top and a white sheet holding
/// the method row above the album, shutter and flip buttons. Without camera access the
/// permission screen replaces it.
struct CameraView: View {
  let model: CameraModel

  @State private var pickedItem: PhotosPickerItem?
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    // Swapped in place rather than shown as a full-screen cover: on iOS 26 and 27 the cover
    // came up without the status bar safe area and pushed the editor's bar underneath it.
    if let editModel = model.editModel {
      EditView(model: editModel, onClose: model.closeEditor)
    } else {
      cameraOrPermission
        // Runs again when the editor closes, so the camera comes back after it.
        .task { await model.startCamera() }
        .onDisappear(perform: model.stopCamera)
        .onChange(of: scenePhase) { _, phase in
          // Coming back from Settings: access may have been allowed there.
          if phase == .active { Task { await model.recheckAccess() } }
        }
        .onChange(of: pickedItem) { _, item in
          guard let item else { return }
          pickedItem = nil
          Task {
            // A failed transfer arrives as nil and the model reports it as unreadable.
            let data = try? await item.loadTransferable(type: Data.self)
            await model.openPhoto(data)
          }
        }
        .alert(
          model.failure.map(ErrorText.message(for:)) ?? "",
          isPresented: Binding(
            get: { model.failure != nil },
            set: { if !$0 { model.dismissFailure() } })
        ) {
          Button("확인", role: .cancel) {}
        }
    }
  }

  @ViewBuilder private var cameraOrPermission: some View {
    if model.cameraStatus == .denied {
      PermissionView(pickedItem: $pickedItem)
    } else {
      camera
    }
  }

  private var camera: some View {
    VStack(spacing: 0) {
      Palette.grouped.color
        .aspectRatio(3 / 4, contentMode: .fit)
        .overlay {
          // Without a running camera, as on the simulator, the empty frame stays.
          if model.cameraStatus == .running {
            LivePreview(showsOriginal: model.isComparing, connect: model.connectPreview)
          }
        }
        .clipped()
        // The frame takes its full 3:4 height first; the sheet gets what is left.
        .layoutPriority(1)
        .accessibilityElement()
        .accessibilityLabel(model.isComparing ? "원본 미리보기" : "카메라 미리보기")
        .overlay(alignment: .bottomTrailing) {
          // Nothing to compare until the camera shows a picture.
          if model.cameraStatus == .running {
            CompareButton(isPressed: model.isComparing) { pressing in
              if pressing { model.beginComparing() } else { model.endComparing() }
            }
            .padding(.trailing, Spacing.edge)
            .padding(.bottom, Spacing.md)
          }
        }
      sheet
    }
    // Lives as long as the camera is on screen; the editor and permission screen end it.
    .task { await model.renderMethodThumbnails() }
    // The grouped band behind the sheet's top corners keeps the photo frame uncovered.
    .background(Palette.grouped.color)
    .ignoresSafeArea(edges: .top)
    // Outside the safe-area escape, so the badge sits just below the status bar on any device.
    .overlay(alignment: .top) {
      if model.isComparing {
        OriginalBadge()
          .padding(.top, Spacing.sm)
          // The preview's label already says "원본 미리보기"; one announcement is enough.
          .accessibilityHidden(true)
      }
    }
  }

  private var sheet: some View {
    VStack(spacing: 0) {
      MethodPicker(
        selected: model.selectedMethod, thumbnail: model.thumbnail(for:), onSelect: model.select
      )
      .padding(.top, MethodPicker.sheetTopPadding)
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
    // Read on the main actor: the picker's label closure is Sendable.
    let albumThumbnail = model.albumThumbnail
    return HStack {
      // The system picker needs no photo library permission.
      PhotosPicker(selection: $pickedItem, matching: .images) {
        AlbumSlot(thumbnail: albumThumbnail)
      }
      .accessibilityLabel("앨범에서 사진 고르기")
      Spacer()
      ShutterButton { Task { await model.capture() } }
      Spacer()
      FlipButton(action: model.flipCamera)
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

/// The last photo this app saved, or the photo icon when it has saved none.
private struct AlbumSlot: View {
  let thumbnail: CGImage?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
    Palette.grouped.color
      .overlay {
        if let thumbnail {
          Image(decorative: thumbnail, scale: 1)
            .resizable()
            .scaledToFill()
        } else {
          Image(systemName: "photo")
            .font(.title3)
            .foregroundStyle(Palette.label.color)
        }
      }
      .frame(width: Size.albumThumb, height: Size.albumThumb)
      .clipShape(shape)
      .overlay { shape.strokeBorder(Palette.separator.color, lineWidth: 1) }
  }
}

private struct ShutterButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Circle()
        .strokeBorder(Palette.accent.color, lineWidth: Size.shutterRing)
        .overlay {
          Circle()
            .fill(Palette.accent.color)
            .frame(width: Size.shutterCore, height: Size.shutterCore)
        }
        .frame(width: Size.shutter, height: Size.shutter)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("촬영")
  }
}

private struct FlipButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Circle()
        .fill(Palette.grouped.color)
        .overlay {
          Image(systemName: "arrow.triangle.2.circlepath.camera")
            .font(.title3)
            .foregroundStyle(Palette.label.color)
        }
        .frame(width: Size.roundButton, height: Size.roundButton)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("전면·후면 카메라 전환")
  }
}
