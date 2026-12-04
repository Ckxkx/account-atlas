import SwiftUI
import UIKit
import CryptoKit
import ImageIO

// 卡片背景 (docs/card-backgrounds.md): a wallet card can wear a picture instead of its colour.
// identity.bg = an official picture shipped in the bundle (backgrounds/<id>.jpg, copied there by ios.yml);
// identity.pic = the user's own picture by content id, kept in Application Support/pics/<id>.jpg.
// Only the big wallet card face shows the picture. Everything outside it that is derived from the card colour (glow,
// shadows, chips, ticks, small cards, map threads, the form tint) follows the cover: cardTint(_:) (2.8).

struct OfficialBackground: Identifiable, Hashable {
  let id: String     // never reused: synced data keeps pointing at it
  let name: String
  var url: URL { Bundle.main.bundleURL.appendingPathComponent("backgrounds/\(id).jpg") }
}

enum OfficialBackgrounds {
  /// same ids, order and names as BGS in app.js and Backgrounds.kt. Empty: no official pictures are shipped,
  /// users pick their own. Ids b1–b3 are retired, never reuse them.
  static let all: [OfficialBackground] = []
  static func find(_ id: String?) -> OfficialBackground? { id.flatMap { i in all.first { $0.id == i } } }
}

/// The own-picture store and the decoded-image cache for every card face.
@MainActor
@Observable
final class CardPics {
  static let shared = CardPics()
  /// bumped when a picture arrives (picked, or downloaded by sync): cards that read it draw again
  private(set) var rev = 0
  @ObservationIgnored private var cache: [String: UIImage] = [:]
  @ObservationIgnored private var missing: Set<String> = []
  /// 2.8: representative colour of each picture by "pic:<id>" / "bg:<id>", filled off the main thread (cardTint)
  private(set) var tints: [String: String] = [:]
  @ObservationIgnored private var tintAsked: Set<String> = []   // so a card with a picture from another device doesn't hit the disk every frame

