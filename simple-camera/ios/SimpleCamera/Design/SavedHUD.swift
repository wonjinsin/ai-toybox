import SwiftUI

/// DESIGN.md `components.hud`: the brief confirmation after saving to the photo library.
struct SavedHUD: View {
  var body: some View {
    HStack(spacing: Spacing.sm) {
      Image(systemName: "checkmark")
      Text("사진 보관함에 저장됨")
    }
    .font(TypeToken.subheadlineStrong.font)
    .foregroundStyle(.white)
    .padding(.leading, 14)
    .padding(.trailing, 18)
    .frame(minHeight: 44)
    .background(Capsule().fill(Palette.hud.color))
    // The only shadow in the design system (DESIGN.md "HUD 그림자").
    .shadow(color: .black.opacity(0.18), radius: 9, y: 6)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.updatesFrequently)
  }
}
