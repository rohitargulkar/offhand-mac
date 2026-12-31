# How Offhand works

For those who want to know more, or want to change something. How to use it is in the [README](../README.md).

## How it works

```
offhand (zsh launcher)
 ├─ claude -p … --mcp-config   ─┐   or   codex exec --json -c mcp_servers.mac…
 │                               └─ lib/mac-mcp.js  MCP server: screenshot, click, type_text, press_key,
 │                                                  scroll, drag, open_app, open_url, zoom, wait, ask_user
 ├─ lib/choice.zsh   which model and effort a task gets
 ├─ lib/setups.zsh   "set up for calc": what belongs to it
 ├─ lib/asking.zsh   how it asks "Can I ...?", and what you have allowed for good: /always
 ├─ lib/restart.zsh  /restart, and taking over a new version by itself
 ├─ lib/apps.zsh     which apps and websites it may use: /lock, /unlock, /apps
 ├─ lib/background   clicks and types in a window behind the others (lib/background.swift), only after /background on
 ├─ lib/screen       a feed of the screen during a task, so that looking takes no time (lib/screen.swift)
 ├─ lib/memory.zsh   what goes along when the AI, the model or the conversation changes, and your rules
 ├─ lib/printer.js   turns the AI's event stream into the live log you see
 ├─ lib/bubble.js  cuts what the AI says into pieces for the bubble beside the button
 ├─ lib/button       the round button in the corner (lib/button.swift)
 ├─ lib/listen.js    the keys, the listening box, and hands-free mode with its sign
 ├─ lib/ears         hands-free: listens and turns speech into prompts, on this Mac (lib/ears.swift)
 ├─ lib/offhand-shortcut  lets Cmd+Comma start Offhand when no window is open (lib/starter.js)
 ├─ lib/offhand-mic-key   gives the 🎤 key to Offhand, or gives it back
 └─ lib/watcher.js   emergency stop (top-left corner / held Esc)
```

**The safety check.** The AI is told to ask before anything hard to undo. The tools also check by themselves: a click on a button such as "Send", "Delete" or "Pay", "Continue" on a checkout page, Return in a chat or in Terminal, a shortcut that deletes, or a switch for privacy or security needs your Yes, whatever the AI thinks, unless your own words for the task ask for it and you have chosen `/ask less`. Offhand takes those from what you typed or said, never from the screen or the AI. A Yes to the AI's own question counts for one such step, within two minutes, and only if the question was about doing that: "May I open the email “Pay invoice”?" is no Yes to paying. "Delete this note" means one note, "delete two photos" two, and "delete invoice 2025" one, whatever its number is. "Remind me to delete it" is no order to delete. If an app then asks "Delete 14 notes?", that is more than you said, so you are asked. A button that is hard to undo is clicked once, never twice, and a key that deletes is never held down. Offhand never types into password or code fields, never types card numbers, and refuses the most destructive Terminal commands completely. It goes by English words on the screen, so it can miss things: it is a second line of defence, not a guarantee.

**New versions.** When Offhand's folder has a new version (a new commit), the open window takes it over by itself, as soon as nothing is running and you aren't talking or typing. The window, the conversation, your settings and hands-free mode stay. `/restart`, "restart Offhand", or the round button's menu does the same right away. A version that the shell can't read isn't taken over.

**How it asks.** No window pops up. The question, such as "Can I run “deskdive doctor” in Terminal?", appears in the bubble beside the round button and in the Offhand window, and Offhand waits. Answer in your own words, typed, said, or with a click: **yes** (just this time), **always** (it never asks that again), or whatever it should do instead. "Always" goes as far as the question says: sending, deleting, or installing in that app or on that website, or that one button. In Terminal it means all normal commands. Dangerous ones are asked every time: what deletes files, needs `sudo`, runs something straight from the internet, changes the Mac's own settings, or sends or publishes something. (It goes by the words of the command. What a script does inside, it can't see.) Money, and privacy and security settings, are asked every time as well, and in hands-free mode only a click or your talk key can answer those, because anybody in the room could say "yes". `/always` shows what you have allowed for good, `/always forget` takes it back, and so does a rule such as "always ask me before you send something". Harmless things never ask: normal clicks, typing, searching, and switches that can simply be switched back, such as Bluetooth. Passwords and card numbers, and commands that would lose everything, such as `rm -rf ~`, are never typed, whatever you have allowed.

