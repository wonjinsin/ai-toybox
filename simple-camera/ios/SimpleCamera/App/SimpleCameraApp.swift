import SwiftUI

@main
struct SimpleCameraApp: App {
  var body: some Scene {
    WindowGroup {
      CameraView()
        .preferredColorScheme(.light)  // Light-only by product decision.
    }
  }
}
