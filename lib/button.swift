// Offhand's button: one small round button in the corner of the screen, with Offhand's hand on it. The button itself shows what is going on: the hand,
// or a wheel, a microphone, a bell. A bubble beside it is only there if there is something to read. It says what
// is going on and offers the next step, and a click on the hand opens a field to type into. The look: docs/interface.md.
//   button RUN_DIR LAUNCHER_PID                    the button; ends when Offhand does
//   button --render FILE.png RUN_DIR [dark] [contrast] [open] [TEXT]     only draws it into a file: nothing appears on the screen
//   button --do stop|listen|deaf|send|done|offer [WORDS] RUN_DIR     what a click does, for tests
//   button --board FILE.png RUN_DIR×6 [dark]       six states like on the approved picture (only in the build for tests)
// Tests compile it with -D RENDER_ONLY. The code that shows it isn't even in that program.
//
// It has no power and no state of its own: it reads the small files in RUN_DIR that the launcher, the listener and the printer
// write, and a click writes the same files as the shortcuts do. If it crashes, everything else goes on.
//   reads   busy, STOP, phase (thinking, working, typing, asking), sign (the listener's line), said (Offhand's words, one
//           piece after another, from bubble.js), hold, mark (a circle or an arrow to show you), question ("Can I ...?", see lib/asking.zsh),
//           hands-free (starting, on or stopping: from lib/listen.js, and only about that mode), resume and retry (what lib/asking.zsh offers),
//           watching (what it waits for after a task, from lib/watching.zsh)
//   writes  voice-task (a task), halted and STOP (stop), listen.request (hands-free), button (its process and place), marked (where you clicked), ../listening
import AppKit
import SwiftUI

// MARK: - What is going on

