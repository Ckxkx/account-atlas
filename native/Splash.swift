import SwiftUI
import UIKit

/// 启动画面, two variants picked by the current App 图标:
/// - 星轨 (默认, 2.8) 「星轨划过」: three orbits tilted like the one on the 星轨 icon sweep around it, each a comet
///   head with a fading tail that leaves its small stars lit; the icon settles (0.92 → 1) with a soft cool glow.
/// - 经典 「星图点亮」: thin constellation lines and small stars draw outward from the icon while it settles
///   (soft glow), then everything fades into the first screen.
/// The static launch screen (Info.plist UILaunchScreen) is only LaunchBackground, no icon: it cannot follow an
/// alternate icon, so an icon there would flash the primary artwork for 经典 users. Both overlays fade the right icon
/// in (0.22 s) at the launch icon's size and place. ≤ 1.2 s, a tap skips it, Reduce Motion skips the animation.
/// Not shown with the 应用锁 on (the lock screen comes first) or for the CI launches; the update / merge alerts
/// wait until it is gone.
enum LaunchSplash {
  /// 星轨 is the current App 图标 unless 经典 (alternate icon AppIconClassic) was chosen in Settings.swift; the 2.7
  /// alternate AppIconStar is 星轨 too
  static var star: Bool { UIApplication.shared.alternateIconName != "AppIconClassic" }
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

  /// 星轨: orbits around the icon (icon sizes), tilted -30° like the orbit on the icon (same as Splash.kt)
  struct Orbit { let rx: CGFloat; let start: CGFloat; let stars: [CGFloat] }   // start / stars in degrees
  static let orbits: [Orbit] = [
    Orbit(rx: 0.80, start: 200, stars: [80, 170]),
    Orbit(rx: 1.10, start: 20, stars: [60, 140, 215]),
    Orbit(rx: 1.42, start: 120, stars: [100, 190]),
  ]
  static let orbitRatio: CGFloat = 0.36, orbitTilt: CGFloat = -30, sweep: CGFloat = 220, tail: CGFloat = 130
  /// how far orbit k has swept at time t (0…1), eased out like a comet slowing down
  static func orbitProgress(_ k: Int, _ t: CGFloat) -> CGFloat {
    let q = min(max((t - CGFloat(k) * 0.08) / 0.8, 0), 1)
    return 1 - (1 - q) * (1 - q)
  }
  /// a point on orbit o at angle a (degrees), around c, u points per icon size
  static func orbitPoint(_ o: Orbit, _ a: CGFloat, _ c: CGPoint, _ u: CGFloat) -> CGPoint {
    let r = a * .pi / 180, tl = orbitTilt * .pi / 180
    let x = cos(r) * o.rx * u, y = sin(r) * o.rx * orbitRatio * u
    return CGPoint(x: c.x + x * cos(tl) - y * sin(tl), y: c.y + x * sin(tl) + y * cos(tl))
  }
}

