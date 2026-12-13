import SwiftUI

/// Edit screen from design/edit.html: navigation bar, the whole photo in a 3:4 frame,
/// and the method row in the sheet below.
struct EditView: View {
  let model: EditModel
  let onClose: () -> Void

  @State private var showsSavedHUD = false

  private static let hudDuration: Duration = .seconds(1.5)
  /// design/edit.html: the method row sits 56pt below the sheet top.
  private static let methodRowTop: CGFloat = 52

  var body: some View {
    VStack(spacing: 0) {
      navigationBar
      photo
      sheet
    }
    .background(Palette.bg.color)
    .onChange(of: model.saveState) { _, state in
      if state == .saved { showsSavedHUD = true }
    }
    .task(id: showsSavedHUD) {
      guard showsSavedHUD else { return }
      try? await Task.sleep(for: Self.hudDuration)
      showsSavedHUD = false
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

  private var navigationBar: some View {
    ZStack {
      Text("편집")
        .font(TypeToken.headline.font)
        .foregroundStyle(Palette.label.color)
      HStack {
        Button(action: onClose) {
          Image(systemName: "chevron.left")
            .font(.title3)
            .foregroundStyle(Palette.label.color)
            .frame(width: 44, height: 44)
        }
        .accessibilityLabel("카메라로 돌아가기")
        Spacer()
        SaveButton(state: model.saveState) {
          Task { await model.save() }
        }
      }
      .padding(.leading, Spacing.sm)
      .padding(.trailing, 12)
    }
    .frame(height: 44)
    .padding(.bottom, 2)
  }

  private var photo: some View {
    Palette.grouped.color
      .aspectRatio(3 / 4, contentMode: .fit)
      .overlay {
        // Contain, not fill: what you see is what gets saved.
        Image(decorative: model.displayedPhoto, scale: 1)
          .resizable()
          .scaledToFit()
      }
      .clipped()
      .overlay(alignment: .top) {
        if model.isComparing {
          OriginalBadge()
            .padding(.top, Spacing.md)
        } else if showsSavedHUD {
          SavedHUD()
            .padding(.top, Spacing.md)
            .transition(.opacity)
        }
      }
      .animation(.default, value: showsSavedHUD)
      .layoutPriority(1)
      .accessibilityElement()
      .accessibilityLabel(model.isComparing ? "원본 사진" : "편집 중인 사진")
      .overlay(alignment: .bottomTrailing) {
        CompareButton(isPressed: model.isComparing) { pressing in
          if pressing { model.beginComparing() } else { model.endComparing() }
        }
        .padding(.trailing, Spacing.edge)
        .padding(.bottom, Spacing.md)
      }
  }

  private var sheet: some View {
    VStack(spacing: 0) {
      MethodPicker(
        selected: model.selectedMethod,
        thumbnail: { model.thumbnail(for: $0) },
        onSelect: model.select
      )
      .padding(.top, Self.methodRowTop)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous
      )
      .fill(Palette.bg.color)
      .ignoresSafeArea(edges: .bottom)
    }
    // The grouped band behind the sheet's top corners keeps the photo frame uncovered.
    .background(Palette.grouped.color.ignoresSafeArea(edges: .bottom))
  }
}

/// DESIGN.md `components.button-save`: a 34pt capsule with a 44pt hit area.
private struct SaveButton: View {
  let state: EditModel.SaveState
  let action: () -> Void

  var body: some View {
    let isReady = state == .ready
    Button(action: action) {
      Text(state == .saved ? "저장됨" : "저장")
        .font(TypeToken.subheadlineStrong.font)
        .foregroundStyle((isReady ? Palette.onAccent : Palette.label2).color)
        .padding(.horizontal, Spacing.md)
        .frame(height: 34)
        .background(Capsule().fill((isReady ? Palette.accent : Palette.grouped).color))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!isReady)
  }
}