struct Files {
  let dir: String
  func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath: dir + "/" + name) }
  func text(_ name: String) -> String { ((try? String(contentsOfFile: dir + "/" + name, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
  func write(_ name: String, _ text: String) { try? text.write(toFile: dir + "/" + name, atomically: true, encoding: .utf8) }
  func remove(_ name: String) { try? FileManager.default.removeItem(atPath: dir + "/" + name) }

  /// Like every stop: first the time, then a look for a running task. The launcher does it the other way round.
  func stop() {
    write("halted", "\(Int(Date().timeIntervalSince1970 * 1000)) you clicked Stop\n")
    remove("voice-task")
    if has("busy") { write("STOP", "you clicked Stop") }
  }
  /// On or off, and not "the other one": what the menu says may be a moment old.
  func listen(_ on: Bool) { write("listen.request", on ? "talk on\n" : "talk off\n") }
  /// False if words that you have said are still waiting there: then try again in a moment. The file says when you sent them (`at`), so that a stop
  /// after that still counts for them.
  func send(_ words: String, at: Date = Date()) -> Bool {
    if has("voice-task") { return false }
    write("voice-task.new", words)
    try? FileManager.default.setAttributes([.modificationDate: at], ofItemAtPath: dir + "/voice-task.new")
    do { try FileManager.default.moveItem(atPath: dir + "/voice-task.new", toPath: dir + "/voice-task"); return true } catch { remove("voice-task.new"); return false }
  }
  /// When everything was stopped last, by whatever: the button, the corner of the screen, Esc or your voice.
  var halted: Date { Date(timeIntervalSince1970: (text("halted").split(separator: " ").first.flatMap { Double($0) } ?? 0) / 1000) }
  /// What was waiting before that must not start after it. And an offer that is over must not be taken any more: it would interrupt what came after it.
  func stillWanted(_ waiting: [Waiting]) -> [Waiting] { let h = halted; return waiting.filter { $0.at > h && ($0.offer == nil || Offer.read(self, $0.offer!.kind)?.id == $0.offer!.id) } }
  /// "Done": you have done what the AI is showing you. Only for the mark that is there right now, and it is no click: the AI then looks for itself.
  func done(_ id: String) -> Bool {
    guard let m = Mark.read(self), m.wait, m.id == id else { return false }
    write("marked", text("marked") + "\n\(id) done \(Int(Date().timeIntervalSince1970 * 1000))\n"); return true
  }
}

struct Waiting { let words: String, at: Date; var offer: Offer? = nil }     // typed or clicked here, and not yet handed over

/// Something that the launcher would do now if you want it: go on after a pause, or try again when nothing had begun. It is good for one click: the
/// number in the file is a new one each time, and the launcher takes no other (see offers in lib/asking.zsh).
struct Offer: Equatable {
  enum Kind: String { case resume, retry }
  var kind: Kind, id: String, title = "", detail = ""
  static func read(_ files: Files, _ kind: Kind) -> Offer? {
    let parts = files.text(kind.rawValue).split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
    guard let id = parts.first, !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
    return Offer(kind: kind, id: id, title: parts.count > 1 ? parts[1] : "", detail: parts.count > 2 ? parts[2] : "")
  }
}

enum Mood: String {
  case idle = "👋", listening = "👂", thinking = "🤔", working = "🛠️", typing = "✍️", showing = "👉", asking = "❓", paused = "⏸️", stopping = "🛑", trouble = "⚠️"
  var name: String {
    switch self {
    case .idle: "Offhand is ready"
    case .listening: "Listening"
    case .thinking: "Thinking"
    case .working: "Working"
    case .typing: "Answering"
    case .showing: "Showing you"
    case .asking: "Offhand has a question for you"
    case .paused: "Paused"
    case .stopping: "Stopping"
    case .trouble: "Something needs your attention"
    }
  }
}

/// A question that Offhand waits with, from the file "question" (see lib/asking.zsh): what "always" would mean, if it is possible, and the question.
struct Question: Equatable {
  var text = "", always = "", own = false
  var hint = ""                                      // why your voice alone isn't enough just now, from the listener's sign
  init?(_ file: String) {
    let parts = file.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false), head = parts[0].split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2, ["check", "own", "careful"].contains(String(head[0])) else { return nil }
    text = String(parts[1]); always = head.count > 1 ? String(head[1]) : ""; own = head[0] == "own"
  }
}

/// What the one button in the bubble does.
enum Act: Equatable {
  case stop, done(String), turnOff, take(Offer), unwatch
  var label: String {
    switch self {
    case .stop, .unwatch: "Stop"
    case .done: "Done"
    case .turnOff: "Turn Off"
    case .take(let o): o.kind == .resume ? "Resume" : "Retry"
    }
  }
}

struct Status: Equatable {
  var mood = Mood.idle, line = "", spoken = false, busy = false, listening = false, model = ""
  var question: Question?
  var stopping = false                               // it has been told to stop, and hasn't yet
  var stopped = false, problem = ""                  // the last task was stopped; something went wrong
  var handsFree = false                              // that mode is on for certain, and not just some dictation
  var offer: Offer?, mark: Mark?
  var watching = ""                                  // what it waits for, long after the task: "Waiting for the download"
  var given: Act?                                    // you have just clicked this, and it hasn't been taken yet
  init() {}
  init(_ files: Files) {
    let sign = files.text("sign"), stop = files.text("STOP"), phase = files.text("phase")
    busy = files.has("busy")
    listening = !sign.isEmpty && !["🔇", "⚠️", "■"].contains { sign.hasPrefix($0) }
    handsFree = files.text("hands-free") == "on"
    var said = files.text("said")
    if said.hasPrefix("👋 On it…") { model = said.dropFirst(8).trimmingCharacters(in: .whitespaces); said = "" }   // the bubble says it already
    for mark in ["✅ ", "👋 "] { said = said.replacingOccurrences(of: mark, with: "") }
    if !busy { offer = Offer.read(files, .retry) ?? Offer.read(files, .resume) }

    if busy {
      stopping = !stop.isEmpty && !["the user said", "getting a fresh start", "paused"].contains(where: { stop.hasPrefix($0) })
      mood = stopping ? .stopping : ["working": .working, "typing": .typing, "showing": .showing, "asking": .asking][phase] ?? .thinking
    } else if stop.hasPrefix("paused") || offer?.kind == .resume { mood = .paused }
    else if !said.isEmpty && !said.hasPrefix("■") { mood = .typing }   // its answer is still running
    else if listening { mood = .listening }

    // The line: your words while you speak, and what you need to know. Never what the symbol says already.
    // What you said stands at the end, in quotation marks. (`Not for me? Say “Offhand” first.` isn't something you said: only its last two words were left of it.)
    if let from = sign.firstIndex(of: "“"), sign.hasSuffix("”"), !sign.hasPrefix("⚠️"), !sign.contains("say “stop”"), !sign.contains("begin with “") {
      line = (sign.contains("next: “") ? "Next: " : "") + String(sign[from...]).trimmingCharacters(in: CharacterSet(charactersIn: "“”"))
      spoken = true
      if !busy { mood = .listening }
    } else if sign.contains("begin with “") { line = "Sound is playing. Begin with “Offhand”." }
    else if sign.hasPrefix("🎤 Listening") || sign.hasPrefix("💭") || sign.hasPrefix("🖱") { line = "" }
    else if sign.hasPrefix("⚠️") { problem = String(sign.dropFirst()).trimmingCharacters(in: .whitespaces) }
    else if sign.hasPrefix("■ Stopped.") { stopped = true; line = String(sign.dropFirst(10)).trimmingCharacters(in: .whitespaces) }   // "The microphone is off too."
    else if let space = sign.firstIndex(of: " ") { line = String(sign[space...]).trimmingCharacters(in: .whitespaces) }

    if busy && !stopping, let q = Question(files.text("question")) {
      question = q; mood = .asking; line = q.text; spoken = false; problem = ""
      if sign.hasPrefix("❓ ") && !sign.contains("Just say it") { question!.hint = String(sign.dropFirst(2)) }
    }
    else if !problem.isEmpty { mood = .trouble; line = "" }          // also during a stop: it may be about the microphone
    else if stopping { line = ""; spoken = false }
    else if mood == .asking { line = "Please answer the question." }
    else if busy && files.has("hold") { mood = .paused; line = "Go ahead, I’ll wait." }     // you are using the mouse or the keyboard
    else if line.isEmpty && !stopped {                               // your own words come first
      if let o = offer, o.kind == .retry { mood = .trouble; problem = o.title + ". " + o.detail }
      else if let x = ["✖ ", "⚠️ "].first(where: { said.hasPrefix($0) }) { mood = .trouble; problem = String(said.dropFirst(x.count)) }
      else if !busy && said.hasPrefix("■ Stopped") { stopped = true; line = String(said.dropFirst(9)).trimmingCharacters(in: CharacterSet(charactersIn: ":. ")) }
      else { line = said }
    }
    if !busy && line.isEmpty && !stopped && question == nil && (mood == .idle || mood == .listening) { watching = files.text("watching") }
    if mood == .showing && !spoken, let m = Mark.read(files), m.wait { mark = m; if !m.text.isEmpty { line = m.text } }
  }
  var presents: Bool { question != nil || !note.title.isEmpty }     // is there anything to read? The rest is on the button

  /// The one thing to click in the bubble. Never two, and only what is possible right now.
  var act: Act? {
    if given != nil || question != nil { return nil }
    if spoken && !busy { return nil }
    if busy { return stopping ? nil : mark.map { .done($0.id) } ?? .stop }
    if mood == .trouble { if let o = offer, o.kind == .retry, problem.hasPrefix(o.title) { return .take(o) }; return nil }
    if stopped { return handsFree ? .turnOff : nil }
    if mood == .paused, let o = offer { return .take(o) }
    if !watching.isEmpty { return .unwatch }
    return nil
  }
}

/// Something to show you on the screen: a circle or an arrow, with a few words. The AI's tools write it (lib/mac-mcp.js).
struct Mark: Codable, Equatable {
  var id: String, shape: String, x: Double, y: Double, w: Double, h: Double, text: String, wait: Bool    // the middle, in points from the top left corner
  static func read(_ files: Files) -> Mark? { try? JSONDecoder().decode(Mark.self, from: Data(files.text("mark").utf8)) }
  /// The drawing goes around the thing, with a little air.
  var ring: CGRect { CGRect(x: x - w / 2 - 7, y: y - h / 2 - 7, width: w + 14, height: h + 14) }
}

// MARK: - How it looks

/// Everything that can change, in one place. (@State would need all of Xcode to compile.)
@MainActor final class Model: ObservableObject {
  @Published var status = Status()
  @Published var open = false
  @Published var draft = ""
  @Published var over = false
  @Published var right = false                       // the button is near the left edge: the text goes to its right
  @Published var top = false                         // and near the top edge: the text grows downwards
  var beside = CGSize.zero                           // not published: nothing is drawn because of it
  var press: () -> Void = {}, submit: () -> Void = {}, stop: () -> Void = {}, answer: (String) -> Void = { _ in }, act: (Act) -> Void = { _ in }
}

/// Offhand's mark. It is always the same: no other face for another mood, no movement, and no sign for the microphone.
struct OffhandHand: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / 64
    var p = Path()
    p.move(to: CGPoint(x: 10.8, y: 38))
    p.addCurve(to: CGPoint(x: 15.4, y: 42.2), control1: CGPoint(x: 13.2, y: 38), control2: CGPoint(x: 15.1, y: 39.7))
    p.addCurve(to: CGPoint(x: 25.5, y: 51.9), control1: CGPoint(x: 15.9, y: 48), control2: CGPoint(x: 20.2, y: 51.9))
    p.addCurve(to: CGPoint(x: 36.2, y: 41.5), control1: CGPoint(x: 31.4, y: 51.9), control2: CGPoint(x: 36.2, y: 47.4))
    p.addCurve(to: CGPoint(x: 25.5, y: 31.2), control1: CGPoint(x: 36.2, y: 35.5), control2: CGPoint(x: 31.3, y: 31.2))
    p.addCurve(to: CGPoint(x: 17.1, y: 35.1), control1: CGPoint(x: 21.7, y: 31.2), control2: CGPoint(x: 18.8, y: 32.8))
    p.addCurve(to: CGPoint(x: 11, y: 36.1), control1: CGPoint(x: 15.3, y: 37.5), control2: CGPoint(x: 12.8, y: 37.6))
    p.addCurve(to: CGPoint(x: 10.9, y: 30.1), control1: CGPoint(x: 9.2, y: 34.6), control2: CGPoint(x: 9.3, y: 32.1))
    p.addCurve(to: CGPoint(x: 29.7, y: 23.2), control1: CGPoint(x: 15, y: 24.8), control2: CGPoint(x: 21.6, y: 22.1))
    p.addLine(to: CGPoint(x: 24.5, y: 8.3))
    p.addCurve(to: CGPoint(x: 32.2, y: 5.3), control1: CGPoint(x: 22.5, y: 2.6), control2: CGPoint(x: 30.4, y: 0.1))
    p.addLine(to: CGPoint(x: 38.4, y: 23))
    p.addLine(to: CGPoint(x: 39.4, y: 6.9))
    p.addCurve(to: CGPoint(x: 47.4, y: 7.6), control1: CGPoint(x: 39.7, y: 1.3), control2: CGPoint(x: 47.9, y: 1.9))
    p.addLine(to: CGPoint(x: 45.8, y: 27.2))
    p.addLine(to: CGPoint(x: 50.6, y: 16.3))
    p.addCurve(to: CGPoint(x: 57.8, y: 19.7), control1: CGPoint(x: 52.7, y: 11.4), control2: CGPoint(x: 60.2, y: 14.1))
    p.addLine(to: CGPoint(x: 45.9, y: 47.1))
    p.addCurve(to: CGPoint(x: 25.6, y: 61.4), control1: CGPoint(x: 41.9, y: 56.4), control2: CGPoint(x: 35.4, y: 61.4))
    p.addCurve(to: CGPoint(x: 6.5, y: 42.7), control1: CGPoint(x: 14.9, y: 61.4), control2: CGPoint(x: 6.5, y: 52.5))
    p.addCurve(to: CGPoint(x: 10.8, y: 38), control1: CGPoint(x: 6.5, y: 40.1), control2: CGPoint(x: 8.3, y: 38))
    p.closeSubpath()
    return p.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.midX - 32 * scale, ty: rect.midY - 32 * scale))
  }
}

enum Look {
  static let size = 44.0, field = 248.0, longest = 300.0, shortest = 188.0
  static let gap = 8.0                              // between the hand and the bubble
  static let room = 18.0                            // around it all, for the shadow
  static let stage = CGSize(width: longest + gap + size + 2 * room, height: 248)   // the window. It never changes its size: see Corner.
  /// How far the bubble's edge is from the button's: up to two lines are level with the middle of the hand, more lines grow away from the edge of the screen.
  static func inset(_ h: CGFloat) -> CGFloat { max(-4.5, (size - h) / 2) }
  static func tint(_ dark: Bool) -> Color { dark ? Color(red: 0.145, green: 0.145, blue: 0.155) : Color(white: 0.985) }
  static func ink(_ dark: Bool) -> Color { dark ? .white : Color(white: 0.08) }
  static func voice(_ dark: Bool) -> Color { dark ? Color(red: 1, green: 0.58, blue: 0.03) : Color(red: 0.63, green: 0.27, blue: 0) }
}

