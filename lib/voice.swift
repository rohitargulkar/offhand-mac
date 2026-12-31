// Offhand's voice: says answers aloud, with macOS's own voices, on this Mac. lib/listen.js starts it when it is first needed.
//   voice [--file AUDIO]     with a file, the words go there instead of the loudspeakers (for tests)
//   commands  say TEXT, quiet (at once), sound (a soft one: "I have heard you"), bell (something that you waited for has happened), voice NAME, quit. The end of the input ends it, too.
//   events    ready NAME, begins, ends, said SECONDS (only with a file)
import AVFoundation
import AppKit

let ENV = ProcessInfo.processInfo.environment
func tell(_ line: String) { fputs(line + "\n", stdout); fflush(stdout) }

/// The best voice that is on this Mac. The good ones are a free download: System Settings > Accessibility > Spoken Content > System voice > Manage Voices.
func best(_ wanted: String) -> AVSpeechSynthesisVoice? {
  let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
  if !wanted.isEmpty, let named = all.filter({ $0.name.lowercased().hasPrefix(wanted.lowercased()) }).max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return named }
  let good = all.filter { $0.quality != .default }
  func rank(_ v: AVSpeechSynthesisVoice) -> Int { v.quality.rawValue * 10 + (v.language == "en-US" ? 1 : 0) }
  return good.max { rank($0) < rank($1) } ?? AVSpeechSynthesisVoice(language: "en-US")
}

final class Voice: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {   // everything in it happens on the main thread
  private let mouth = AVSpeechSynthesizer(), file: String?
  private var voice: AVSpeechSynthesisVoice?, now: AVSpeechUtterance?, frames = 0.0
  init(file: String?, name: String) { self.file = file; voice = best(name); super.init(); mouth.delegate = self; tell("ready\t\(voice?.name ?? "none")") }
  func use(_ name: String) { voice = best(name); tell("ready\t\(voice?.name ?? "none")") }

  func say(_ text: String) {
    quiet()
    let words = AVSpeechUtterance(string: text)
    words.voice = voice; words.rate = AVSpeechUtteranceDefaultSpeechRate * 1.06
    now = words
    guard let file else { return mouth.speak(words) }
    var out: AVAudioFile?
    frames = 0; tell("begins")
    mouth.write(words) { [weak self] buffer in
      guard let self, let sound = buffer as? AVAudioPCMBuffer, sound.frameLength > 0, self.now === words else { return }
      if out == nil { out = try? AVAudioFile(forWriting: URL(fileURLWithPath: file), settings: sound.format.settings, commonFormat: sound.format.commonFormat, interleaved: sound.format.isInterleaved) }
      try? out?.write(from: sound); self.frames += Double(sound.frameLength) / sound.format.sampleRate
    }
  }
  func quiet() {
    guard now != nil else { return }
    now = nil; mouth.stopSpeaking(at: .immediate); tell("ends")
  }
  func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { if u === now, file == nil { tell("begins") } }
  func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
    guard u === now else { return }
    now = nil; if file != nil { tell(String(format: "said\t%.1f", frames)) }; tell("ends")
  }
}

@main struct Main {
  static func main() {
    signal(SIGPIPE, SIG_IGN)
    var args = Array(CommandLine.arguments.dropFirst()), file: String?
    if args.first == "--file", args.count > 1 { file = args[1]; args.removeFirst(2) }
    // A test never makes a sound on the real Mac.
    if file == nil, ENV["OFFHAND_LISTEN_TEST"] != nil { tell("REFUSED: a test wanted to use the real loudspeakers."); exit(3) }
    let voice = Voice(file: file, name: args.first ?? "")
    let tick = NSSound(named: "Tink"), bell = NSSound(named: "Glass"); tick?.volume = 0.25; bell?.volume = 0.6
    Thread.detachNewThread {
      while let line = readLine() {
        let part = line.split(separator: " ", maxSplits: 1).map(String.init)
        DispatchQueue.main.async {
          switch part.first ?? "" {
          case "say": if part.count > 1 { voice.say(part[1]) }
          case "quiet": voice.quiet()
          case "voice": voice.use(part.count > 1 ? part[1] : "")
          case "sound": if file == nil { tick?.stop(); tick?.play() } else { tell("sounds") }
          case "bell": if file == nil { bell?.stop(); bell?.play() } else { tell("rings") }
          case "quit": exit(0)
          default: break
          }
        }
      }
      exit(0)
    }
    RunLoop.main.run()
  }
}