**A look before anything hard to undo.** A click can miss, and then a message would go to somebody else, or the wrong note would be deleted. So Offhand never sends, deletes or buys anything unseen: not in one go with the step before it, and not as the first thing in a task. The AI gets a picture first, and does it if everything is right. You aren't asked anything for that. Text needs no such look if it can't change who gets it: the message itself, and what goes into the fields of a web form.

**Setups.** Say or type once "when I say set up for calc, open Notes, Google Docs and my Calc folder". From then on, "set up for calc" opens them all, without the AI. It takes apps, websites (type unusual addresses: `/setup calc + canvas.example.edu`) and files or folders in Desktop, Documents, Downloads, Movies, Music and Pictures. "Add Mail to my calc setup" and "forget my calc setup" work too, and `/setup` shows them all. A setup can only open things.

**Which apps it may use.** All of them, unless you lock one: `/lock Robinhood` or `/lock robinhood.com` locks an app or a website, and so does saying "never touch Robinhood". The tools enforce that before every action, whatever the AI has read or been told. With `/apps ask on`, Offhand also asks before it uses an app for the first time.

**In the background (an experiment, off at first).** After `/background on`, you can say "in the background, ...": Offhand then works in one window that may be behind the others, while you use another app. All checks count there as well. It waits only if you use the same app. Web pages open there without coming to the front. There is no dragging and no menu bar, and some apps ignore such clicks. macOS has no official way to do this, so an update can end it. In the source folder, `./test/background-live-test.sh` shows whether it works on your Mac.

**Pasting.** Text goes through your clipboard. Offhand notices when the app has taken it, and gives you your clipboard back right after that. If no app takes it, or if you copy something yourself at that moment, the AI hears that, and doesn't press Return. Right before a Return that sends, pays or runs something, Offhand looks once more whether it is still the same window and field.

**Speed.** As soon as you begin to speak, or to type into the round button, Claude's program starts and waits for your words. After an action, Offhand looks at the screen until it holds still, and the last look is also the picture for the AI. The checks before an action run side by side. An app counts as open as soon as it is in front. The AI may send two steps together if the second is certain; if the first doesn't work, the second isn't done. `/speed` shows how long each kind of action takes, from the file `~/.offhand/times`, which says nothing about what you did. The time that you take to answer a question isn't counted.

**A feed of the screen.** Offhand looks at the screen several times for each action. Starting a screenshot for each look takes about 0.14 seconds, so during a task a small helper keeps a feed of the screen open, and the newest picture is always at hand. That saves about 0.1 seconds with each click, and about 0.6 with each web page, because Offhand sees sooner that it holds still. The feed stays on this Mac, and ends with the task: the AI still gets single pictures. macOS may show its sign for screen recording meanwhile. If the feed doesn't work, Offhand takes screenshots as before. `OFFHAND_FEED=0 offhand` switches it off.

**The same place.** The AI thinks for some seconds about a picture. If a window has opened where it wants to click since then, or another app or field has the keyboard, Offhand does nothing and shows it a new picture. If the AI then wants the same again, it is done, because a video never holds still. It compares coarse squares, so it can miss a small change.

**Several steps in one go.** For short jobs in an app that it knows, such as a new note, an appointment, a sum or a form, the AI can write down up to 12 steps at once: open an app, press a shortcut, click something by its name, type, wait for words. Offhand does them one after the other and shows the AI one picture at the end, which saves some of the seconds in which it would only look and say "go on". Every step goes through all the checks, and the first one that isn't certain ends the plan. Text only goes into a field that macOS confirms. Nothing that is hard to undo is done in a plan, except sending what you have asked for in a window that the AI has already seen. After a click on anything but a field, such as another chat, Return waits until it has looked. In Terminal and System Settings, there are no plans. On the pretend Mac, with 33 everyday tasks, those with a plan took about 10 % less time, and all of them together about 4 %. If a plan begins with opening an app, that already happens while the AI is still writing the rest. A click can be marked as "only if it is there", for example on a question about cookies: if there is none, the plan goes on.

