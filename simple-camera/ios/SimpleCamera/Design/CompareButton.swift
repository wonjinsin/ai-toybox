import SwiftUI

/// DESIGN.md "원본 비교 버튼": a 44pt circle that reports press and release, so the
/// screen shows the original only while it is held. DESIGN.md puts it on the camera and
/// edit screens.
struct CompareButton: View {
  let isPressed: Bool
  let onPressingChanged: (Bool) -> Void

  var body: some View {
    Image(systemName: "circle.lefthalf.filled")
      .font(.title2)
      .foregroundStyle(isPressed ? Palette.label.color : .white)
      .frame(width: 44, height: 44)
      .background {
        if isPressed {
          Circle().fill(.white)
        } else {
          // The closest system material to the design's 16pt backdrop blur.
          Circle().fill(Palette.scrim.color).background(.ultraThinMaterial, in: Circle())
        }
      }
      .contentShape(Circle())
      // An endless long press never fires; it only reports when the finger lands and lifts.
      .onLongPressGesture(
        minimumDuration: .infinity, maximumDistance: .infinity, perform: {},
        onPressingChanged: onPressingChanged
      )
      .accessibilityElement()
      .accessibilityLabel("누르고 있는 동안 원본 보기")
      .accessibilityAddTraits(isPressed ? [.isButton, .isSelected] : .isButton)
  }
}
