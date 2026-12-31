// A feed of the main display, open only during a task. lib/mac-mcp.js looks at the screen many times for each action, and starting
// macOS's screencapture for each look takes 0.13 seconds. Here the newest picture is always at hand. It stays on this Mac: the AI still
// gets single pictures, as before. The idea comes from DeskDive (MIT or Apache License, see THIRD-PARTY.md); this code is our own.
//
//   screen FILE ORDERS     FILE always holds the newest look: a number, the time (seconds since the Mac started), 64 x 40 grey squares, and
//                   the number again, so that a reader can tell a half-written one. ORDERS is a named pipe. A line in it asks for a picture:
//                       take PATH WIDTH HEIGHT      (with tabs) PATH is then that picture as a JPEG, and PATH.look its look, written before it
//                       watch PATH X Y COLOUR       PATH is there the moment that this place (in pixels) has that colour, such as green;
//                                                   with "change", as soon as it looks different. A new one, or "watch" alone, ends the last
//                   WIDTH 0: in full size. It ends with the process that started it, and removes FILE.
//
// Windows that are hidden from screenshots, such as Offhand's own button, aren't in the feed either.
import AppKit
import ScreenCaptureKit

let W = 64, H = 40, SIZE = 8 + 8 + W * H + 8

/// The picture as 64 x 40 grey squares, from the top row down: the average of every second point in each. Drawing it that small would take
/// a third of a processor, thirty times a second; this takes a few percent.
func look(_ b: CVPixelBuffer) -> [UInt8] {
  CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
  var out = [UInt8](repeating: 0, count: W * H)
  guard let base = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: UInt8.self) else { return out }
  let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b)
  for y in 0..<H { for x in 0..<W {
    var sum = 0, n = 0, v = y * h / H; let to = (x + 1) * w / W
    while v < (y + 1) * h / H {
      var p = base + v * row + x * w / W * 4, u = x * w / W
      while u < to { sum += 18 * Int(p[0]) + 183 * Int(p[1]) + 55 * Int(p[2]); n += 256; p += 8; u += 2 }
      v += 2
    }
    out[y * W + x] = UInt8(min(255, sum / max(1, n)))
  } }
  return out
}

/// The name of a colour, as a person would say it.
func colourName(_ r: Int, _ g: Int, _ b: Int) -> String {
  let high = max(r, g, b), low = min(r, g, b), d = high - low
  if d < 30 || d * 100 < high * 18 { return high > 200 ? "white" : high < 60 ? "black" : "grey" }
  if high < 50 { return "black" }
  var hue = high == r ? 60 * Double(g - b) / Double(d) : high == g ? 120 + 60 * Double(b - r) / Double(d) : 240 + 60 * Double(r - g) / Double(d)
  if hue < 0 { hue += 360 }
  return hue < 15 || hue >= 340 ? "red" : hue < 42 ? "orange" : hue < 70 ? "yellow" : hue < 170 ? "green" : hue < 255 ? "blue" : hue < 295 ? "purple" : "pink"
}
/// 24 dots around a place. The pointer is on the place itself, and a word may be there too, so nearly half of them are enough.
func dots(_ b: CVPixelBuffer, _ x: Int, _ y: Int) -> [(Int, Int, Int)] {
  CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
  guard let base = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: UInt8.self) else { return [] }
  let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b)
  var out: [(Int, Int, Int)] = []
  for j in -2...2 { for i in -2...2 where i != 0 || j != 0 {
    let p = base + min(max(y + j * 12, 0), h - 1) * row + min(max(x + i * 20, 0), w - 1) * 4
    out.append((Int(p[2]), Int(p[1]), Int(p[0])))
  } }
  return out
}
struct Watch { let path: String, x: Int, y: Int, colour: String, before: [(Int, Int, Int)] }

