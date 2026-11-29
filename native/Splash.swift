import SwiftUI
import UIKit

/// 启动画面「星图点亮」: the static launch screen (Info.plist UILaunchScreen: LaunchIcon on LaunchBackground)
/// hands over to this overlay at the same size and place; thin constellation lines and small stars draw
/// outward from the icon while it settles (0.92 → 1, soft glow), then everything fades into the first
/// screen. ≤ 1.2 s, a tap skips it, Reduce Motion skips the animation. Not shown with the 应用锁 on
/// (the lock screen comes first) or for the CI launches; the update / merge alerts wait until it is gone.
enum LaunchSplash {
  /// the icon's size on the launch screen (LaunchIcon is 128 pt)
  static let icon: CGFloat = 128
  /// read once at launch, straight from UserDefaults (same keys as AppLock and the CI launch arguments)
  static var wanted: Bool {
    let d = UserDefaults.standard
    return !d.bool(forKey: "atlas.lock") && d.string(forKey: "atlasRoute") == nil && d.object(forKey: "atlasTab") == nil
      && d.string(forKey: "atlasDemo") == nil && d.string(forKey: "atlasTheme") == nil
  }
  /// constellation chains, in icon sizes from the centre; each starts just outside the icon (same as Splash.kt)
  static let chains: [[CGPoint]] = [
    [CGPoint(x: 0.62, y: -0.55), CGPoint(x: 1.0, y: -0.95), CGPoint(x: 0.9, y: -1.45)],
    [CGPoint(x: -0.62, y: 0.58), CGPoint(x: -1.05, y: 0.95), CGPoint(x: -0.92, y: 1.5)],
    [CGPoint(x: -0.6, y: -0.62), CGPoint(x: -1.1, y: -0.85)],
    [CGPoint(x: 0.6, y: 0.62), CGPoint(x: 1.15, y: 0.55), CGPoint(x: 1.05, y: 1.15)],
  ]
  /// a few loose stars that just fade in
  static let loose: [CGPoint] = [CGPoint(x: 0.25, y: -1.25), CGPoint(x: -0.3, y: 1.2), CGPoint(x: 1.25, y: -0.2), CGPoint(x: -1.25, y: 0.2)]

  /// how far chain k has drawn at time t (0…1)
  static func chainProgress(_ k: Int, _ t: CGFloat) -> CGFloat { min(max((t - CGFloat(k) * 0.07) / 0.75, 0), 1) }
}

/// the lines, drawn up to t (animatable, so SwiftUI interpolates t)
private struct ConstellationLines: Shape {
  var t: CGFloat
  var animatableData: CGFloat { get { t } set { t = newValue } }
  func path(in rect: CGRect) -> Path {
    let c = CGPoint(x: rect.midX, y: rect.midY), u = LaunchSplash.icon
    func at(_ p: CGPoint) -> CGPoint { CGPoint(x: c.x + p.x * u, y: c.y + p.y * u) }
    var path = Path()
    for (k, pts) in LaunchSplash.chains.enumerated() {
      let q = LaunchSplash.chainProgress(k, t)
      if q <= 0 || pts.count < 2 { continue }
      let segs = pts.count - 1
      for j in 0..<segs {
        let s = min(max(q * CGFloat(segs) - CGFloat(j), 0), 1)
        if s <= 0 { break }
        let a = at(pts[j]), b = at(pts[j + 1])
        path.move(to: a)
        path.addLine(to: CGPoint(x: a.x + (b.x - a.x) * s, y: a.y + (b.y - a.y) * s))
      }
    }
    return path
  }
}

/// the stars on the chains (and the loose ones), each growing in when its line reaches it
private struct ConstellationDots: Shape {
  var t: CGFloat
  var radius: CGFloat
  var animatableData: CGFloat { get { t } set { t = newValue } }
  func path(in rect: CGRect) -> Path {
    let c = CGPoint(x: rect.midX, y: rect.midY), u = LaunchSplash.icon
    var path = Path()
    func dot(_ p: CGPoint, _ r: CGFloat) {
      guard r > 0.05 else { return }
      let x = c.x + p.x * u, y = c.y + p.y * u
      path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    for (k, pts) in LaunchSplash.chains.enumerated() {
      let q = LaunchSplash.chainProgress(k, t), segs = max(pts.count - 1, 1)
      for (j, p) in pts.enumerated() {
        let on = min(max((q - CGFloat(j) / CGFloat(segs) * 0.92) / 0.15, 0), 1)
        if q > 0 { dot(p, radius * on) }
      }
    }
    for (k, p) in LaunchSplash.loose.enumerated() {
      let on = min(max((t - 0.35 - CGFloat(k) * 0.08) / 0.3, 0), 1)
      dot(p, radius * 0.7 * on)
    }
    return path
  }
}

struct LaunchSplashView: View {
  let done: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var t: CGFloat = 0
  @State private var fade: Double = 1
  @State private var finishing = false

  init(done: @escaping () -> Void) { self.done = done }

  /// the launch screen follows the system appearance, not the app's own theme (ThemeFX overrides the window)
  private var systemDark: Bool { UIScreen.main.traitCollection.userInterfaceStyle == .dark }

  var body: some View {
    let dark = systemDark
    let bg = dark ? Color.black : Color(red: 0.949, green: 0.949, blue: 0.969)
    let ink = dark ? Color.white.opacity(0.55) : Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.42)
    let stars = LinearGradient(colors: [Color(red: 1, green: 0.42, blue: 0.48), Color(red: 1, green: 0.6, blue: 0.24), Color(red: 0.29, green: 0.36, blue: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
    let s = 0.92 + 0.08 * t
    GeometryReader { g in
      ZStack {
        bg
        Circle()
          .fill(RadialGradient(colors: [Color(red: 1, green: 0.54, blue: 0.36).opacity(0.30), Color(red: 0.35, green: 0.42, blue: 1).opacity(0.12), .clear],
                               center: .center, startRadius: 0, endRadius: LaunchSplash.icon * 1.15))
          .frame(width: LaunchSplash.icon * 2.3, height: LaunchSplash.icon * 2.3)
          .opacity(Double(t))
        ConstellationLines(t: t).stroke(ink, style: StrokeStyle(lineWidth: 1, lineCap: .round))
        ConstellationDots(t: t, radius: 5.2).fill(stars).opacity(0.35)
        ConstellationDots(t: t, radius: 2.4).fill(dark ? AnyShapeStyle(Color.white) : AnyShapeStyle(stars))
        Image(uiImage: UIImage(named: "LaunchIcon") ?? UIImage(named: "AppIcon60x60") ?? UIImage())
          .resizable().interpolation(.high)
          .frame(width: LaunchSplash.icon, height: LaunchSplash.icon)
          .scaleEffect(s)
      }
      .frame(width: g.size.width, height: g.size.height)
    }
    .ignoresSafeArea()
    .opacity(fade)
    .contentShape(Rectangle())
    .onTapGesture { finish(0.18) }
    .onAppear {
      if reduceMotion { done(); return }
      withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.8)) { t = 1 }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { finish(0.3) }
    }
  }

  private func finish(_ d: Double) {
    if finishing { return }
    finishing = true
    withAnimation(.easeOut(duration: d)) { fade = 0 }
    DispatchQueue.main.asyncAfter(deadline: .now() + d) { done() }
  }
}