/// 星轨: the orbit trails (comet head + fading tail) and the stars they light, drawn at t (animatable)
private struct StarTrails: View, Animatable {
  var t: CGFloat
  let ink: Color
  let head: Color
  var animatableData: CGFloat { get { t } set { t = newValue } }
  var body: some View {
    Canvas { ctx, size in
      let c = CGPoint(x: size.width / 2, y: size.height / 2), u = LaunchSplash.icon
      for (k, o) in LaunchSplash.orbits.enumerated() {
        let q = LaunchSplash.orbitProgress(k, t)
        if q <= 0 { continue }
        let done = LaunchSplash.sweep * q, h = o.start + done
        let len = min(LaunchSplash.tail, done)
        let n = 32
        for i in 0..<n {
          let f0 = CGFloat(i) / CGFloat(n), f1 = CGFloat(i + 1) / CGFloat(n)
          var p = Path()
          p.move(to: LaunchSplash.orbitPoint(o, h - len * (1 - f0), c, u))
          p.addLine(to: LaunchSplash.orbitPoint(o, h - len * (1 - f1), c, u))
          ctx.stroke(p, with: .color(ink.opacity(Double(f1 * f1) * 0.9)), style: StrokeStyle(lineWidth: 0.6 + 1.0 * f1, lineCap: .round))
        }
        for a in o.stars where done >= a {
          let on = min((done - a) / 25, 1), r = 2.2 * on, pt = LaunchSplash.orbitPoint(o, o.start + a, c, u)
          ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r * 2.2, y: pt.y - r * 2.2, width: r * 4.4, height: r * 4.4)), with: .color(head.opacity(0.18)))
          ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)), with: .color(head))
        }
        let hp = LaunchSplash.orbitPoint(o, h, c, u), fadeHead = Double(1 - max(q - 0.85, 0) / 0.15 * 0.6)
        ctx.fill(Path(ellipseIn: CGRect(x: hp.x - 6, y: hp.y - 6, width: 12, height: 12)), with: .color(head.opacity(0.22 * fadeHead)))
        ctx.fill(Path(ellipseIn: CGRect(x: hp.x - 2.6, y: hp.y - 2.6, width: 5.2, height: 5.2)), with: .color(head.opacity(fadeHead)))
      }
      for (k, p) in LaunchSplash.loose.enumerated() {
        let on = min(max((t - 0.4 - CGFloat(k) * 0.08) / 0.3, 0), 1), r = 1.6 * on
        guard r > 0.05 else { continue }
        let x = c.x + p.x * u * 1.05, y = c.y + p.y * u * 1.05
        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ink.opacity(0.7)))
      }
    }
  }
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
  @State private var iconIn = false

  init(done: @escaping () -> Void) { self.done = done }

  /// the launch screen follows the system appearance, not the app's own theme (ThemeFX overrides the window)
  private var systemDark: Bool { UIScreen.main.traitCollection.userInterfaceStyle == .dark }

  var body: some View {
    let dark = systemDark, star = LaunchSplash.star
    let bg = dark ? Color.black : Color(red: 0.949, green: 0.949, blue: 0.969)
    let ink = dark ? Color.white.opacity(0.55) : Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.42)
    let stars = LinearGradient(colors: [Color(red: 1, green: 0.42, blue: 0.48), Color(red: 1, green: 0.6, blue: 0.24), Color(red: 0.29, green: 0.36, blue: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
    // 星轨 palette: the icon's black and white, with a faint cool glow
    let trail = dark ? Color.white.opacity(0.8) : Color(red: 0.11, green: 0.11, blue: 0.12).opacity(0.7)
    let glow = star
      ? [Color(red: 0.62, green: 0.70, blue: 1).opacity(dark ? 0.22 : 0.30), Color(red: 0.62, green: 0.70, blue: 1).opacity(0.08), .clear]
      : [Color(red: 1, green: 0.54, blue: 0.36).opacity(0.30), Color(red: 0.35, green: 0.42, blue: 1).opacity(0.12), .clear]
    let s = 0.92 + 0.08 * t
    GeometryReader { g in
      ZStack {
        bg
        Circle()
          .fill(RadialGradient(colors: glow, center: .center, startRadius: 0, endRadius: LaunchSplash.icon * 1.15))
          .frame(width: LaunchSplash.icon * 2.3, height: LaunchSplash.icon * 2.3)
          .opacity(Double(t))
        if star {
          StarTrails(t: t, ink: trail, head: dark ? .white : Color(red: 0.11, green: 0.11, blue: 0.12))
        } else {
          ConstellationLines(t: t).stroke(ink, style: StrokeStyle(lineWidth: 1, lineCap: .round))
          ConstellationDots(t: t, radius: 5.2).fill(stars).opacity(0.35)
          ConstellationDots(t: t, radius: 2.4).fill(dark ? AnyShapeStyle(Color.white) : AnyShapeStyle(stars))
        }
        Image(uiImage: UIImage(named: star ? "LaunchIcon" : "LaunchIconClassic") ?? UIImage(named: "LaunchIcon") ?? UIImage())
          .resizable().interpolation(.high)
          .frame(width: LaunchSplash.icon, height: LaunchSplash.icon)
          .scaleEffect(s)
          .opacity(iconIn ? 1 : 0)
      }
      .frame(width: g.size.width, height: g.size.height)
    }
    .ignoresSafeArea()
    .opacity(fade)
    .contentShape(Rectangle())
    .onTapGesture { finish(0.18) }
    .onAppear {
      if reduceMotion { done(); return }
      // the static launch screen has no icon (see LaunchSplash), so it fades in here at the launch icon's place
      withAnimation(.easeOut(duration: 0.22)) { iconIn = true }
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