  nonisolated static var dir: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("pics", isDirectory: true)
  }
  nonisolated static func file(_ id: String) -> URL { dir.appendingPathComponent(id + ".jpg") }
  /// ids are hex only; anything else (a hand-edited sync file) never becomes a path
  nonisolated static func validID(_ id: String) -> Bool { id.count == 32 && id.allSatisfy { $0.isHexDigit && !$0.isUppercase } }
  nonisolated static func exists(_ id: String) -> Bool { validID(id) && FileManager.default.fileExists(atPath: file(id).path) }

  /// what a card shows: its own picture if the file is on this device, else the official one this build knows, else nil (the colour)
  func image(for i: Identity) -> UIImage? {
    _ = rev
    if let p = i.pic, let im = own(p) { return im }
    if let b = OfficialBackgrounds.find(i.bg) { return load("bg:" + b.id, b.url) }
    return nil
  }
  func own(_ id: String) -> UIImage? {
    _ = rev
    guard CardPics.validID(id) else { return nil }
    return load(id, CardPics.file(id))
  }
  func official(_ b: OfficialBackground) -> UIImage? { load("bg:" + b.id, b.url) }
  private func load(_ key: String, _ url: URL) -> UIImage? {
    if let im = cache[key] { return im }
    if missing.contains(key) { return nil }
    // decoded now, once, so the coverflow never decodes a JPEG mid-swipe
    guard let im = UIImage(contentsOfFile: url.path)?.preparingForDisplay() ?? UIImage(contentsOfFile: url.path) else { missing.insert(key); return nil }
    cache[key] = im
    return im
  }

  /// The colour everything outside the card face uses: for a card wearing a picture (the one the face shows), the
  /// picture's representative colour; otherwise, and until it is computed, the card's own colour.
  func tint(for i: Identity) -> String {
    _ = rev
    let src: (String, URL)?
    if let p = i.pic, CardPics.validID(p), cache[p] != nil || (!missing.contains(p) && CardPics.exists(p)) { src = ("pic:" + p, CardPics.file(p)) }
    else if let b = OfficialBackgrounds.find(i.bg) { src = ("bg:" + b.id, b.url) }
    else { src = nil }
    guard let src else { return i.color }
    let (key, url) = src
    if let t = tints[key] { return t }
    if !tintAsked.contains(key) {
      tintAsked.insert(key)   // once: a picture that can't be read isn't decoded again every frame
      Task.detached(priority: .utility) {
        guard let t = CardPics.pictureTint(url) else { return }
        await MainActor.run { CardPics.shared.tints[key] = t }
      }
    }
    return i.color
  }

  /// One colour that stands for a picture (same recipe as pictureTint in app.js and Backgrounds.kt), from a 32×20
  /// downscale: neutral when under 30 % of the pixels are colourful, else the dominant hue; brightness kept in 0.42–0.82.
  nonisolated static func pictureTint(_ url: URL) -> String? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary) else { return nil }
    let w = 32, h = 20
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ok = px.withUnsafeMutableBytes { buf -> Bool in
      guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
      ctx.interpolationQuality = .medium
      ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    guard ok else { return nil }
    // 2.8.1: a mostly grey / black / white picture gets a neutral tint (a few red pixels used to pull a grey
    // photo to brown); otherwise the dominant hue (12 bins ± 1, weighted by saturation × brightness) is averaged
    var nr = 0.0, ng = 0.0, nb = 0.0, nn = 0.0
    var cols: [(Double, Double, Double, Int, Double)] = []
    var bins = [Double](repeating: 0, count: 12)
    for k in 0..<(w * h) {
      let r = Double(px[k * 4]) / 255, g = Double(px[k * 4 + 1]) / 255, b = Double(px[k * 4 + 2]) / 255
      let (hu, s, v) = rgbToHSV(r, g, b)
      if s >= 0.25 && v >= 0.2 { let bin = Int(hu / 30) % 12; cols.append((r, g, b, bin, s * v)); bins[bin] += s * v }
      else { nr += r; ng += g; nb += b; nn += 1 }
    }
    let hh: Double
    var ss: Double, vv: Double
    if Double(cols.count) < 0.3 * Double(w * h) {
      guard nn > 0 else { return nil }
      let hsv = rgbToHSV(nr / nn, ng / nn, nb / nn)
      hh = hsv.0; ss = min(hsv.1, 0.12); vv = hsv.2
    } else {
      var top = 0, best = -1.0
      for i in 0..<12 {
        let sc: Double = bins[(i + 11) % 12] + bins[i] + bins[(i + 1) % 12]
        if sc > best { best = sc; top = i }
      }
      var sr = 0.0, sg = 0.0, sb = 0.0, sw = 0.0
      for c in cols {
        let d = abs(c.3 - top)
        if min(d, 12 - d) > 1 { continue }
        let wt: Double = c.4
        sr += c.0 * wt; sg += c.1 * wt; sb += c.2 * wt; sw += wt
      }
      guard sw > 0 else { return nil }
      let hsv = rgbToHSV(sr / sw, sg / sw, sb / sw)
      hh = hsv.0; ss = min(0.85, hsv.1 * 1.25 + 0.05); vv = hsv.2
    }
    vv = min(0.82, max(0.42, vv))
    let (r, g, b) = hsvToRGB(hh, ss, vv)
    return String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
  }
  nonisolated static func rgbToHSV(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
    let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
    var h = 0.0
    if d > 0 {
      if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
      else if mx == g { h = (b - r) / d + 2 }
      else { h = (r - g) / d + 4 }
      h *= 60; if h < 0 { h += 360 }
    }
    return (h, mx > 0 ? d / mx : 0, mx)
  }
  nonisolated static func hsvToRGB(_ h: Double, _ s: Double, _ v: Double) -> (Double, Double, Double) {
    let c = v * s, x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1)), m = v - c
    let (r, g, b): (Double, Double, Double)
    switch h {
    case ..<60: (r, g, b) = (c, x, 0)
    case ..<120: (r, g, b) = (x, c, 0)
    case ..<180: (r, g, b) = (0, c, x)
    case ..<240: (r, g, b) = (0, x, c)
    case ..<300: (r, g, b) = (x, 0, c)
    default: (r, g, b) = (c, 0, x)
    }
    return (r + m, g + m, b + m)
  }

  /// stores processed JPEG bytes under their content id; nil when the disk refused them
  @discardableResult func store(_ jpeg: Data) -> String? {
    let id = CardPics.id(of: jpeg)
    do {
      try FileManager.default.createDirectory(at: CardPics.dir, withIntermediateDirectories: true)
      if !CardPics.exists(id) { try jpeg.write(to: CardPics.file(id), options: .atomic) }
    } catch { return nil }
    missing.remove(id); cache[id] = nil
    rev &+= 1
    return id
  }

  /// on launch: files no card references any more go (not at delete time, so 撤销 still brings the picture back)
  nonisolated static func prune(keep: Set<String>) {
    let fm = FileManager.default
    guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
    for n in names where n.hasSuffix(".jpg") && !keep.contains(String(n.dropLast(4))) { try? fm.removeItem(at: dir.appendingPathComponent(n)) }
  }

  nonisolated static func id(of jpeg: Data) -> String {
    SHA256.hash(data: jpeg).map { String(format: "%02x", $0) }.joined().prefix(32).lowercased()
  }

  /// any picture -> center-cropped to the card ratio (1.586:1), 1080 px wide, JPEG 0.82. Off the main thread.
  nonisolated static func process(_ data: Data) async -> Data? {
    await Task.detached(priority: .userInitiated) { () -> Data? in
      guard let src = UIImage(data: data) else { return nil }
      let w = src.size.width, h = src.size.height   // already in display orientation
      guard w > 0, h > 0 else { return nil }
      let R: CGFloat = 1.586, W: CGFloat = 1080, H = (W / R).rounded()
      var sw = w, sh = w / R
      if sh > h { sh = h; sw = h * R }
      let scale = W / sw
      let fmt = UIGraphicsImageRendererFormat()
      fmt.scale = 1; fmt.opaque = true
      let out = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { _ in
        src.draw(in: CGRect(x: -(w - sw) / 2 * scale, y: -(h - sh) / 2 * scale, width: w * scale, height: h * scale))
      }
      return out.jpegData(compressionQuality: 0.82)
    }.value
  }
}

/// the card colour for glows, shadows, chips, ticks, threads and small cards: follows the cover (2.8)
@MainActor func cardTint(_ i: Identity) -> String { CardPics.shared.tint(for: i) }

/// darkens the top and bottom of a picture card where its white text sits (same stops as styles.css .has-bg)
struct CardScrim: View {
  var body: some View {
    LinearGradient(stops: [
      .init(color: .black.opacity(0.38), location: 0), .init(color: .clear, location: 0.38),
      .init(color: .clear, location: 0.48), .init(color: .black.opacity(0.55), location: 1),
    ], startPoint: .top, endPoint: .bottom)
  }
}
