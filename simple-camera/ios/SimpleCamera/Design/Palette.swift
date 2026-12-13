import SwiftUI

/// An sRGB color as DESIGN.md writes it, kept as plain numbers so tests can compare it.
nonisolated struct RGBA: Equatable, Sendable {
  let red: UInt8
  let green: UInt8
  let blue: UInt8
  let opacity: Double

  var color: Color {
    Color(
      .sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255,
      opacity: opacity)
  }
}

/// Colors from DESIGN.md `colors`. Light only, so there is no dark variant.
enum Palette {
  static let bg = RGBA(red: 0xFF, green: 0xFF, blue: 0xFF, opacity: 1)
  static let grouped = RGBA(red: 0xF2, green: 0xF2, blue: 0xF7, opacity: 1)
  static let label = RGBA(red: 0x11, green: 0x11, blue: 0x11, opacity: 1)
  static let label2 = RGBA(red: 0x63, green: 0x63, blue: 0x66, opacity: 1)
  static let separator = RGBA(red: 0xE5, green: 0xE5, blue: 0xEA, opacity: 1)
  static let accent = RGBA(red: 0xE0, green: 0x24, blue: 0x5E, opacity: 1)
  static let onAccent = RGBA(red: 0xFF, green: 0xFF, blue: 0xFF, opacity: 1)
  static let scrim = RGBA(red: 0, green: 0, blue: 0, opacity: 0.55)
  static let hud = RGBA(red: 28, green: 28, blue: 30, opacity: 0.9)
}
