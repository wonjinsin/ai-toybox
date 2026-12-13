import Testing
import UIKit

@testable import SimpleCamera

struct PermissionViewTests {
  @Test func glyphIsAnSFSymbol() {
    #expect(UIImage(systemName: PermissionView.glyph) != nil)
  }
}
