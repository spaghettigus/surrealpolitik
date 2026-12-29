/// Pure-integer editorial pigment gamut shared by client color selectors and server validation.
/// Keeps hand-inked outlines legible (no pitch-black erasure) and Fine Cotton Broadsheet colors
/// cohesive (no raw digital neon clipping), while still allowing bold surrealist outliers.
public enum TintGamut {
  /// Allowed ITU-R BT.709 integer luminance range (`0...255`).
  /// Floor 58 preserves black ink outlines; ceiling 232 preserves highlights against cotton paper.
  public static let lumaRange: ClosedRange<Int> = 58...232

  /// Maximum channel spread (`max(R,G,B) - min(R,G,B)`) for a given luminance `y`.
  /// Allows bold surreal pigments (cobalt, absinthe lime, shocking cerise, peacock) while preventing
  /// harsh clipped primary neon at high brightness.
  public static func chromaCap(forLuma y: Int) -> Int {
    y > 165 ? 165 : 205
  }

  /// Splits `0xRRGGBB` into `[r, g, b]` (`0...255`).
  public static func channels(_ rgb: Int) -> (r: Int, g: Int, b: Int) {
    ((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF)
  }

  /// Packs clamped `0...255` channels into `0xRRGGBB`.
  public static func pack(r: Int, g: Int, b: Int) -> Int {
    (max(0, min(255, r)) << 16) | (max(0, min(255, g)) << 8) | max(0, min(255, b))
  }

  /// Integer BT.709 relative luminance (`0...255`), matching across macOS and Linux with zero Float.
  public static func luma(r: Int, g: Int, b: Int) -> Int {
    (2126 * r + 7152 * g + 722 * b + 5000) / 10000
  }

  public static func luma(of rgb: Int) -> Int {
    let c = channels(rgb)
    return luma(r: c.r, g: c.g, b: c.b)
  }

  /// Returns `true` iff `rgb` is a valid 24-bit color within the allowed Editorial Ink gamut.
  public static func isAllowed(_ rgb: Int) -> Bool {
    guard (0...0xFF_FFFF).contains(rgb) else { return false }
    let c = channels(rgb)
    let y = luma(r: c.r, g: c.g, b: c.b)
    let chroma = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b))
    return lumaRange.contains(y) && chroma <= chromaCap(forLuma: y)
  }

  /// Deterministically clamps any 24-bit RGB color into `TintGamut`, returning already-allowed
  /// colors unchanged. Guaranteed to satisfy `isAllowed(clamp(x)) == true` for all `2^24` inputs.
  public static func clamp(_ rgb: Int) -> Int {
    var value = rgb & 0xFF_FFFF
    if isAllowed(value) { return value }

    for _ in 0..<12 {
      if isAllowed(value) { return value }
      value = step(value)
    }

    // Guaranteed monotonic fallback if integer rounding hovered on a boundary.
    let y = max(lumaRange.lowerBound, min(lumaRange.upperBound, luma(of: value)))
    return pack(r: y, g: y, b: y)
  }

  private static func step(_ rgb: Int) -> Int {
    let c = channels(rgb)
    let y = luma(r: c.r, g: c.g, b: c.b)
    let hi = max(c.r, max(c.g, c.b))
    let lo = min(c.r, min(c.g, c.b))
    let chroma = hi - lo
    let cap = chromaCap(forLuma: y)

    if chroma > cap {
      // Pull excessive chroma smoothly toward the color's own luminance gray.
      let r = y + (c.r - y) * cap / chroma
      let g = y + (c.g - y) * cap / chroma
      let b = y + (c.b - y) * cap / chroma
      return pack(r: r, g: g, b: b)
    } else if y < lumaRange.lowerBound {
      // Lift near-black toward ivory so hand-inked black linework stays sharp.
      let need = lumaRange.lowerBound - y
      let room = max(1, 255 - y)
      let r = c.r + ((255 - c.r) * need + room - 1) / room
      let g = c.g + ((255 - c.g) * need + room - 1) / room
      let b = c.b + ((255 - c.b) * need + room - 1) / room
      return pack(r: r, g: g, b: b)
    } else {
      // Pull blown-out highlights down so white highlights and cotton paper still contrast.
      let denom = max(1, y)
      let r = c.r * lumaRange.upperBound / denom
      let g = c.g * lumaRange.upperBound / denom
      let b = c.b * lumaRange.upperBound / denom
      return pack(r: r, g: g, b: b)
    }
  }

  /// Pure integer Hue (`0...359`), Saturation (`0...100`), Lightness (`0...100`) converter,
  /// immediately clamped through `TintGamut.clamp(_:)`.
  public static func clampedRGB(hueDegrees: Int, saturationPercent: Int, lightnessPercent: Int)
    -> Int
  {
    let h = ((hueDegrees % 360) + 360) % 360
    let s = max(0, min(100, saturationPercent))
    let l = max(0, min(100, lightnessPercent))

    // Integer HSL -> RGB in fixed-point scale 10_000.
    let abs2LMinus1 = abs(2 * l - 100)  // 0...100
    let c = (100 - abs2LMinus1) * s  // 0...10_000
    let hMod120 = h % 120
    let x = c * (60 - abs(hMod120 - 60)) / 60  // 0...10_000
    let m = l * 100 - c / 2  // 0...10_000

    let (rp, gp, bp): (Int, Int, Int) =
      switch h {
      case 0..<60: (c, x, 0)
      case 60..<120: (x, c, 0)
      case 120..<180: (0, c, x)
      case 180..<240: (0, x, c)
      case 240..<300: (x, 0, c)
      default: (c, 0, x)
      }

    let r = ((rp + m) * 255 + 5000) / 10000
    let g = ((gp + m) * 255 + 5000) / 10000
    let b = ((bp + m) * 255 + 5000) / 10000
    return clamp(pack(r: r, g: g, b: b))
  }

  /// Extracts integer `(hueDegrees: 0...359, saturationPercent: 0...100, lightnessPercent: 0...100)`
  /// so the Custom Ink Mixer opens directly at the currently equipped color.
  public static func hsl(of rgb: Int) -> (hue: Int, saturation: Int, lightness: Int) {
    let c = channels(rgb)
    let hi = max(c.r, max(c.g, c.b))
    let lo = min(c.r, min(c.g, c.b))
    let delta = hi - lo
    let lightness = ((hi + lo) * 100 + 255) / 510

    guard delta > 0 else {
      return (0, 0, lightness)
    }

    let denom = 255 - abs(hi + lo - 255)
    let saturation = denom > 0 ? min(100, (delta * 100 + denom / 2) / denom) : 0

    let rawHue: Int
    if hi == c.r {
      rawHue = 60 * (c.g - c.b) / delta
    } else if hi == c.g {
      rawHue = 120 + 60 * (c.b - c.r) / delta
    } else {
      rawHue = 240 + 60 * (c.r - c.g) / delta
    }
    let hue = ((rawHue % 360) + 360) % 360
    return (hue, saturation, lightness)
  }

  /// Formats `0xRRGGBB` as uppercase `"#RRGGBB"`.
  public static func hexString(for rgb: Int) -> String {
    let clamped = rgb & 0xFF_FFFF
    let hexDigits = Array("0123456789ABCDEF")
    var chars: [Character] = ["#"]
    for shift in stride(from: 20, through: 0, by: -4) {
      chars.append(hexDigits[(clamped >> shift) & 0xF])
    }
    return String(chars)
  }
}