/// The tinted surface behind a text, and behind the hand where there is no real glass.
struct Surface<S: Shape>: ViewModifier {
  let shape: S
  var round = false
  @Environment(\.colorScheme) var scheme
  @Environment(\.colorSchemeContrast) var contrast
  @Environment(\.accessibilityReduceTransparency) var solid
  func body(content: Content) -> some View {
    let dark = scheme == .dark, strong = contrast == .increased
    let rim = LinearGradient(colors: [Color.primary.opacity(strong ? 0.78 : round ? 0.5 : 0.37), .primary.opacity(strong ? 0.65 : 0.14), .primary.opacity(strong ? 0.7 : 0.24)], startPoint: .top, endPoint: .bottom)
    content.background {
      shape.fill(Look.tint(dark).opacity(solid || strong ? 1 : 0.97))
        .overlay {
          if round && !solid && !strong {              // the light comes from above, and is gone before the hand begins
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.14), location: 0), .init(color: .white.opacity(0.06), location: 0.13), .init(color: .white.opacity(0.02), location: 0.28),
              .init(color: .clear, location: 0.45), .init(color: .clear, location: 0.86), .init(color: .white.opacity(0.05), location: 1)], startPoint: .top, endPoint: .bottom))
          }
        }
        .overlay(shape.stroke(rim, lineWidth: strong ? 1 : 0.6))
        .shadow(color: .black.opacity(dark ? 0.32 : 0.14), radius: 6, y: 3)
    }
  }
}

/// Real glass behind the hand, from macOS 26 on. Only behind the hand: a text needs a quiet background. A thin layer in the
/// bubble's colour lies on it, so that both belong together: without that, it is grey over a white window while the bubble is dark. (Its own tint does the opposite.)
struct HandSurface: ViewModifier {
  @Environment(\.colorScheme) var scheme
  @Environment(\.accessibilityReduceTransparency) var solid
  @Environment(\.colorSchemeContrast) var contrast
  @ViewBuilder func body(content: Content) -> some View {
    #if compiler(>=6.2) && !RENDER_ONLY
    if #available(macOS 26.0, *), !solid, contrast != .increased { content.background(Circle().fill(Look.tint(scheme == .dark).opacity(0.72))).glassEffect(.regular, in: Circle()) }
    else { content.modifier(Surface(shape: Circle(), round: true)) }
    #else
    content.modifier(Surface(shape: Circle(), round: true))
    #endif
  }
}

/// The bubble. With a tail, it points to the hand: then something is wrong.
struct Bubble: Shape {
  var tail = false, right = false, top = false       // right: the bubble is to the right of the hand. top: it grows downwards
  func path(in r: CGRect) -> Path {
    let box = Path(roundedRect: r, cornerRadius: 13, style: .continuous)
    guard tail else { return box }
    let level = Look.size / 2 - Look.inset(r.height), y = top ? r.minY + level : r.maxY - level     // level with the middle of the hand
    let x = right ? r.minX : r.maxX, out = right ? -1.0 : 1.0
    var tip = Path()
    tip.move(to: CGPoint(x: x - out * 2, y: y - 8.2)); tip.addLine(to: CGPoint(x: x, y: y - 6.5))
    tip.addLine(to: CGPoint(x: x + out * 5.6, y: y - 0.7)); tip.addQuadCurve(to: CGPoint(x: x + out * 5.6, y: y + 0.7), control: CGPoint(x: x + out * 6.4, y: y))
    tip.addLine(to: CGPoint(x: x, y: y + 6.5)); tip.addLine(to: CGPoint(x: x - out * 2, y: y + 8.2)); tip.closeSubpath()
    return box.union(tip)
  }
}

struct Beside: PreferenceKey {                       // how large the bubble or the field beside the button is
  static let defaultValue = CGSize.zero
  static func reduce(value: inout CGSize, nextValue: () -> CGSize) { let n = nextValue(); if n != .zero { value = n } }
}

struct HandControl: View {
  @Environment(\.colorScheme) var scheme
  let hover: Bool
  var icon = "", voice = false                         // instead of the hand: what is going on
  var body: some View {
    ZStack {
      if icon.isEmpty {
        OffhandHand().fill(scheme == .dark ? Color.white : Color.black).frame(width: 25, height: 25)
          .offset(x: 0.75, y: -0.5)                    // the middle, for the eye
      } else { Symbol(name: icon, voice: voice).scaleEffect(icon == "progress" ? 1.45 : 1.25) }
    }
      .frame(width: Look.size, height: Look.size)
      .modifier(HandSurface())
      .overlay(Circle().fill(Color.primary.opacity(hover ? 0.08 : 0)))
      .contentShape(Circle())
  }
}

struct ActionStyle: ButtonStyle {
  @Environment(\.colorSchemeContrast) var contrast
  @Environment(\.colorScheme) var scheme
  func makeBody(configuration: Configuration) -> some View {
    let ink = Look.ink(scheme == .dark), rest = scheme == .dark ? 0.175 : 0.12
    configuration.label.font(.system(size: 11)).foregroundStyle(ink).fixedSize()
      .padding(.horizontal, 8.5).frame(minWidth: 40, minHeight: 22)
      .background(ink.opacity(configuration.isPressed ? rest + 0.12 : rest), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(ink.opacity(contrast == .increased ? 0.65 : 0), lineWidth: 1))
      .frame(minHeight: 28).contentShape(Rectangle())
  }
}

/// Eight short lines in a circle. The bright one goes round once a second, in steps. macOS turns it, not this program: with SwiftUI's own clock
/// (TimelineView), these few lines kept a whole processor core busy as long as the AI was thinking.
struct Activity: View {
  @Environment(\.accessibilityReduceMotion) var still
  @Environment(\.colorScheme) var scheme
  static func light(_ i: Int) -> Double { 1 - Double((8 - i) % 8) * 0.075 }      // of the line that is i steps clockwise from the top
  var body: some View {
    #if RENDER_ONLY
    Canvas { c, size in
      for i in 0..<8 {
        var line = Path(); line.move(to: CGPoint(x: 0, y: -7.1)); line.addLine(to: CGPoint(x: 0, y: -4.7))
        c.drawLayer { l in
          l.translateBy(x: size.width / 2, y: size.height / 2); l.rotate(by: .degrees(Double(i) * 45))
          l.stroke(line, with: .style(.foreground.opacity(Activity.light(i))), style: StrokeStyle(lineWidth: 1.55, lineCap: .round))
        }
      }
    }
    #else
    Wheel(turns: !still, dark: scheme == .dark)
    #endif
  }
}

#if !RENDER_ONLY
struct Wheel: NSViewRepresentable {
  let turns: Bool, dark: Bool
  func makeNSView(context: Context) -> WheelView { WheelView() }
  func updateNSView(_ view: WheelView, context: Context) { view.show(turns, NSColor(Look.ink(dark)).cgColor) }
}
final class WheelView: NSView {
  let wheel = CALayer()
  var turns = true
  override init(frame: NSRect) {
    super.init(frame: frame); wantsLayer = true
    for i in 0..<8 {
      let line = CALayer(), turn = -Double(i) * .pi / 4                // clockwise: here, y counts upwards
      line.bounds = CGRect(x: 0, y: 0, width: 1.55, height: 3.95); line.cornerRadius = 0.775; line.opacity = Float(Activity.light(i))
      line.position = CGPoint(x: -5.9 * sin(turn), y: 5.9 * cos(turn)); line.transform = CATransform3DMakeRotation(turn, 0, 0, 1)
      wheel.addSublayer(line)
    }
    layer?.addSublayer(wheel)
  }
  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); wheel.position = CGPoint(x: bounds.midX, y: bounds.midY); CATransaction.commit() }
  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); go() }
  override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); wheel.sublayers?.forEach { $0.contentsScale = window?.backingScaleFactor ?? 2 } }
  func show(_ turns: Bool, _ ink: CGColor) { self.turns = turns; CATransaction.begin(); CATransaction.setDisableActions(true); wheel.sublayers?.forEach { $0.backgroundColor = ink }; CATransaction.commit(); go() }
  func go() {
    if !turns { wheel.removeAllAnimations(); return }
    guard window != nil, wheel.animation(forKey: "turn") == nil else { return }
    let a = CAKeyframeAnimation(keyPath: "transform.rotation.z")
    a.values = (0...7).map { -Double($0) * .pi / 4 }; a.calculationMode = .discrete; a.duration = 1; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
    wheel.add(a, forKey: "turn")
  }
}
#endif