final class Feed: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
  let queue = DispatchQueue(label: "offhand.screen"), file: UnsafeMutableRawPointer
  var watching: Watch?
  var number: UInt64 = 0, newest: CVPixelBuffer?, stream: SCStream?
  let colours = CGDisplayCopyColorSpace(CGMainDisplayID())

  init?(_ path: String) {
    let fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0o600)
    guard fd >= 0, ftruncate(fd, off_t(SIZE)) == 0, let p = mmap(nil, SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0), p != MAP_FAILED else { return nil }
    close(fd); file = p
  }

  func start() async throws {
    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard let display = all.displays.first(where: { $0.displayID == CGMainDisplayID() }), let mode = CGDisplayCopyDisplayMode(CGMainDisplayID()) else { exit(1) }
    let how = SCStreamConfiguration()
    how.width = mode.pixelWidth; how.height = mode.pixelHeight
    how.pixelFormat = kCVPixelFormatType_32BGRA   // in the colours of the display, as screencapture does it
    how.showsCursor = true; how.queueDepth = 4; how.minimumFrameInterval = CMTime(value: 1, timescale: 30)
    let s = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: how, delegate: self)
    try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
    try await s.startCapture(); stream = s
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) { exit(1) }   // you have ended it in the menu bar, or macOS has

  func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
    let about = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first
    guard let raw = about?[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else { return }
    if status == .idle, number > 0 { file.storeBytes(of: ProcessInfo.processInfo.systemUptime, toByteOffset: 8, as: Double.self); return }   // nothing has moved: still the newest
    guard status == .complete, let buffer = sample.imageBuffer else { return }
    newest = buffer; check(buffer); put(look(buffer))
  }
  func watch(_ p: [String]) {
    watching = nil
    guard p.count == 5, let x = Int(p[2]), let y = Int(p[3]), let newest else { return }
    watching = Watch(path: p[1], x: x, y: y, colour: p[4], before: dots(newest, x, y)); check(newest)
  }
  func check(_ b: CVPixelBuffer) {
    guard let w = watching else { return }
    let now = dots(b, w.x, w.y)
    let n = w.colour == "change" ? zip(w.before, now).filter { max(abs($0.0 - $1.0), abs($0.1 - $1.1), abs($0.2 - $1.2)) > 50 }.count
                                 : now.filter { colourName($0.0, $0.1, $0.2) == w.colour }.count
    if n >= 11 { watching = nil; close(open(w.path, O_WRONLY | O_CREAT, 0o600)) }
  }
  /// Lets `body` use the picture where it is, without copying 20 MB for each one. It must be done with it when it returns.
  func seen<T>(_ b: CVPixelBuffer, _ body: (CGImage) -> T?) -> T? {
    CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b)
    guard let base = CVPixelBufferGetBaseAddress(b), let from = CGDataProvider(dataInfo: nil, data: base, size: row * h, releaseData: { _, _, _ in }),
      let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: colours,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: from, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
    return body(image)
  }
  func put(_ squares: [UInt8]) {
    number += 1
    file.storeBytes(of: number, as: UInt64.self); OSMemoryBarrier()
    file.storeBytes(of: ProcessInfo.processInfo.systemUptime, toByteOffset: 8, as: Double.self)
    squares.withUnsafeBytes { (file + 16).copyMemory(from: $0.baseAddress!, byteCount: W * H) }
    OSMemoryBarrier(); (file + 16 + W * H).storeBytes(of: number, as: UInt64.self)
  }

  func take(_ path: String, _ w: Int, _ h: Int) {
    guard let newest, let data = seen(newest, { image -> NSMutableData? in
      var out = image
      if w > 0 {
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: self.colours, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high; c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let small = c.makeImage() else { return nil }
        out = small
      }
      let data = NSMutableData()
      guard let to = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
      CGImageDestinationAddImage(to, out, [kCGImageDestinationLossyCompressionQuality: w > 0 ? 0.7 : 0.8] as CFDictionary)
      return CGImageDestinationFinalize(to) ? data : nil
    }) else { return }
    try? Data(look(newest)).write(to: URL(fileURLWithPath: path + ".look"))
    if data.write(toFile: path + ".new", atomically: false) { rename(path + ".new", path) }   // it is there only once it is complete
  }
}

@main struct Main {
  static func main() async {
    umask(0o077); signal(SIGPIPE, SIG_IGN)
    let a = CommandLine.arguments
    // It never asks for the permission: without it, Offhand looks as before, and says itself what is missing.
    guard a.count == 3, CGPreflightScreenCaptureAccess(), let feed = Feed(a[1]) else { exit(1) }
    let parent = getppid()
    let end = { remove(a[1]); exit(0) } as @Sendable () -> Void
    signal(SIGTERM, SIG_IGN); let told = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .global()); told.setEventHandler(handler: end); told.resume()
    let pipe = open(a[2], O_RDWR)   // for writing too: so it never ends, whoever comes and goes at the other end
    guard pipe >= 0, let orders = fdopen(pipe, "r") else { exit(1) }
    Thread.detachNewThread {
      var line: UnsafeMutablePointer<CChar>?, size = 0
      while getline(&line, &size, orders) > 0 {
        let p = String(cString: line!).trimmingCharacters(in: .newlines).components(separatedBy: "\t")
        if p[0] == "watch" { feed.queue.async { feed.watch(p) } }
        if p.count == 4, p[0] == "take", let w = Int(p[2]), let h = Int(p[3]) { feed.queue.async { feed.take(p[1], w, h) } }
      }
    }
    Thread.detachNewThread { while getppid() == parent { usleep(300_000) }; end() }
    do { try await feed.start() } catch { exit(1) }
    while true { try? await Task.sleep(nanoseconds: 1_000_000_000_000) }
  }
}