/// Curated editorial & surrealist ink pigment swatch for one-tap custom coloring on every slot.
public struct CandidateColorSwatch: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let rgb: Int
  public let isSurrealOutlier: Bool

  public init(id: String, displayName: String, rgb: Int, isSurrealOutlier: Bool = false) {
    self.id = id
    self.displayName = displayName
    self.rgb = rgb
    self.isSurrealOutlier = isSurrealOutlier
  }

  /// Full curated pigment strip (12 archival classics + 3 bold surrealist outliers).
  /// Every swatch is verified inside `TintGamut`.
  public static let curatedSwatches: [CandidateColorSwatch] = [
    // Archival Editorial Classics (always harmonize with Fine Cotton Broadsheet)
    CandidateColorSwatch(id: "vermilion", displayName: "Vermilion", rgb: 0xD93829),
    CandidateColorSwatch(id: "oxblood", displayName: "Oxblood", rgb: 0x993440),
    CandidateColorSwatch(id: "gold", displayName: "Marigold", rgb: 0xD49A2A),
    CandidateColorSwatch(id: "ochre", displayName: "Ochre Brass", rgb: 0xB58234),
    CandidateColorSwatch(id: "cobalt", displayName: "Cobalt", rgb: 0x2855C7),
    CandidateColorSwatch(id: "prussian", displayName: "Prussian Ink", rgb: 0x3A5B82),
    CandidateColorSwatch(id: "emerald", displayName: "Emerald", rgb: 0x2A7D52),
    CandidateColorSwatch(id: "verdigris", displayName: "Verdigris", rgb: 0x3D8F82),
    CandidateColorSwatch(id: "plum", displayName: "Royal Plum", rgb: 0x7A388C),
    CandidateColorSwatch(id: "rosewood", displayName: "Rosewood", rgb: 0xBC627D),
    CandidateColorSwatch(id: "ivory", displayName: "Parchment", rgb: 0xDCD2B6),
    CandidateColorSwatch(id: "slate", displayName: "Graphite", rgb: 0x5B626D),

    // Intentional Surrealist Outliers (wild yet ink-legible!)
    CandidateColorSwatch(
      id: "absinthe", displayName: "Absinthe", rgb: 0x96B82E, isSurrealOutlier: true
    ),
    CandidateColorSwatch(
      id: "cerise", displayName: "Shocking Cerise", rgb: 0xCF387A, isSurrealOutlier: true
    ),
    CandidateColorSwatch(
      id: "peacock", displayName: "Peacock", rgb: 0x1FA3A8, isSurrealOutlier: true
    ),
  ]

  public static func swatch(id: String) -> CandidateColorSwatch? {
    curatedSwatches.first { $0.id == id }
  }

  public static func swatch(rgb: Int) -> CandidateColorSwatch? {
    curatedSwatches.first { $0.rgb == rgb }
  }
}