/// The pointer, as an outline: "do this yourself, there".
struct Pointer: Shape {
  func path(in r: CGRect) -> Path {
    let points = [(-5.0, -7.4), (-5.0, 5.7), (-2.05, 2.9), (0.8, 7.7), (3.0, 6.6), (1.05, 1.6), (5.3, 1.45)].map { CGPoint(x: r.midX + $0.0, y: r.midY + $0.1) }
    var p = Path(); p.addLines(points); p.closeSubpath(); return p
  }
}

/// What the bubble shows: one line, or a heading with a line below it.
struct Note: Equatable {
  var title = "", detail = "", icon = ""
  var voice = false                                  // about the microphone: orange
  var spoken = false, tail = false
}

extension Status {
  var note: Note {
    var n = Note(title: line, voice: spoken || mood == .listening, spoken: spoken)
    switch given {                                     // you have clicked: that is seen at once
    case .done: return Note(title: "Checking…", icon: "progress")
    case .take(let o): return Note(title: o.kind == .resume ? "Going on…" : "Trying again…", icon: "progress")
    default: break
    }
    if mood == .trouble {                              // the first sentence is the heading, if there is another one
      let cut = problem.range(of: "[.!?] +(?=\\S)", options: .regularExpression)
      if let cut, problem.distance(from: problem.startIndex, to: cut.lowerBound) <= 70 { return Note(title: String(problem[..<cut.lowerBound]), detail: String(problem[cut.upperBound...]), tail: true) }
      return Note(title: "Needs attention", detail: problem, tail: true)
    }
    if stopped && !spoken {                            // after a stop by voice, hands-free mode is still on, and you should see that
      let on = handsFree && !line.lowercased().contains("microphone")
      return Note(title: line.isEmpty && !on ? "Stopped" : "Task stopped", detail: on ? "Hands-free on" : line.prefix(1).uppercased() + line.dropFirst(), voice: on)
    }
    if !watching.isEmpty { return Note(title: watching, detail: handsFree ? "Hands-free on" : "", icon: "eye", voice: handsFree) }
    if line.hasPrefix("🔔 ") { return Note(title: String(line.dropFirst(2)), icon: "bell.fill") }
    switch mood {
    case .idle, .trouble: break
    case .listening: n.icon = "mic.fill"                   // no words for what the button shows already
    case .thinking: n.icon = "progress"
    case .working: n.icon = "progress"
    case .typing: n.icon = busy ? "progress" : ""
    case .showing: n.icon = "pointer"; if line.isEmpty { n.title = "Follow the pointer" }
    case .asking: n.icon = "questionmark.circle"
    case .paused: n.icon = "pause.fill"; if line.isEmpty { n.title = "Paused" } else if line.hasPrefix("⏸ ") { n.title = String(line.dropFirst(2)) }
    case .stopping: n.icon = "progress"; n.title = "Stopping task…"
    }
    if spoken { n.icon = "mic.fill" }
    return n
  }
}
struct Symbol: View {
  @Environment(\.colorScheme) var scheme
  let name: String, voice: Bool
  var body: some View {
    Group {
      if name == "progress" { Activity() }
      else if name == "pointer" { Pointer().stroke(style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)) }
      else { Image(systemName: name).font(.system(size: 15, weight: .medium)).foregroundStyle(voice ? Look.voice(scheme == .dark) : Look.ink(scheme == .dark)) }
    }.frame(width: 18, height: 18).accessibilityHidden(true)
  }
}

struct Callout: View {
  let note: Note, act: Act?
  var right = false, top = false
  var perform: (Act) -> Void = { _ in }
  @Environment(\.colorScheme) var scheme
  @Environment(\.colorSchemeContrast) var contrast
  var two: Bool { !note.detail.isEmpty }

  var body: some View {
    let ink = Look.ink(scheme == .dark)
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        // Your own words: the end of them is what matters. A message is always shown whole.
        Text(verbatim: note.title).font(.system(size: 13, weight: two ? .semibold : .regular))
          .lineLimit(note.spoken ? 1 : two ? 2 : 10).truncationMode(note.spoken ? .head : .tail).fixedSize(horizontal: false, vertical: true)
        if two {
          HStack(spacing: 6) {
            if note.voice { Image(systemName: "mic.fill").font(.system(size: 13)).foregroundStyle(Look.voice(scheme == .dark)).accessibilityHidden(true) }
            Text(verbatim: note.detail).font(.system(size: 12)).lineLimit(9).fixedSize(horizontal: false, vertical: true)
              .foregroundStyle(ink.opacity(note.voice || contrast == .increased ? 1 : 0.77))
          }
        }
      }
      .help(two ? note.title + "\n" + note.detail : note.title)
      .accessibilityElement(children: .combine)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, two ? 4 : 5)
      if let act { Button(act.label) { perform(act) }.buttonStyle(ActionStyle()) }
    }
    .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 5)
    .frame(width: width, alignment: .leading).frame(minHeight: 38)
    .foregroundStyle(ink)
    .modifier(Surface(shape: Bubble(tail: note.tail, right: right, top: top)))
  }
  var width: CGFloat {
    func wide(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width) + 1 }
    let words = max(wide(note.title, 13, two ? .semibold : .regular), two ? wide(note.detail, 12, .regular) + (note.voice ? 20 : 0) : 0)
    return min(Look.longest, max(Look.shortest, words + (act.map { 8 + max(40, wide($0.label, 11, .regular) + 17) } ?? 0) + 22))
  }
}

/// The hand and the bubble beside it, in a corner of a window that always stays the same. Only the bubble changes, and the hand can't move with it: both
/// are laid over the same empty area, each by itself.
struct Corner: View {
  @ObservedObject var model: Model
  @Environment(\.colorScheme) var scheme
  @Environment(\.colorSchemeContrast) var contrast
  var corner: Alignment { Alignment(horizontal: model.right ? .leading : .trailing, vertical: model.top ? .top : .bottom) }
  var status: Status { model.status }

  var body: some View {
    Color.clear
      .overlay(alignment: corner) { beside.alignmentGuide(.bottom) { d in d[.bottom] + Look.inset(d.height) }.alignmentGuide(.top) { d in d[.top] - Look.inset(d.height) } }
      .overlay(alignment: corner) { button }
      .padding(Look.room)
      .frame(width: Look.stage.width, height: Look.stage.height)
      .onPreferenceChange(Beside.self) { size in MainActor.assumeIsolated { model.beside = size } }
  }

  @ViewBuilder var beside: some View {
    if model.open || status.presents {
      Group {
        if let q = status.question { asking(q) }
        else if model.open { field }
        else { Callout(note: status.note, act: status.act, right: model.right, top: model.top, perform: model.act) }
      }
      .background(GeometryReader { g in Color.clear.preference(key: Beside.self, value: g.size) })
      .padding(model.right ? .leading : .trailing, Look.size + Look.gap)
      .transaction { if model.open || !status.line.isEmpty { $0.animation = nil } }     // new words are simply there: a text that slides or stretches can't be read
      .transition(.opacity)
    }
  }

  var button: some View {
    HandControl(hover: model.over, icon: status.note.icon, voice: status.note.voice || status.mood == .listening)
      #if JITTER
      .background(GeometryReader { g -> Color in Spot.button = g.frame(in: .global); return Color.clear })
      #endif
      .onHover { model.over = $0 }
      .help(status.mood.name + (status.model.isEmpty ? "" : " · " + status.model))
      .accessibilityElement().accessibilityLabel("Offhand: \(status.mood.name)").accessibilityAddTraits(.isButton)
      .accessibilityHint(model.open ? "Closes the field" : "Opens a field to type into")
      .accessibilityAction { model.press() }
  }

