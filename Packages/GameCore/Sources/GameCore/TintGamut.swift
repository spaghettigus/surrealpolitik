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

  /// Derives a rich, hand-painted archival shadow/shading tint that harmonizes automatically with
  /// `baseRGB` (shifts warm hues slightly deeper toward umber/plum and cool hues deeper toward
  /// indigo/slate while staying strictly inside `TintGamut`).
  public static func harmonizedShadingRGB(forBaseRGB baseRGB: Int) -> Int {
    let (h, s, l) = hsl(of: clamp(baseRGB))
    let hueShift = (h < 180) ? 14 : -14
    let shadeHue = ((h + hueShift) % 360 + 360) % 360
    let shadeSat = min(92, max(24, s + 10))
    let shadeLight = max(24, min(52, l - 16))
    return clampedRGB(
      hueDegrees: shadeHue,
      saturationPercent: shadeSat,
      lightnessPercent: shadeLight
    )
  }

  /// Pure-integer Option A Color Wheel helper: converts polar wheel coordinates
  /// (`angleDegrees: 0...359`, `radiusPercent: 0...100`) + `tonePercent` (`28...76`)
  /// into a gamut-safe archival ink RGB.
  public static func clampedWheelRGB(
    angleDegrees: Int,
    radiusPercent: Int,
    tonePercent: Int
  ) -> Int {
    let clampedRadius = max(0, min(100, radiusPercent))
    let saturation = 16 + (clampedRadius * 76) / 100
    let lightness = max(28, min(76, tonePercent))
    return clampedRGB(
      hueDegrees: angleDegrees,
      saturationPercent: saturation,
      lightnessPercent: lightness
    )
  }

  // MARK: - Pure-Integer WCAG 2.1 AAA Curtain Gamut (>= 7.0:1 Contrast)

  /// Crisp light archival ivory text placed over rich dark velvet curtains (`L = 0.948576`).
  public static let curtainLightInkRGB: Int = 0xFCF9F2

  /// Crisp deep charcoal ink placed over luminous light archival drapes (`L = 0.006188`).
  public static let curtainDarkInkRGB: Int = 0x141210

  /// Allowed dark-velvet relative luminance band (`0...1_000_000`):
  /// - Floor `12_000` preserves black hand-inked drape folds.
  /// - Ceiling `92_000` guarantees `>= 7.03:1` WCAG AAA against `curtainLightInkRGB`.
  public static let curtainDarkLuminanceRange: ClosedRange<Int> = 12_000...92_000

  /// Allowed light-archival relative luminance band (`0...1_000_000`):
  /// - Floor `355_000` guarantees `>= 7.21:1` WCAG AAA against `curtainDarkInkRGB`.
  /// - Ceiling `850_000` preserves cotton paper highlights and brass trim separation.
  public static let curtainLightLuminanceRange: ClosedRange<Int> = 355_000...850_000

  /// Precomputed sRGB-to-linear transfer lookup table scaled by `1_000_000` (exact WCAG 2.1).
  /// Keeps `GameCore` 100% integer with zero floating-point drift across macOS and Linux.
  private static let sRGBLinearMicro: [Int] = [
    0, 304, 607, 911, 1214, 1518, 1821, 2125,
    2428, 2732, 3035, 3347, 3677, 4025, 4391, 4777,
    5182, 5605, 6049, 6512, 6995, 7499, 8023, 8568,
    9134, 9721, 10330, 10960, 11612, 12286, 12983, 13702,
    14444, 15209, 15996, 16807, 17642, 18500, 19382, 20289,
    21219, 22174, 23153, 24158, 25187, 26241, 27321, 28426,
    29557, 30713, 31896, 33105, 34340, 35601, 36889, 38204,
    39546, 40915, 42311, 43735, 45186, 46665, 48172, 49707,
    51269, 52861, 54480, 56128, 57805, 59511, 61246, 63010,
    64803, 66626, 68478, 70360, 72272, 74214, 76185, 78187,
    80220, 82283, 84376, 86500, 88656, 90842, 93059, 95307,
    97587, 99899, 102242, 104616, 107023, 109462, 111932, 114435,
    116971, 119538, 122139, 124772, 127438, 130136, 132868, 135633,
    138432, 141263, 144128, 147027, 149960, 152926, 155926, 158961,
    162029, 165132, 168269, 171441, 174647, 177888, 181164, 184475,
    187821, 191202, 194618, 198069, 201556, 205079, 208637, 212231,
    215861, 219526, 223228, 226966, 230740, 234551, 238398, 242281,
    246201, 250158, 254152, 258183, 262251, 266356, 270498, 274677,
    278894, 283149, 287441, 291771, 296138, 300544, 304987, 309469,
    313989, 318547, 323143, 327778, 332452, 337164, 341914, 346704,
    351533, 356400, 361307, 366253, 371238, 376262, 381326, 386429,
    391572, 396755, 401978, 407240, 412543, 417885, 423268, 428690,
    434154, 439657, 445201, 450786, 456411, 462077, 467784, 473531,
    479320, 485150, 491021, 496933, 502886, 508881, 514918, 520996,
    527115, 533276, 539479, 545724, 552011, 558340, 564712, 571125,
    577580, 584078, 590619, 597202, 603827, 610496, 617207, 623960,
    630757, 637597, 644480, 651406, 658375, 665387, 672443, 679542,
    686685, 693872, 701102, 708376, 715694, 723055, 730461, 737910,
    745404, 752942, 760525, 768151, 775822, 783538, 791298, 799103,
    806952, 814847, 822786, 830770, 838799, 846873, 854993, 863157,
    871367, 879622, 887923, 896269, 904661, 913099, 921582, 930111,
    938686, 947307, 955973, 964686, 973445, 982251, 991102, 1_000_000,
  ]

  /// Exact WCAG 2.1 sRGB relative luminance scaled by `1_000_000` (`0...1_000_000`).
  public static func relativeLuminanceMicro(of rgb: Int) -> Int {
    let c = channels(rgb)
    let rLin = sRGBLinearMicro[c.r]
    let gLin = sRGBLinearMicro[c.g]
    let bLin = sRGBLinearMicro[c.b]
    return (2126 * rLin + 7152 * gLin + 722 * bLin + 5000) / 10000
  }

  /// Conservative floor WCAG 2.1 contrast ratio scaled by `1_000` (`7_000` = `7.000:1` AAA).
  public static func wcagContrastMilli(fg: Int, bg: Int) -> Int {
    let l1 = relativeLuminanceMicro(of: fg)
    let l2 = relativeLuminanceMicro(of: bg)
    let hi = max(l1, l2) + 50_000
    let lo = min(l1, l2) + 50_000
    return (hi * 1000) / lo
  }

  /// Returns `true` when `curtainRGB` sits in the dark velvet band and should carry light ivory ink.
  public static func curtainUsesLightInk(for rgb: Int) -> Bool {
    relativeLuminanceMicro(of: rgb) <= 215_000
  }

  /// Returns the paired WCAG AAA text ink (`0xFCF9F2` ivory or `0x141210` espresso) for `curtainRGB`.
  public static func curtainContrastingInkRGB(for rgb: Int) -> Int {
    curtainUsesLightInk(for: rgb) ? curtainLightInkRGB : curtainDarkInkRGB
  }

  /// Returns `true` iff `rgb` is a valid 24-bit custom curtain color guaranteeing WCAG AAA
  /// (`>= 7.0:1`) contrast against its paired light or dark text ink without neon clipping.
  public static func isAllowedCurtainRGB(_ rgb: Int) -> Bool {
    guard (0...0xFF_FFFF).contains(rgb) else { return false }
    let c = channels(rgb)
    let lum = relativeLuminanceMicro(of: rgb)
    let chroma = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b))
    let inDarkBand = curtainDarkLuminanceRange.contains(lum) && chroma <= 195
    let inLightBand = curtainLightLuminanceRange.contains(lum) && chroma <= 165
    guard inDarkBand || inLightBand else { return false }
    return wcagContrastMilli(fg: curtainContrastingInkRGB(for: rgb), bg: rgb) >= 7_000
  }

  /// Deterministically clamps any 24-bit RGB into the bimodal WCAG AAA curtain gamut, preserving
  /// hue while snapping mid-tones smoothly into either Rich Dark Velvet (`>= 7.03:1` with ivory)
  /// or Luminous Archival Drape (`>= 7.21:1` with charcoal). Already-valid inputs return unchanged.
  public static func clampCurtainRGB(_ rgb: Int) -> Int {
    var value = rgb & 0xFF_FFFF
    if isAllowedCurtainRGB(value) { return value }

    let initialLum = relativeLuminanceMicro(of: value)
    let targetDark = initialLum <= 215_000

    // Step 1: enforce chroma cap toward perceptual gray first
    let maxChroma = targetDark ? 195 : 165
    let c0 = channels(value)
    let hi0 = max(c0.r, max(c0.g, c0.b))
    let lo0 = min(c0.r, min(c0.g, c0.b))
    let chroma0 = hi0 - lo0
    if chroma0 > maxChroma {
      let y = luma(r: c0.r, g: c0.g, b: c0.b)
      let r = y + (c0.r - y) * maxChroma / chroma0
      let g = y + (c0.g - y) * maxChroma / chroma0
      let b = y + (c0.b - y) * maxChroma / chroma0
      value = pack(r: r, g: g, b: b)
    }

    if isAllowedCurtainRGB(value) { return value }

    // Step 2: monotonic binary search along the hue ray toward black (darker) or ivory (lighter)
    let base = channels(value)
    let currentLum = relativeLuminanceMicro(of: value)
    if targetDark {
      if currentLum < curtainDarkLuminanceRange.lowerBound {
        // Lift near-black slightly toward warm parchment so curtain ink folds stay visible
        var lo = 0
        var hi = 256
        while lo < hi {
          let mid = (lo + hi) / 2
          let cand = blendToward(base, target: (240, 234, 220), weight256: mid)
          if relativeLuminanceMicro(of: cand) < curtainDarkLuminanceRange.lowerBound {
            lo = mid + 1
          } else {
            hi = mid
          }
        }
        value = blendToward(base, target: (240, 234, 220), weight256: lo)
      } else if currentLum > curtainDarkLuminanceRange.upperBound {
        // Scale down smoothly toward deep black until strictly inside the dark AAA ceiling
        var lo = 0
        var hi = 256
        while lo < hi {
          let mid = (lo + hi + 1) / 2
          let cand = pack(
            r: (base.r * mid) / 256,
            g: (base.g * mid) / 256,
            b: (base.b * mid) / 256
          )
          if relativeLuminanceMicro(of: cand) <= curtainDarkLuminanceRange.upperBound {
            lo = mid
          } else {
            hi = mid - 1
          }
        }
        value = pack(
          r: (base.r * lo) / 256,
          g: (base.g * lo) / 256,
          b: (base.b * lo) / 256
        )
      }
    } else {
      if currentLum < curtainLightLuminanceRange.lowerBound {
        // Lift smoothly toward warm linen white until strictly inside the light AAA floor
        var lo = 0
        var hi = 256
        while lo < hi {
          let mid = (lo + hi) / 2
          let cand = blendToward(base, target: (246, 242, 232), weight256: mid)
          if relativeLuminanceMicro(of: cand) < curtainLightLuminanceRange.lowerBound {
            lo = mid + 1
          } else {
            hi = mid
          }
        }
        value = blendToward(base, target: (246, 242, 232), weight256: lo)
      } else if currentLum > curtainLightLuminanceRange.upperBound {
        // Tone down overly bright white slightly so cotton highlights retain depth
        var lo = 0
        var hi = 256
        while lo < hi {
          let mid = (lo + hi + 1) / 2
          let cand = pack(
            r: (base.r * mid) / 256,
            g: (base.g * mid) / 256,
            b: (base.b * mid) / 256
          )
          if relativeLuminanceMicro(of: cand) <= curtainLightLuminanceRange.upperBound {
            lo = mid
          } else {
            hi = mid - 1
          }
        }
        value = pack(
          r: (base.r * lo) / 256,
          g: (base.g * lo) / 256,
          b: (base.b * lo) / 256
        )
      }
    }

    if isAllowedCurtainRGB(value) { return value }
    // Deterministic AAA fallback preserving band polarity
    return targetDark ? 0x24314A : 0xD8C7A0
  }

  /// Pure-integer HSL (`0...359`, `0...100`, `0...100`) converter immediately clamped to the
  /// WCAG AAA (`>= 7.0:1`) custom curtain gamut.
  public static func clampedCurtainRGB(
    hueDegrees: Int,
    saturationPercent: Int,
    lightnessPercent: Int
  ) -> Int {
    let h = ((hueDegrees % 360) + 360) % 360
    let s = max(0, min(100, saturationPercent))
    let l = max(0, min(100, lightnessPercent))

    let abs2LMinus1 = abs(2 * l - 100)
    let c = (100 - abs2LMinus1) * s
    let hMod120 = h % 120
    let x = c * (60 - abs(hMod120 - 60)) / 60
    let m = l * 100 - c / 2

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
    return clampCurtainRGB(pack(r: r, g: g, b: b))
  }

  private static func blendToward(
    _ base: (r: Int, g: Int, b: Int),
    target: (r: Int, g: Int, b: Int),
    weight256 w: Int
  ) -> Int {
    let inv = 256 - w
    let r = (base.r * inv + target.r * w + 128) / 256
    let g = (base.g * inv + target.g * w + 128) / 256
    let b = (base.b * inv + target.b * w + 128) / 256
    return pack(r: r, g: g, b: b)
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

  /// Curated theatrical curtain dye swatches (7 rich dark velvets + 5 luminous archival drapes).
  /// Every swatch is guaranteed WCAG AAA (`>= 7.0:1`, actually `9.1:1...12.6:1`) with its paired ink.
  public static let curatedCurtainSwatches: [CandidateColorSwatch] = [
    CandidateColorSwatch(id: "opera_crimson", displayName: "Opera Crimson", rgb: 0x6A1624),
    CandidateColorSwatch(id: "speakeasy_emerald", displayName: "Speakeasy Emerald", rgb: 0x104A38),
    CandidateColorSwatch(id: "midnight_cobalt", displayName: "Midnight Cobalt", rgb: 0x182E6B),
    CandidateColorSwatch(id: "royal_aubergine", displayName: "Royal Aubergine", rgb: 0x481B5C),
    CandidateColorSwatch(id: "espresso_mahogany", displayName: "Mahogany Velvet", rgb: 0x4A2618),
    CandidateColorSwatch(
      id: "peacock_velvet", displayName: "Peacock Velvet", rgb: 0x0E4652, isSurrealOutlier: true
    ),
    CandidateColorSwatch(id: "slate_indigo", displayName: "Slate Indigo", rgb: 0x24314A),
    CandidateColorSwatch(id: "antique_parchment", displayName: "Antique Parchment", rgb: 0xD8C7A0),
    CandidateColorSwatch(
      id: "rose_champagne", displayName: "Rose Champagne", rgb: 0xE2AAB6, isSurrealOutlier: true
    ),
    CandidateColorSwatch(id: "sage_linen", displayName: "Sage Linen", rgb: 0x9EC2A6),
    CandidateColorSwatch(id: "powder_periwinkle", displayName: "Periwinkle Silk", rgb: 0x9EB6E2),
    CandidateColorSwatch(
      id: "marigold_silk", displayName: "Marigold Silk", rgb: 0xE0C16A, isSurrealOutlier: true
    ),
  ]

  public static func curtainSwatch(id: String) -> CandidateColorSwatch? {
    curatedCurtainSwatches.first { $0.id == id }
  }

  public static func curtainSwatch(rgb: Int) -> CandidateColorSwatch? {
    curatedCurtainSwatches.first { $0.rgb == rgb }
  }

  public static func swatch(id: String) -> CandidateColorSwatch? {
    curatedSwatches.first { $0.id == id }
  }

  public static func swatch(rgb: Int) -> CandidateColorSwatch? {
    curatedSwatches.first { $0.rgb == rgb }
  }
}
