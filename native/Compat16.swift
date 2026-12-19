import SwiftUI
import UIKit

// iOS 16 build only (branch ios16, frozen). Stand-ins for the iOS 17 SwiftUI APIs the main code uses.

private struct OnChange2<V: Equatable>: ViewModifier {
  let value: V
  let initial: Bool
  let action: (V, V) -> Void
  @State private var old: V? = nil
  func body(content: Content) -> some View {
    content
      .onAppear { if old == nil { old = value; if initial { action(value, value) } } }
      .onChange(of: value) { new in let o = old ?? new; old = new; action(o, new) }
  }
}

extension View {
  func onChangeC<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some View {
    modifier(OnChange2(value: value, initial: initial, action: action))
  }
  func onChangeC<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
    modifier(OnChange2(value: value, initial: initial) { _, _ in action() })
  }
}

extension Animation {
  /// iOS 17's spring(duration:bounce:) in the iOS 13 response / damping terms
  static func springC(duration: Double = 0.5, bounce: Double = 0) -> Animation {
    .spring(response: duration, dampingFraction: max(0.1, 1 - bounce), blendDuration: 0)
  }
}

enum HapticWeight { case light, medium, heavy }
enum Haptic {
  case selection, success, warning, error
  case impact(weight: HapticWeight)
  @MainActor func play() {
    switch self {
    case .selection: UISelectionFeedbackGenerator().selectionChanged()
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
    case .impact(let w): UIImpactFeedbackGenerator(style: w == .light ? .light : w == .medium ? .medium : .heavy).impactOccurred()
    }
  }
}

extension View {
  /// iOS 17's sensoryFeedback(_:trigger:)
  func hapticC<T: Equatable>(_ h: Haptic, trigger: T) -> some View {
    onChange(of: trigger) { _ in h.play() }
  }
}

extension View {
  @ViewBuilder func presentationBackgroundClearC() -> some View {
    if #available(iOS 16.4, *) { presentationBackground(.clear) } else { self }
  }
  @ViewBuilder func presentationCornerRadiusC(_ r: CGFloat) -> some View {
    if #available(iOS 16.4, *) { presentationCornerRadius(r) } else { self }
  }
}

/// iOS 17's CASpringAnimation(perceptualDuration:bounce: 0): a critically damped spring of that response
func springAnimC(_ d: Double) -> CASpringAnimation {
  let a = CASpringAnimation()
  let w = 2 * Double.pi / d
  a.mass = 1; a.stiffness = w * w; a.damping = 2 * w; a.initialVelocity = 0
  return a
}