  /// "Can I ...?", and the answers to click. Anything else is typed into the field, or said.
  func asking(_ q: Question) -> some View {
    HStack(alignment: .top, spacing: 8) {
      VStack(alignment: .leading, spacing: 7) {
        Text(verbatim: q.text).font(.system(size: 13)).lineLimit(6).truncationMode(.middle).fixedSize(horizontal: false, vertical: true).padding(.top, 1)
        if !q.hint.isEmpty && !model.open {
          HStack(spacing: 6) {
            Image(systemName: "mic.fill").font(.system(size: 13)).foregroundStyle(Look.voice(scheme == .dark)).accessibilityHidden(true)
            Text(verbatim: q.hint).font(.system(size: 12)).lineLimit(2).fixedSize(horizontal: false, vertical: true).foregroundStyle(Look.ink(scheme == .dark).opacity(contrast == .increased ? 1 : 0.77))
          }
        }
        if model.open { typing("What should I do?") }
        else {
          HStack(spacing: 6) {
            Button(q.always.isEmpty ? "Yes" : "Just this time") { model.answer("yes") }
            if !q.always.isEmpty { Button("Always") { model.answer("always") }.help("Never asks again about \(q.always)") }
            Button("Other…", action: model.press)
          }.buttonStyle(ActionStyle())
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
    .foregroundStyle(Look.ink(scheme == .dark))
    .padding(.leading, 12).padding(.trailing, 10).padding(.top, 10).padding(.bottom, 7)
    .frame(width: Look.longest, alignment: .leading)
    .modifier(Surface(shape: Bubble()))
  }

  var field: some View {
    HStack(spacing: 6) {
      if status.listening { Image(systemName: "mic.fill").foregroundStyle(Look.voice(scheme == .dark)).accessibilityLabel("Offhand is listening, too") }
      typing(status.busy ? "Say something new" : "Ask Offhand")
    }
    .foregroundStyle(Look.ink(scheme == .dark))
    .padding(.leading, 12).padding(.trailing, 6).frame(width: Look.field, height: 38)
    .modifier(Surface(shape: Bubble()))
  }
  @ViewBuilder func typing(_ hint: String) -> some View {
    let empty = model.draft.allSatisfy(\.isWhitespace), ink = Look.ink(scheme == .dark)
    HStack(spacing: 6) {
      TextField(hint, text: $model.draft).textFieldStyle(.plain).font(.system(size: 13)).onSubmit(model.submit)
      if status.busy && !status.stopping && empty { Button("Stop", action: model.stop).buttonStyle(ActionStyle()) }
      else {
        Button(action: model.submit) {
          Image(systemName: "arrow.up").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink.opacity(empty ? 0.4 : 1))
            .frame(width: 28, height: 28).background(ink.opacity(empty ? 0.08 : 0.175), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).help("Send").accessibilityLabel("Send").disabled(empty)
      }
    }
  }
}

// MARK: - Showing you something

final class Sketch: ObservableObject {
  @Published var mark: Mark?
  @Published var drawn = 0.0                         // 0 to 1: the line is drawn, like by hand
}

/// Draws the mark over the whole screen.
struct Drawing: View {
  @ObservedObject var sketch: Sketch
  static let color = Color(red: 1, green: 0.42, blue: 0.12)       // seen well on light and on dark

  var body: some View {
    GeometryReader { screen in
      if let m = sketch.mark {
        let place = Drawing.label(m, in: screen.size)
        ZStack(alignment: .topLeading) {
          Color.clear
          if m.shape == "arrow" {
            line(Drawing.arrow(m, from: place)); line(Drawing.head(m, from: place), after: 0.75)
          } else {
            line(Path(roundedRect: m.ring, cornerRadius: min(m.ring.height, m.ring.width) / 2.4, style: .continuous))
          }
          if !m.text.isEmpty {
            Text(m.text).font(.system(size: 14, weight: .medium)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
              .frame(width: Drawing.width(m.text), alignment: .leading)
              .padding(.horizontal, 13).padding(.vertical, 8)
              .modifier(Surface(shape: RoundedRectangle(cornerRadius: 16)))
              .offset(x: place.minX, y: place.minY).opacity(sketch.drawn)
          }
        }
      }
    }
  }
  func line(_ path: Path, after: Double = 0) -> some View {
    let part = after == 0 ? sketch.drawn : max(0, (sketch.drawn - after) / (1 - after))
    return ZStack(alignment: .topLeading) {
      path.trim(from: 0, to: part).stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
      path.trim(from: 0, to: part).stroke(Drawing.color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
    }.shadow(color: .black.opacity(0.2), radius: 3, y: 1)
  }

  static func width(_ text: String) -> Double { min(240, ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium)]).width) + 2) }
  /// Where the words go: below the mark if there is room, otherwise above it, and always whole on the screen.
  static func label(_ m: Mark, in screen: CGSize) -> CGRect {
    let w = width(m.text) + 26, h = ceil((m.text as NSString).boundingRect(with: CGSize(width: width(m.text), height: 1000), options: .usesLineFragmentOrigin, attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium)]).height) + 16
    let gap = m.shape == "arrow" ? 54.0 : 10.0, below = m.ring.maxY + gap + h < screen.height - 90        // not over the Dock
    var x = m.shape == "arrow" ? (m.x + 40 + w < screen.width ? m.x + 30 : m.x - 30 - w) : m.x - w / 2
    x = min(max(x, 10), screen.width - w - 10)
    return CGRect(x: x, y: below ? m.ring.maxY + gap : max(34, m.ring.minY - gap - h), width: w, height: h)
  }
  /// From the words to the edge of the thing, in a gentle curve.
  static func ends(_ m: Mark, from label: CGRect) -> (CGPoint, CGPoint, CGPoint) {
    let below = label.minY > m.y, start = CGPoint(x: min(max(m.x, label.minX + 20), label.maxX - 20), y: below ? label.minY - 5 : label.maxY + 5)
    let end = CGPoint(x: m.x, y: below ? m.y + m.h / 2 + 5 : m.y - m.h / 2 - 5)
    return (start, CGPoint(x: end.x + (start.x - end.x) * 0.05, y: (start.y * 2 + end.y) / 3), end)
  }
  static func arrow(_ m: Mark, from label: CGRect) -> Path {
    let (start, bend, end) = ends(m, from: label)
    return Path { $0.move(to: start); $0.addQuadCurve(to: end, control: bend) }
  }
  static func head(_ m: Mark, from label: CGRect) -> Path {
    let (_, bend, end) = ends(m, from: label), angle = atan2(end.y - bend.y, end.x - bend.x)
    func wing(_ turn: Double) -> CGPoint { CGPoint(x: end.x - 13 * cos(angle + turn), y: end.y - 13 * sin(angle + turn)) }
    return Path { $0.move(to: wing(0.55)); $0.addLine(to: end); $0.addLine(to: wing(-0.55)) }
  }
}

#if !RENDER_ONLY
/// The see-through window for it. It lets every click through, and tells the AI's tools whether you have clicked the right place.
@MainActor final class Guide {
  let files: Files, sketch = Sketch(), panel: NSPanel
  var until = Date.distantFuture, seen = ""
  init(_ files: Files) {
    self.files = files
    panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.ignoresMouseEvents = true
    panel.level = .statusBar; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    panel.sharingType = ProcessInfo.processInfo.environment["OFFHAND_BUTTON_RECORDABLE"] == "1" ? .readOnly : .none
    panel.contentView = NSHostingView(rootView: Drawing(sketch: sketch))
    NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { _ in MainActor.assumeIsolated { self.clicked(NSEvent.mouseLocation) } }
  }
  func look() {
    if let m = Mark.read(files) {
      if m.id != seen { seen = m.id; show(m) }
      if !m.wait && Date() > until { files.remove("mark") }
    } else if sketch.mark != nil { hide() }
  }
  func show(_ m: Mark) {
    guard let screen = NSScreen.screens.first else { return }
    if panel.frame != screen.frame { panel.setFrame(screen.frame, display: true) }
    until = Date().addingTimeInterval(30)
    sketch.drawn = 0; sketch.mark = m; panel.orderFrontRegardless()
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { sketch.drawn = 1 }
    else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { withAnimation(.easeInOut(duration: 0.45)) { self.sketch.drawn = 1 } } }
  }
  func hide() { sketch.mark = nil; panel.orderOut(nil) }
  func clicked(_ p: NSPoint) {
    guard let m = sketch.mark, let screen = NSScreen.screens.first else { return }
    let inside = m.ring.contains(CGPoint(x: p.x, y: screen.frame.maxY - p.y))
    files.write("marked", files.text("marked") + "\n\(m.id) \(inside ? "in" : "out") \(Int(Date().timeIntervalSince1970 * 1000))\n")
    if inside { hide(); if !m.wait { files.remove("mark") } }
  }
}
#endif

