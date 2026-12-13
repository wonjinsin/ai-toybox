import SwiftUI

@main
struct SimpleCameraApp: App {
  @State private var root = AppRoot()

  var body: some Scene {
    WindowGroup {
      CameraView(model: root.cameraModel)
        .preferredColorScheme(.light)  // Light-only by product decision.
    }
  }
}
