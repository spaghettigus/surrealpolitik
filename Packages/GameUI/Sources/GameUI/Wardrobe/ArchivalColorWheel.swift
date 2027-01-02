import GameCore
import SwiftUI

/// Tactile circular Archival Ink Hue Wheel clamped strictly inside `TintGamut`.
/// Zero raw `Color(red:...)` literals — every stop resolves through `theme.palette.color(forRGB:)`.
struct ArchivalColorWheel: View {
  @Binding var hueDegrees: Double
  @Binding var radiusPercent: Double
  let tonePercent: Double
  let liveRGB: Int
  let diameter: CGFloat
  let slotName: String
  let onChanged: () -> Void
  var onEditingEnded: (() -> Void)? = nil

  @Environment(\.surrealpolitikTheme) private var theme

  private var wheelStops: [Color] {
    stride(from: 0, through: 360, by: 30).map { deg in
      let rgb = TintGamut.clampedWheelRGB(
        angleDegrees: deg % 360,
        radiusPercent: 86,
        tonePercent: Int(tonePercent.rounded())
      )
      return theme.palette.color(forRGB: rgb)
    }
  }

  var body: some View {
    let radius = diameter / 2
    let innerRatio: CGFloat = 0.36
    let innerDiameter = diameter * innerRatio
    let clampedNorm = CGFloat(max(0, min(100, radiusPercent))) / 100
    let trackRadius = (radius * innerRatio) + clampedNorm * (radius * (1 - innerRatio) - 6)
    let angleRad = hueDegrees * .pi / 180
    let knobX = radius + cos(angleRad) * trackRadius
    let knobY = radius + sin(angleRad) * trackRadius

    ZStack {
      Circle()
        .fill(
          AngularGradient(
            colors: wheelStops,
            center: .center
          )
        )
        .overlay {
          RadialGradient(
            colors: [
              theme.palette.vellumElevated.opacity(0.45),
              Color.clear,
            ],
            center: .center,
            startRadius: innerDiameter * 0.42,
            endRadius: radius
          )
          .clipShape(Circle())
        }
        .overlay(
          Circle()
            .stroke(theme.palette.inkPrimary, lineWidth: 1.6)
        )

      Circle()
        .fill(theme.palette.color(forRGB: liveRGB))
        .frame(width: innerDiameter, height: innerDiameter)
        .overlay(
          Circle()
            .stroke(theme.palette.inkPrimary, lineWidth: 1.5)
        )

      Circle()
        .fill(theme.palette.vellumElevated)
        .frame(width: 14, height: 14)
        .overlay(
          Circle()
            .stroke(theme.palette.inkPrimary, lineWidth: 2)
        )
        .position(x: knobX, y: knobY)
    }
    .frame(width: diameter, height: diameter)
    .contentShape(Circle())
    .gesture(
      DragGesture(minimumDistance: 0)
        .onChanged { value in
          let dx = value.location.x - radius
          let dy = value.location.y - radius
          var deg = atan2(dy, dx) * 180 / .pi
          if deg < 0 { deg += 360 }
          let dist = hypot(dx, dy)
          let innerR = radius * innerRatio
          let span = max(1, radius - innerR)
          let pct = max(8, min(100, Double((dist - innerR) / span) * 100))
          hueDegrees = deg.rounded()
          radiusPercent = pct.rounded()
          onChanged()
        }
        .onEnded { _ in
          onEditingEnded?()
        }
    )
    .accessibilityElement(children: .ignore)
    .accessibilityIdentifier("customizer.mixer.hueWheel")
    .accessibilityLabel("\(slotName) base ink color wheel")
    .accessibilityValue(
      "\(Int(hueDegrees.rounded())) degrees, \(TintGamut.hexString(for: liveRGB))"
    )
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment:
        hueDegrees = Double((Int(hueDegrees.rounded()) + 20) % 360)
        onChanged()
        onEditingEnded?()
      case .decrement:
        hueDegrees = Double((Int(hueDegrees.rounded()) + 340) % 360)
        onChanged()
        onEditingEnded?()
      @unknown default:
        break
      }
    }
  }
}