#if JITTER
@MainActor enum Spot { static var button: CGRect? }
#endif

// MARK: - The panel on the screen

#if !RENDER_ONLY
/// Was this click or key made by the AI's tools? Then it isn't yours, and mustn't press or type anything here.
func isFromTools(_ event: NSEvent) -> Bool {
  guard let pid = event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID), pid > 0 else { return false }
  var name = [CChar](repeating: 0, count: 256)
  proc_name(pid_t(pid), &name, UInt32(name.count))
  let who = String(cString: name)
  return who == "osascript" || who.hasPrefix("elements-") || who == "System Events"
}

final class Panel: NSPanel {
  /// Only while you type into the field. A click on "Yes" must not take the keyboard away from the app that the AI is about to type into: the text
  /// went nowhere then, and the same question came again and again (26 December).
  var takesKeys = false
  override var canBecomeKey: Bool { takesKeys }
  override func sendEvent(_ event: NSEvent) {
    if [.leftMouseDown, .rightMouseDown, .keyDown].contains(event.type) && isFromTools(event) { return }
    super.sendEvent(event)
  }
}

/// Sees clicks and drags on the round button before SwiftUI does: a press opens the field, a drag moves the button.
final class Stage: NSHostingView<Corner> {
  weak var keeper: Keeper?
  var from: NSPoint?, moved = false
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  func onButton(_ event: NSEvent) -> Bool {
    let p = event.locationInWindow, edge = Look.room + Look.size / 2, m = rootView.model     // counted from the bottom left corner
    return hypot(p.x - (m.right ? edge : bounds.width - edge), p.y - (m.top ? bounds.height - edge : edge)) <= Look.size / 2
  }
  override func hitTest(_ point: NSPoint) -> NSView? {
    if let event = NSApp.currentEvent, [.leftMouseDown, .rightMouseDown].contains(event.type), onButton(event) { return self }
    return super.hitTest(point)
  }
  override func mouseDown(with event: NSEvent) {
    guard onButton(event) else { return super.mouseDown(with: event) }
    from = NSEvent.mouseLocation; moved = false
  }
  override func mouseDragged(with event: NSEvent) {
    guard let from, let keeper else { return super.mouseDragged(with: event) }
    let now = NSEvent.mouseLocation
    if moved || hypot(now.x - from.x, now.y - from.y) > 4 {
      moved = true
      keeper.move(by: NSSize(width: now.x - from.x, height: now.y - from.y)); self.from = now
    }
  }
  override func mouseUp(with event: NSEvent) {
    guard from != nil else { return super.mouseUp(with: event) }
    from = nil
    if moved { keeper?.keepPlace() } else { keeper?.press() }
  }
  override func rightMouseDown(with event: NSEvent) { if let menu = keeper?.menu() { NSMenu.popUpContextMenu(menu, with: event, for: self) } }
}

@MainActor final class Keeper: NSObject, NSWindowDelegate {
  let files: Files, launcher: pid_t, model = Model(), panel: Panel, stage: Stage, guide: Guide
  var anchor = NSPoint.zero                          // the bottom right corner of the round button
  var waiting: [Waiting] = [], since = Date.distantPast, asideUntil = Date.distantPast, told = "", ticks = 0, focus = false
  var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  var given: Act?, givenAt = Date.distantPast        // the action that you clicked last

  init(_ files: Files, _ launcher: pid_t) {
    self.files = files; self.launcher = launcher; guide = Guide(files)
    panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    stage = Stage(rootView: Corner(model: model))
    super.init()
    stage.keeper = self; panel.delegate = self
    panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
    panel.level = .statusBar; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    panel.sharingType = ProcessInfo.processInfo.environment["OFFHAND_BUTTON_RECORDABLE"] == "1" ? .readOnly : .none   // not in the AI's pictures
    panel.contentView = stage
    model.press = { [unowned self] in press() }
    model.submit = { [unowned self] in submit() }
    model.stop = { [unowned self] in stop() }
    model.answer = { [unowned self] words in waiting.append(Waiting(words: words, at: Date())); close() }
    model.act = { [unowned self] act in perform(act) }
    anchor = place(savedPlace())
    fit(); look()
    NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { _ in MainActor.assumeIsolated { self.fit() } }   // so that a quick click arrives
    let timer = Timer(timeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated { self.look() } }
    RunLoop.main.add(timer, forMode: .common)
  }

  // Where it is. The place is kept as the distance from the bottom right corner of the main screen.
  var screen: NSRect { (NSScreen.screens.first ?? NSScreen.main!).visibleFrame }
  func savedPlace() -> NSPoint {
    let n = files.text("../button-place").split(separator: " ").compactMap { Double($0) }
    return n.count == 2 ? NSPoint(x: n[0], y: n[1]) : NSPoint(x: 20, y: 20)
  }
  func place(_ gap: NSPoint) -> NSPoint {            // always whole on the screen
    NSPoint(x: min(max(screen.maxX - gap.x, screen.minX + Look.size), screen.maxX - 4), y: min(max(screen.minY + gap.y, screen.minY + 4), screen.maxY - Look.size - 4))
  }
  func move(by d: NSSize) { anchor = place(NSPoint(x: screen.maxX - anchor.x - d.width, y: anchor.y + d.height - screen.minY)); fit() }
  func keepPlace() { files.write("../button-place", "\(Int(screen.maxX - anchor.x)) \(Int(anchor.y - screen.minY))\n") }
  func fit() {
    let right = anchor.x - Look.size - Look.gap - Look.longest < screen.minX, top = anchor.y + Look.stage.height > screen.maxY
    if model.right != right { model.right = right }
    if model.top != top { model.top = top }
    let frame = NSRect(x: right ? anchor.x - Look.size - Look.room : anchor.x + Look.room - Look.stage.width,
                       y: top ? anchor.y + Look.size + Look.room - Look.stage.height : anchor.y - Look.room, width: Look.stage.width, height: Look.stage.height)
    if panel.frame != frame { panel.setFrame(frame, display: true) }
    let empty = !(passive ? [filled[0]] : filled).contains { $0.contains(NSEvent.mouseLocation) }
    if panel.ignoresMouseEvents != empty && from == nil { panel.ignoresMouseEvents = empty }   // the rest of the window is only air: clicks go through
    tellPlace()
  }
  /// What can be seen of the window: the button, and the text or field beside it. On the screen, from the bottom left corner.
  var filled: [NSRect] {
    let button = NSRect(x: anchor.x - Look.size, y: anchor.y, width: Look.size, height: Look.size), b = model.beside
    guard b != .zero, model.open || model.status.presents else { return [button] }
    let inset = Look.inset(b.height), y = model.top ? button.maxY - inset - b.height : button.minY + inset
    return [button, NSRect(x: model.right ? button.maxX + Look.gap : button.minX - Look.gap - b.width, y: y, width: b.width, height: b.height)]
  }
  /// While Offhand only listens, the bubble is there all the time and has nothing to click. What is under it can still be clicked.
  var passive: Bool { !model.open && model.status.mood == .listening && model.status.act == nil }
  var from: NSPoint? { stage.from }
  /// The AI's tools read this, so that a click there goes to what is underneath: x y width height, from the top left corner.
  func tellPlace() {
    let f = filled.dropFirst().reduce(filled[0]) { $0.union($1) }, top = NSScreen.screens.first?.frame.maxY ?? 0
    let now = panel.isVisible ? "\(getpid()) \(Int(f.minX)) \(Int(top - f.maxY)) \(Int(f.width)) \(Int(f.height))\n" : "\(getpid())\n"
    if now != told { told = now; files.write("button", now) }
  }

