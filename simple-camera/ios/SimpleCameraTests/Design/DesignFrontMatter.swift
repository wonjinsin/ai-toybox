import Foundation
import SwiftUI
import UIKit

@testable import SimpleCamera

/// Token front matter of simple-camera/DESIGN.md, the source of truth the Swift tokens mirror.
nonisolated struct DesignFrontMatter {
  private let lines: [String]

  init(filePath: String = #filePath) throws {
    // filePath is .../simple-camera/ios/SimpleCameraTests/Design/<this file>.
    let designDoc = URL(fileURLWithPath: filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("DESIGN.md")
    let text = try String(contentsOf: designDoc, encoding: .utf8)
    let all = text.components(separatedBy: "\n")
    let end = all.dropFirst().firstIndex(of: "---") ?? all.endIndex
    lines = Array(all[1..<end])
  }

  /// `key: value` pairs directly under a top-level section such as `colors`.
  func section(_ name: String) -> [String: String] {
    var result: [String: String] = [:]
    for line in body(of: name) where !line.hasPrefix("    ") {
      if let (key, value) = Self.pair(line), !value.isEmpty {
        result[key] = value
      }
    }
    return result
  }

  /// Entries one level deeper, such as `typography.title2.fontSize`.
  func nestedSection(_ name: String) -> [String: [String: String]] {
    var result: [String: [String: String]] = [:]
    var current: String?
    for line in body(of: name) {
      guard let (key, value) = Self.pair(line) else { continue }
      if line.hasPrefix("    ") {
        if let current { result[current, default: [:]][key] = value }
      } else {
        current = key
      }
    }
    return result
  }

  private func body(of name: String) -> ArraySlice<String> {
    guard let start = lines.firstIndex(of: "\(name):") else { return [] }
    let rest = lines[(start + 1)...]
    let end = rest.firstIndex { !$0.isEmpty && !$0.hasPrefix(" ") } ?? rest.endIndex
    return rest[..<end]
  }

  private static func pair(_ line: String) -> (String, String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard let colon = trimmed.firstIndex(of: ":") else { return nil }
    let key = String(trimmed[..<colon])
    let value = trimmed[trimmed.index(after: colon)...]
      .trimmingCharacters(in: .whitespaces)
      .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
    return (key, value)
  }
}

/// Parses the two CSS color forms DESIGN.md uses: `#RRGGBB` and `rgba(r, g, b, a)`.
nonisolated func rgba(fromCSS css: String) -> RGBA? {
  if css.hasPrefix("#"), css.count == 7, let value = UInt32(css.dropFirst(), radix: 16) {
    return RGBA(
      red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF),
      blue: UInt8(value & 0xFF), opacity: 1)
  }
  guard css.hasPrefix("rgba("), css.hasSuffix(")") else { return nil }
  let parts = css.dropFirst(5).dropLast().split(separator: ",").map {
    $0.trimmingCharacters(in: .whitespaces)
  }
  guard parts.count == 4, let r = UInt8(parts[0]), let g = UInt8(parts[1]),
    let b = UInt8(parts[2]), let a = Double(parts[3])
  else { return nil }
  return RGBA(red: r, green: g, blue: b, opacity: a)
}

nonisolated func uiTextStyle(_ style: Font.TextStyle) -> UIFont.TextStyle? {
  switch style {
  case .title2: .title2
  case .headline: .headline
  case .subheadline: .subheadline
  case .footnote: .footnote
  case .caption: .caption1
  default: nil
  }
}
