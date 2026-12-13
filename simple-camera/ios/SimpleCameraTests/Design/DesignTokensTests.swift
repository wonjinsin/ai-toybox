import Foundation
import Testing
import UIKit

@testable import SimpleCamera

struct DesignTokensTests {
  @Test func paletteMatchesDesignDoc() throws {
    let expected = try DesignFrontMatter().section("colors")
    let palette: [String: RGBA] = [
      "bg": Palette.bg, "grouped": Palette.grouped, "label": Palette.label,
      "label-2": Palette.label2, "separator": Palette.separator, "accent": Palette.accent,
      "on-accent": Palette.onAccent, "scrim": Palette.scrim, "hud": Palette.hud,
    ]

    #expect(Set(expected.keys) == Set(palette.keys))
    for (name, css) in expected {
      #expect(palette[name] == rgba(fromCSS: css), "color \(name)")
    }
  }

  @Test func typeScaleMatchesDesignDocAtDefaultTextSize() throws {
    let expected = try DesignFrontMatter().nestedSection("typography")
    let defaultSize = UITraitCollection(preferredContentSizeCategory: .large)

    #expect(Set(expected.keys) == Set(TypeToken.allCases.map(\.rawValue)))
    for token in TypeToken.allCases {
      let spec = try #require(expected[token.rawValue])
      let style = try #require(uiTextStyle(token.textStyle))
      let font = UIFont.preferredFont(forTextStyle: style, compatibleWith: defaultSize)
      #expect("\(Int(font.pointSize))px" == spec["fontSize"], "size \(token.rawValue)")
      #expect("\(token.cssWeight)" == spec["fontWeight"], "weight \(token.rawValue)")
    }
  }

  @Test func spacingMatchesDesignDoc() throws {
    let expected = try DesignFrontMatter().section("spacing")
    let spacing: [String: CGFloat] = [
      "label-gap": Spacing.labelGap, "sm": Spacing.sm, "method-gap": Spacing.methodGap,
      "md": Spacing.md, "edge": Spacing.edge, "lg": Spacing.lg,
    ]

    #expect(Set(expected.keys) == Set(spacing.keys))
    for (name, value) in expected {
      #expect(spacing[name].map { "\(Int($0))px" } == value, "spacing \(name)")
    }
  }

  @Test func cornerRadiiMatchDesignDoc() throws {
    // `capsule` is the "half the height" rule, drawn with SwiftUI's Capsule shape.
    let expected = try DesignFrontMatter().section("rounded").filter { $0.key != "capsule" }
    let radius: [String: CGFloat] = ["sheet": Radius.sheet, "thumb": Radius.thumb]

    #expect(Set(expected.keys) == Set(radius.keys))
    for (name, value) in expected {
      #expect(radius[name].map { "\(Int($0))px" } == value, "radius \(name)")
    }
  }
}