  func look() {
    ticks += 1; aim(); guide.look()
    let over = kill(launcher, 0) != 0 && !files.has("bye")          // "bye": a single task is done, and its last words stay for a moment
    if ticks % 10 == 0 && (over || ticks > 36000 && files.has("bye") || !FileManager.default.fileExists(atPath: files.dir)) { close(); exit(0) }
    // The AI wants to click right here: out of the way for a moment.
    if files.has("aside") { files.remove("aside"); asideUntil = Date().addingTimeInterval(1.5); close(); panel.orderOut(nil); tellPlace() }
    else if !panel.isVisible && Date() > asideUntil { panel.orderFrontRegardless(); tellPlace() }
    if !waiting.isEmpty { waiting = files.stillWanted(waiting) }
    if let next = waiting.first, files.send(next.words, at: next.at) { waiting.removeFirst() }
    // No flicker: thinking, working and answering take turns quickly, so each phase stays for a moment. The text is never late.
    var next = Status(files)
    if let act = given { if next.act == act && Date().timeIntervalSince(givenAt) < 3 { next.given = act } else { given = nil } }   // not taken after 3 seconds: you may try again
    let calm = [Mood.thinking, .working, .typing], old = model.status
    if next.mood != old.mood && calm.contains(next.mood) && calm.contains(old.mood) && Date().timeIntervalSince(since) < 0.8 { next.mood = old.mood }
    if next != old {
      let appears = next.presents != old.presents
      if next.mood != old.mood { since = Date() }
      if appears && !still { withAnimation(.easeInOut(duration: 0.15)) { model.status = next } } else { model.status = next }
    }
    fit()
  }

  // What you do with it.
  func press() { model.open ? close() : openField() }
  func openField() {
    model.open = true; fit()
    panel.takesKeys = true; panel.makeKeyAndOrderFront(nil)
    if !files.has("../listening") { files.write("../listening", "\(getpid())\n") }   // the AI's tools hold still while you type
    focus = true; aim()
  }
  /// The field is only there a moment after it was asked for, so this is tried until it works.
  func aim() {
    guard focus, model.open, let field = find(stage) else { return }
    focus = false; panel.makeFirstResponder(field)
    field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
  }
  func find(_ view: NSView) -> NSTextField? {
    if let f = view as? NSTextField, f.isEditable { return f }
    for v in view.subviews { if let f = find(v) { return f } }
    return nil
  }
  func close() {
    if files.text("../listening") == "\(getpid())" { files.remove("../listening") }
    panel.takesKeys = false
    guard model.open || panel.isKeyWindow else { return }
    model.open = false; fit()
    if panel.isKeyWindow { panel.orderOut(nil); if Date() > asideUntil { panel.orderFrontRegardless() } }   // gives the keyboard back
  }
  func submit() {
    let words = model.draft.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard !words.isEmpty else { return }
    model.draft = ""; waiting.append(Waiting(words: words, at: Date())); close()
  }
  func stop() { waiting = []; files.stop(); close() }
  /// A click on the action in the bubble. Each one counts once.
  func perform(_ act: Act) {
    guard given != act, Status(files).act == act else { return }     // the bubble may be a moment old
    switch act {
    case .stop: stop(); return
    case .done(let id): guard files.done(id) else { return }
    case .turnOff: files.listen(false)                 // only ever off, however often
    case .unwatch: waiting.append(Waiting(words: "/watch stop", at: Date()))
    case .take(let o): waiting.append(Waiting(words: "/\(o.kind.rawValue) \(o.id)", at: Date(), offer: o))
    }
    given = act; givenAt = Date(); look()
  }
  func windowDidResignKey(_ notification: Notification) { close() }     // you clicked somewhere else; what you typed is kept

