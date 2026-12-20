import SwiftUI

/// DESIGN.md `components.badge`: marks the photo as the original while compare is held.
struct OriginalBadge: View {
  var body: some View {
    Text("원본")
      .font(TypeToken.footnoteStrong.font)
      .foregroundStyle(.white)
      .padding(.horizontal, 14)
      .frame(minHeight: 30)
      .background(Capsule().fill(Palette.hud.color))
  }
}