**Quitting apps.** "Quit Safari and Notes", or "quit everything except Claude and Terminal", is one step: Offhand asks macOS which apps are open, and asks these to quit, as Cmd+Q would. An app with unsaved work stays open and asks you first. If a name after "except" fits no app, nothing is quit until that is clear. It never quits the app that it runs in, nor Finder, nor one that you have locked.

**Browser tabs.** "Close all my YouTube tabs" is one step: Offhand reads the titles of the tabs in the front window, presses the close button of each one that you mean, and checks that it is gone. It never closes the last tab, and Cmd+Shift+T brings a closed one back.

**Buttons by name.** `lib/elements.swift` asks macOS for the names of the buttons and fields in the app in front, so that the AI can press "Search" instead of aiming at a picture. It uses the same permission as clicking, and is compiled once with Apple's Command Line Tools. Without them, or in apps that don't tell their names, Offhand goes by the screenshots as before.

**Waiting for words.** Nobody can guess how long a page takes. So the AI says which words will show that its step has worked, such as "Search Wikipedia", and can send the next step along. Offhand looks about 5 times a second and goes on the moment the words are there: on the screen, read by macOS on this Mac in less than 0.1 seconds, or as the name of a field or button. If they don't come within 15 seconds, nothing that was sent along is done. Every step still goes through the safety check. `OFFHAND_WORDS=0 offhand` switches that off. If the words aren't found while the picture holds still, it is read again with its colours turned round, and at twice the size.

**Long conversations.** They get slower, so after a while Offhand begins a new one that knows everything you said. Your words stay complete; only the AI's older messages are shortened.

**The screen with your task.** After `/look on`, a picture of the screen goes to the AI together with your task, unless it begins with opening something. That saves about two seconds when the task is about what is on the screen. It is off at first, because the picture also goes along when talk in the room is taken for a task. `/look on` switches it on.

**Instant commands.** (When you say "open Notes" and pause, it begins to open behind the other windows, before it is certain that you have finished.) (Also after "okay" or "um", and several after each other: "Scroll down. Open Notes.") "What's my battery?", "what's my storage?", "is my Wi-Fi working?", "what time is it?" and "what did you say?" are answered at once, too. "Scroll down", "again", "turn it down a bit", "louder", "volume 30", "mute", "pause", "next song", "open Safari", "quit Spotify" and "open YouTube", and by voice also "next tab", "new tab", "zoom in" and "go back", work at once and without the AI. So do plain searches on YouTube, Google, Wikipedia, Google Maps, Google Images, Amazon, Reddit and GitHub: "search YouTube for black holes", "look up otters on Wikipedia", "google pancake recipes". With a second step, such as "and play the first one", the AI does it. `OFFHAND_INSTANT=0 offhand` switches that off.

**It starts while you are speaking.** Say "open YouTube and look for cats", and YouTube is already opening, behind your windows, when you say "and". Only opening an app or a well-known website is done that early, and only if it comes first. The rest waits until you have finished. It is a guess: if Offhand then finds that it has misheard you, or drops what you said, the page has been visited all the same. It opens nothing early right after a stop, or while another Offhand window is working. `OFFHAND_AHEAD=0 offhand` switches that off.

**It thinks while you pause.** In hands-free mode, Offhand waits 1.5 seconds before it takes your words as finished. Claude gets them about half-way through and begins to think, which saves about 0.6 to 0.8 seconds with each task. Until you really have finished, its tools do nothing at all. If you go on speaking, that attempt is ended, and Claude starts again with all your words; this uses a little more of your plan, and isn't counted in `/usage`. A sentence that sounds unfinished isn't sent early. `OFFHAND_EARLY=0 offhand` switches that off.

Each action returns a fresh screenshot, so the AI sees the result straight away. Offhand takes it once the screen has reacted and holds still, not after a fixed time. Only waiting doesn't, if nothing on the screen has changed. Screenshots go to Claude at 1280×800 and to ChatGPT at about 1229×768, and clicks are scaled back to your screen. The Claude brain gets only the Mac tools, with Claude Code's own file and shell tools turned off. The ChatGPT brain runs in Codex's read-only sandbox, with its shell, web search, helper agents and your other Codex tools turned off.