  func menu() -> NSMenu {
    let menu = NSMenu(); menu.autoenablesItems = false
    func add(_ title: String, _ action: Selector, _ on: Bool = true) { let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self; i.isEnabled = on; menu.addItem(i) }
    if model.status.listening { add("Stop Listening", #selector(deaf)) } else { add("Listen Hands-Free", #selector(listen)) }
    add("Stop Task", #selector(stopTask), model.status.busy)
    add("New Conversation", #selector(fresh), !model.status.busy)
    menu.addItem(.separator())
    add("Restart Offhand", #selector(restart), !model.status.busy)
    add("Quit Offhand", #selector(quit), !model.status.busy)
    return menu
  }
  @objc func listen() { files.listen(true) }
  @objc func deaf() { files.listen(false) }
  @objc func stopTask() { stop() }
  @objc func fresh() { waiting.append(Waiting(words: "/new", at: Date())) }
  @objc func restart() { waiting.append(Waiting(words: "/restart", at: Date())) }
  @objc func quit() { waiting.append(Waiting(words: "/quit", at: Date())) }
}
#endif

// MARK: - Start

@main struct Main {
  @MainActor static func main() {
    let arguments = Array(CommandLine.arguments.dropFirst()), app = NSApplication.shared
    if arguments.first == "--do", let dir = arguments.last {
      let files = Files(dir: dir)
      switch arguments[1] {
      case "stop": files.stop()
      case "listen": files.listen(true)
      case "deaf": files.listen(false)
      case "done": print(files.done(arguments[2]) ? "done" : "nothing to do")
      case "act": print(Status(files).act?.label ?? "none")
      case "offer":                                    // is a click on this offer still wanted?
        let words = arguments[2].split(separator: " ").map(String.init), offer = Offer(kind: .init(rawValue: words[0])!, id: words[1])
        print(files.stillWanted([Waiting(words: "", at: Date(), offer: offer)]).isEmpty ? "over" : "wanted")
      case "wanted":                                   // seconds ago: what of this is still wanted?
        print(files.stillWanted(arguments[2].split(separator: " ").map { Waiting(words: String($0), at: Date().addingTimeInterval(-(Double($0) ?? 0))) }).map(\.words).joined(separator: " "))
      default: print(files.send(arguments[2]) ? "sent" : "waits")
      }
      return
    }
    #if RENDER_ONLY
    if arguments.first == "--board" { app.setActivationPolicy(.prohibited); board(arguments); return }
    #endif
    if arguments.first == "--render" { app.setActivationPolicy(.prohibited); render(arguments); return }
    if arguments.first == "--sketch" { app.setActivationPolicy(.prohibited); sketch(arguments); return }
    #if RENDER_ONLY
    print("This build can't show the button."); exit(3)
    #else
    if !(ProcessInfo.processInfo.environment["OFFHAND_LISTEN_TEST"] ?? "").isEmpty { print("REFUSED: a test wanted to show the button"); exit(3) }
    guard arguments.count == 2, let launcher = pid_t(arguments[1]) else { print("usage: button RUN_DIR LAUNCHER_PID"); exit(2) }
    app.setActivationPolicy(.accessory)               // no icon in the Dock
    #if DEMO                                          // only in a test build: light or dark, whatever the Mac is set to
    if let look = ProcessInfo.processInfo.environment["OFFHAND_LOOK"] { app.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
    #endif
    let menu = NSMenu(), edit = NSMenuItem(), items = NSMenu()      // so that Cmd+V and the like work in the field
    for (title, action, key) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] { items.addItem(withTitle: title, action: action, keyEquivalent: key) }
    edit.submenu = items; menu.addItem(edit); app.mainMenu = menu
    let keeper = Keeper(Files(dir: arguments[0]), launcher)
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      if event.keyCode == 53 { MainActor.assumeIsolated { keeper.close() }; return nil }     // Esc
      return event
    }
    #if JITTER                                        // only in a test build: does the button hold still while the text changes?
    var seen: [String: Int] = [:], order: [String] = [], began = Date(), step = 0
    let run = keeper.files
    let texts = ["Opening Safari", "I opened YouTube, and the first jazz video is playing.", "(1/2) In 1783, Louis-Sébastien Lenormand demonstrated a parachute by jumping from a tower in France. He wanted to help people escape from burning buildings.", "(2/2) Done.", "", "Yes."]
    Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in MainActor.assumeIsolated {
      let t = Date().timeIntervalSince(began)
      if t > 0.6 + Double(step) * 0.7 {
        if step >= 12 { print("places of the button: \(order.map { "\($0) (\(seen[$0]!))" }.joined(separator: ", "))"); exit(0) }
        run.write("busy", "1"); run.write("phase", ["working", "typing", "thinking"][step % 3]); run.write("said", texts[step % texts.count]); step += 1
      }
      if t > 0.5, let f = Spot.button {
        let at = "\(Int((keeper.panel.frame.minX + f.minX).rounded())),\(Int((keeper.panel.frame.maxY - f.maxY).rounded()))"
        if seen[at] == nil { order.append(at) }
        seen[at, default: 0] += 1
      }
    } }
    #endif
    #if PROBE                                         // only in a test build: opens the field, types, sends, and says how it went
    func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }
    func after(_ s: Double, _ what: @escaping @MainActor () -> Void) { Timer.scheduledTimer(withTimeInterval: s, repeats: false) { _ in MainActor.assumeIsolated { what() } } }
    let before = front()
    after(1.0) { keeper.press() }
    after(1.4) {
      let editor = keeper.panel.firstResponder as? NSTextView
      editor?.insertText("open Notes", replacementRange: NSRange(location: NSNotFound, length: 0))
      print("keyboard: \(keeper.panel.isKeyWindow), field: \(editor != nil), text: \(keeper.model.draft), tools hold still: \(keeper.files.has("../listening")), front stays: \(front() == before)")
    }
    after(1.6) { keeper.submit() }
    after(2.1) { print("sent: \(keeper.files.text("voice-task")), closed: \(!keeper.model.open), keyboard back: \(!keeper.panel.isKeyWindow), tools go on: \(!keeper.files.has("../listening")), front stays: \(front() == before)"); exit(0) }
    #endif
    #if CLICKS                                        // only in a test build: clicks on each action, made up inside this program. Your mouse and keyboard aren't used
    let r = keeper.files
    var row: [() -> Void] = [], keys = false, front = false
    func click(_ fromHand: Double, _ up: Double, twice: Bool = false) {      // so far to the left of the bubble's edge, and above the middle of the hand
      let at = NSPoint(x: keeper.panel.frame.width - Look.room - Look.size - Look.gap - fromHand, y: Look.room + Look.size / 2 + up)
      for _ in 0..<(twice ? 2 : 1) { for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        app.postEvent(NSEvent.mouseEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: keeper.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
      } }
    }
    func clean() { for f in (try? FileManager.default.contentsOfDirectory(atPath: r.dir)) ?? [] where f != "button" { r.remove(f) } }
    func step(_ name: String, _ files: [String: String], _ press: @escaping () -> Void, _ said: @escaping () -> String) {
      row.append { clean(); for (f, s) in files { r.write(f, s) } }
      row.append { press() }
      row.append { print("\(name): \(said().replacingOccurrences(of: "\n", with: " | "))") }
    }
    step("Stop", ["busy": "1", "phase": "working", "said": "Opening Safari"], { click(30, 0) }) { r.text("STOP") }
    step("Only the wheel, no bubble", ["busy": "1", "phase": "thinking"], { click(30, 0) }) { "STOP is there: \(r.has("STOP"))" }
    step("Done", ["busy": "1", "phase": "showing", "mark": #"{"id":"7-1","shape":"circle","x":300,"y":300,"w":60,"h":26,"text":"Select the ticket","wait":true}"#], { click(30, 0) }) { r.text("marked").split(separator: " ").prefix(2).joined(separator: " ") + ", then: " + keeper.model.status.note.title }
    step("Resume", ["STOP": "paused after 40 steps", "resume": "71"], { click(36, 0, twice: true) }) { r.text("voice-task") + ", waiting: \(keeper.waiting.count)" }
    step("Turn Off", ["said": "■ Stopped: you said \"stop\"", "sign": "🎤 Listening", "hands-free": "on"], { click(36, 0, twice: true) }) { r.text("listen.request") }
    step("Retry", ["retry": "72\tNo connection to Claude\tCheck the internet."], { click(30, 0) }) { r.text("voice-task") }
    step("Stop waiting", ["watching": "Waiting for the download", "sign": "🎤 Listening", "hands-free": "on"], { click(30, 0, twice: true) }) { r.text("voice-task") + ", waiting: \(keeper.waiting.count)" }
    step("Just this time", ["busy": "1", "phase": "working", "question": "check\tnormal commands\nCan I run “ls” in Terminal?"], { click(230, -3) }) { r.text("voice-task") }
    step("Always", ["busy": "1", "phase": "working", "question": "check\tnormal commands\nCan I run “ls” in Terminal?"], { click(166, -3) }) { r.text("voice-task") }
    step("beside the button", ["busy": "1", "phase": "thinking"], { click(120, 0) }) { "STOP is there: \(r.has("STOP"))" }
    Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in MainActor.assumeIsolated { if keeper.panel.isKeyWindow { keys = true }; if app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() { front = true } } }
    Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { _ in MainActor.assumeIsolated {
      if row.isEmpty { print("took the keyboard: \(keys), came to the front: \(front)"); exit(0) }
      row.removeFirst()()
    } }
    #endif
    // Not app.run(): that would put this in front of the app you're in. The listening box does it the same way.
    while true {
      if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.1), inMode: .default, dequeue: true) { app.sendEvent(event) }
      app.updateWindows()
    }
    #endif
  }

  /// Draws a mark over a made-up window, for tests:  button --sketch FILE.png RUN_DIR [dark]
  @MainActor static func sketch(_ arguments: [String]) {
    let dark = arguments.contains("dark"), s = Sketch(); s.mark = Mark.read(Files(dir: arguments[2])); s.drawn = 1
    let scene = ZStack(alignment: .topLeading) {
      dark ? Color(white: 0.10) : Color(red: 0.86, green: 0.89, blue: 0.94)
      RoundedRectangle(cornerRadius: 12).fill(dark ? Color(white: 0.17) : .white).frame(width: 470, height: 300).offset(x: 65, y: 34)
      ForEach(0..<4) { i in RoundedRectangle(cornerRadius: 6).fill(Color.gray.opacity(0.28)).frame(width: 110, height: 26).offset(x: 85, y: 64 + Double(i) * 44) }
      RoundedRectangle(cornerRadius: 6).fill(Color.gray.opacity(0.16)).frame(width: 290, height: 210).offset(x: 225, y: 64)
      Drawing(sketch: s)
    }.frame(width: 600, height: 420)
    picture(scene, dark, to: arguments[1])
  }
  @MainActor static func picture<V: View>(_ scene: V, _ dark: Bool, contrast: Bool = false, to file: String) {
    let view = NSHostingView(rootView: scene.environment(\._colorSchemeContrast, contrast ? .increased : .standard))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: [.borderless], backing: .buffered, defer: true)   // never shown
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = view; view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    guard let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
    view.cacheDisplay(in: view.bounds, to: picture)
    try? picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
  }

  /// Draws it on a piece of a quiet desktop.
  @MainActor static func render(_ arguments: [String]) {
    let model = Model(), dark = arguments.contains("dark")
    model.status = Status(Files(dir: arguments[2])); model.open = arguments.contains("open"); model.right = arguments.contains("right"); model.top = arguments.contains("top")
    if arguments.count > 3, let words = arguments.dropFirst(3).last, !["dark", "open", "right", "top", "contrast"].contains(words) { model.draft = words }
    let scene = Corner(model: model).frame(width: 400, height: 240, alignment: Alignment(horizontal: model.right ? .leading : .trailing, vertical: model.top ? .top : .bottom))
      .background(dark ? Color(red: 0.075, green: 0.075, blue: 0.082) : Color(white: 0.93))
    picture(scene, dark, contrast: arguments.contains("contrast"), to: arguments[1])
  }
}

#if RENDER_ONLY
// Six states, each from a run folder like a real one, at the same places and in the same size as on the approved picture (1536 × 1024).
extension Main {
  @MainActor static func board(_ arguments: [String]) {
    let dark = arguments.contains("dark"), k = 112 / Look.size, dirs = arguments.dropFirst(2).filter { $0 != "dark" }
    let middles = [CGPoint(x: 648.5, y: 212.5), CGPoint(x: 1383, y: 212.5), CGPoint(x: 648.5, y: 492.5), CGPoint(x: 1384.5, y: 492.5), CGPoint(x: 648.5, y: 792), CGPoint(x: 1385, y: 792)]
    let scene = ZStack(alignment: .topLeading) {
      dark ? Color(red: 0.071, green: 0.071, blue: 0.078) : Color(white: 0.93)
      ForEach(Array(zip(dirs, middles).enumerated()), id: \.offset) { _, one in
        let model = { () -> Model in let m = Model(); m.status = Status(Files(dir: one.0)); return m }()
        Corner(model: model).frame(width: Look.stage.width, height: Look.stage.height)
          .offset(x: one.1.x / k + Look.size / 2 + Look.room - Look.stage.width, y: one.1.y / k + Look.size / 2 + Look.room - Look.stage.height)
      }
    }.frame(width: 1536 / k, height: 1024 / k)
    let renderer = ImageRenderer(content: scene.environment(\.colorScheme, dark ? .dark : .light)); renderer.scale = k
    guard let image = renderer.cgImage, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
    try? data.write(to: URL(fileURLWithPath: arguments[1]))
  }
}
#endif
