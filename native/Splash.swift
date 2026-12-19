import SwiftUI
import UIKit

/// 启动画面 (2.9, Telegram-style): just the logo, centred on the page colour. The static launch screen
/// (Info.plist UILaunchScreen: LaunchBackground + LaunchIcon) already looks exactly like this overlay, so the
/// hand-over is invisible; the overlay then lets the logo grow a little and fade while the first screen shows
/// through (Motion.smooth, ≈ 0.45 s). A tap skips the short hold, Reduce Motion cuts straight to the app.
/// The launch screen cannot follow an alternate App 图标 or the app's own theme (iOS draws it before any code
/// runs, from the system appearance), so both use the main 星轨 logo and the system light / dark page colour;
/// the fade then carries over to the app's theme.
/// Not shown with the 应用锁 on (the lock screen comes first) or for the CI launches; the update / merge alerts
/// wait until it is gone.
enum LaunchSplash {
  /// the logo's size on the launch screen (LaunchIcon is 128 pt)
  static let icon: CGFloat = 128
  /// read once at launch, straight from UserDefaults (same keys as AppLock and the CI launch arguments)
  static var wanted: Bool {
    let d = UserDefaults.standard
    return !d.bool(forKey: "atlas.lock") && d.string(forKey: "atlasRoute") == nil && d.object(forKey: "atlasTab") == nil
      && d.string(forKey: "atlasDemo") == nil && d.string(forKey: "atlasTheme") == nil
  }
}

struct LaunchSplashView: View {
  let done: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var leaving = false

  init(done: @escaping () -> Void) { self.done = done }

  /// the launch screen follows the system appearance, not the app's own theme (ThemeFX overrides the window),
  /// so the overlay starts on the same colour as LaunchBackground
  private var systemDark: Bool { UIScreen.main.traitCollection.userInterfaceStyle == .dark }

  var body: some View {
    let bg = systemDark ? Color.black : Color(red: 0.949, green: 0.949, blue: 0.969)
    ZStack {
      bg.opacity(leaving ? 0 : 1)
      Image(uiImage: UIImage(named: "LaunchIcon") ?? UIImage())
        .resizable().interpolation(.high)
        .frame(width: LaunchSplash.icon, height: LaunchSplash.icon)
        .scaleEffect(leaving ? 1.12 : 1)
        .opacity(leaving ? 0 : 1)
    }
    .ignoresSafeArea()
    .contentShape(Rectangle())
    .onTapGesture { finish() }
    .onAppear {
      if reduceMotion { done(); return }
      // a short hold so the first screen has drawn underneath, then out
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { finish() }
    }
  }

  private func finish() {
    if leaving { return }
    withAnimation(Motion.smooth) { leaving = true }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { done() }
  }
}