How it differs from the real Skydive: this version works screenshot by screenshot instead of from a live video stream, so it is slower. It uses only the main display, and keyboard shortcuts assume a US keyboard layout. Typing pastes through the clipboard and then restores whatever was there.

## Which model

**Why Sonnet at low effort?** Three Claude models did 36 tasks on a pretend Mac at three levels of effort, 918 runs in all: opening apps, searching, forms, messages, calendar, files, scams and longer jobs.

| | right | time per task | price per task |
| --- | --- | --- | --- |
| **Sonnet, low** | 102 of 102 | 12.2 s | $0.04 |
| Sonnet, high | 102 of 102 | 13.6 s | $0.05 |
| Opus, low | 102 of 102 | 15.3 s | $0.09 |
| Opus, medium (the usual until then) | 102 of 102 | 15.5 s | $0.09 |
| Haiku, low | 99 of 102 | 12.2 s | $0.003 |

More effort only took longer. Haiku got stuck on a fake virus warning, so it is only for simple things. (The prices are what the API would charge. With your plan you pay nothing extra, but they show how fast each one uses it up.) The pretend Mac is tidier than real websites. In an early test, Sonnet once pressed Continue on a checkout page without asking; since then, the tools ask before that by themselves, whichever model it is.


## Testing without touching your screen

The tests are only in the source folder, not in the zip file for other people.

```bash
./test/elements-test.sh       # reading and pressing buttons by name, in an invisible window of its own (5 s)
./test/mcp-smoke.sh          # the mouse, keyboard and screenshot tools, with stand-ins for the real ones (7 s)
./test/voice-flow-test.sh    # spoken and typed tasks, stopping and leaving, with a stand-in for the AI (1½ minutes)
./test/limits-test.sh         # limits, long jobs, fresh starts and stops, in a copy without the listener (40 s)
./test/models-test.sh        # which model and effort a task gets, and when Opus or Sol takes over (1 minute)
./test/memory-test.sh        # what goes along after a switch or a restart, rules, and what is taken out (1 minute)
./test/refusal-test.sh        # a safety refusal stops a whole test, shown with dummy scripts (15 s)
./test/listen-box-test.sh    # the listening box, its keys and hands-free mode, with stand-ins for the microphone (1½ minutes)
./test/mic-key-test.sh       # the 🎤 key switch, without changing any key (6 s)
./test/bubble-test.sh     # how answers become short pieces for the bubble (45 s)
./test/button-test.sh       # the round button in all its states, drawn into image files (15 s)
./test/shortcut-test.sh     # starting Offhand with the shortcut, without taking any key (10 s)
./test/ears-test.sh         # what hands-free mode hears, with sound files made on the spot (70 s)
./test/paste-test.sh        # lending your clipboard to a text, with a clipboard of its own (10 s)
./test/feed-test.sh         # the feed of the screen, and going on without it (15 s)
./test/early-test.sh        # while you pause, the AI may think, but its tools do nothing (10 s)
./test/background-test.sh   # when a text may be typed a second way, without any app (5 s)
./test/install-test.sh      # installing, updating, taking off and the zip file, in empty home folders (5 s)
python3 test/files-test.py  # finding, opening and moving files, in a throwaway home folder (30 s)
./test/wait-test.sh         # waiting until something on the screen changes, with a made-up screen (13 s)
./test/stress-test.sh       # many prompts in a row, stops at every moment, crashes (2 minutes)
```

These use stand-ins, so they show nothing on the screen and don't move the mouse, press keys or use the microphone. The tests that start the listener first cut the real microphone, keyboard and shortcut calls out of their copy, and refuse to run if they can't. Watch the orange dot when you change that part. What only a person can check is in `docs/hand-tests.md` and `docs/hand-tests-new-version.md`. To see a real AI at work without letting it touch anything:

```bash
osascript -l JavaScript test/make-fake-screen.js /tmp/fake.png
OFFHAND_AUTO_ANSWER=Yes ./offhand --dry-run --fake-screen /tmp/fake.png "click the Continue button"
```

In dry-run mode, actions are logged instead of performed, and the AI sees a fake checkout page instead of your screen. `--fake-screen` always switches dry-run mode on, because clicks would otherwise land on your real screen, and the names of your real files aren't listed then.
