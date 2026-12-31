// Part of background-live-test.sh: a small window behind all others. It writes down what arrives in it, and never comes to the front by itself.
import AppKit
final class Page: NSView { override var isFlipped: Bool { true } }
final class Log: NSObject, NSApplicationDelegate {
  let file: String; init(_ f: String) { file = f }
  func add(_ s: String) { let h = FileHandle(forWritingAtPath: file)!; h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!); try? h.close() }
  @objc func pressed(_ b: NSButton) { add("pressed " + b.title) }
  @objc func entered(_ f: NSTextField) { add("return " + f.stringValue) }
}
@main struct Fixture { static func main() {
  let app = NSApplication.shared, log = Log(CommandLine.arguments[1]); app.setActivationPolicy(.accessory); app.delegate = log
  let w = NSWindow(contentRect: NSRect(x: 120, y: 160, width: 420, height: 260), styleMask: [.titled], backing: .buffered, defer: false)
  w.title = "Offhand background test"; w.backgroundColor = .systemTeal
  let v = w.contentView!
  let b = NSButton(title: "Press me", target: log, action: #selector(Log.pressed(_:))); b.frame = NSRect(x: 20, y: 200, width: 140, height: 32); v.addSubview(b)
  let f = NSTextField(string: ""); f.frame = NSRect(x: 20, y: 150, width: 260, height: 26); f.target = log; f.action = #selector(Log.entered(_:)); f.setAccessibilityLabel("Note"); v.addSubview(f)
  let s = NSScrollView(frame: NSRect(x: 20, y: 20, width: 380, height: 110)), page = Page(frame: NSRect(x: 0, y: 0, width: 360, height: 3000)); s.documentView = page; s.hasVerticalScroller = true; v.addSubview(s)
  w.orderBack(nil); w.makeFirstResponder(f)
  func middle(_ x: NSView) -> String { let r = w.convertToScreen(x.convert(x.bounds, to: nil)), top = NSScreen.screens[0].frame.maxY; return "\(Double(r.midX)) \(Double(top - r.midY))" }
  log.add("window \(w.windowNumber)"); log.add("button \(middle(b))"); log.add("field \(middle(f))"); log.add("area \(middle(s))")
  Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
    try? "\(Int(page.visibleRect.minY)) \(app.isActive)".write(toFile: CommandLine.arguments[1] + ".now", atomically: true, encoding: .utf8)
    try? f.stringValue.write(toFile: CommandLine.arguments[1] + ".text", atomically: true, encoding: .utf8)
  }
  DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
  app.run()
} }
