# Offhand

You tell it what to do, and an AI looks at your Mac's screen and uses the mouse and keyboard to do it. It is made in the spirit of ChatGPT Skydive, and isn't made by OpenAI, Anthropic or Apple.

This is the Mac version. For Windows, see [offhand-windows](https://github.com/rohitargulkar/offhand-windows).

It runs on an AI account you already have, through that company's own command-line tool:

| Brain | Signs in with | Comes from |
| --- | --- | --- |
| **Claude** (default) | your own claude.ai account with a paid plan | the `claude` CLI ([Claude Code](https://code.claude.com/docs/en/setup)) |
| **ChatGPT** (`--gpt`) | your own ChatGPT account | the `codex` CLI built into the [ChatGPT Mac app](https://chatgpt.com/download), or installed by itself |

You install and sign in to these yourself, with the company's own program. Offhand never sees your password or login. There is no extra billing: tasks count against your plan's normal usage limits. If your account comes from a school or an employer, their rules apply and they can see usage.

**With an API key instead:** Offhand ignores any API keys set in your Terminal, because the tools would otherwise use them and send you a bill. If that is what you want, set `OFFHAND_USE_API_KEY=1` together with `ANTHROPIC_API_KEY`. Then every task costs money.

## Install

You need macOS 26 or newer (on macOS 15, everything works except hands-free listening), and Apple's free Command Line Tools, which the installer gets for you. So far, Offhand has only been tried on macOS 27, on a Mac with an Apple chip.

1. **[Download Offhand](https://github.com/rohitargulkar/offhand-mac/archive/refs/heads/main.zip)** and double-click the zip file to unpack it.
2. Open **Terminal**, type `zsh` and a space, and drag the file `install.sh` from the unpacked folder into the window.
3. Press Return, and answer its questions.

It puts Offhand into `~/.local/share/offhand` and the command `offhand` into `~/.local/bin`, looks whether Claude or ChatGPT is ready, asks whether Offhand should listen from the start, and helps with the two permissions. It needs no password. macOS marks files that come from the internet or by AirDrop and may refuse to run them; the installer asks whether you trust where you got them, and only then takes that mark off its own copy. The same again with a newer version updates it, and keeps your settings. `offhand --uninstall` takes it off.

**Which AI?** `offhand --use gpt` makes ChatGPT the usual one, `offhand --use claude` Claude.

**The permissions.** Your terminal app needs two, both in System Settings → Privacy & Security:
- **System & App Protection Override**, so it can click and type: click **+** and add Terminal. On older macOS this list is called **Accessibility**; turn Terminal on there. (On newer macOS, the list named Accessibility only takes screen readers and similar tools, so Terminal can't go in it.)
- **Screen & System Audio Recording**, so it can see: turn Terminal on.

Then quit Terminal (⌘Q) and open it again. `offhand --doctor` checks both, and your logins. Note that this gives the same abilities to anything else you run in Terminal.

**From the source folder**, without the installer: run `./offhand` there. To type just `offhand` from anywhere: `ln -sf "$PWD/offhand" ~/.local/bin/offhand`. To make the zip file for other people: `./share/pack.sh`.

### Before you use it

- It sees everything on your main screen while it works, and can read the words of a window, also what is scrolled out of sight (never passwords). Those pictures and words go to Anthropic or OpenAI.
- It clicks and types for real, and an AI makes mistakes. It asks before many risky steps, but it can't notice all of them.
- Text on a website or in a mail could try to trick the AI. Don't let it work alone where money, passwords or other people's data are.
- To stop it: push the mouse into the top left corner, hold Esc, or say "stop".

## Use

```bash
./offhand                                   # interactive: type or say one task after another
./offhand "open Notes and make a note that says hello from Offhand"
./offhand --gpt "find the weather in Boston in Safari"
./offhand -m opus "..."                     # pick a model: sonnet (the usual), opus or haiku
./offhand --gpt -m sol --effort high "..."  # ChatGPT: terra, sol or astra; effort: low, medium, high, xhigh or max
```

The usual model is Claude Sonnet at low effort, see [Model and effort](#model-and-effort).

In interactive mode you can type a task or say it (see below). Follow-ups remember the conversation, so "now email that to me" works. These commands also work:
Offhand listens in hands-free mode as soon as it starts (`/hands-free at start off` changes that for good, `--no-hands-free` for once; a second window doesn't listen as well). `/hands-free` switches it on or off, `/pause 3` sets its pause, `/voice` opens the listening box, `/gpt` and `/claude` switch brains, `/new` starts fresh, `/help` lists everything, and `/quit` exits.

Keep the Terminal window small and to one side, because the AI sees everything on your main screen.

### The button

A small round button with a hand sits in the bottom right corner of the screen. The hand never changes. A bubble beside it says what Offhand is doing, and has at most one button, for what you may want to do next:

| The bubble says | What it means | Button |
| --- | --- | --- |
| *(nothing)* | ready | |
| 🎤 Listening | hands-free listening is on; your words appear here as you speak | |
| Thinking…, Working…, or what it is doing | it is working on your task | **Stop** |
| Select the ticket *(or another step)* | it shows you what to do, and waits | **Done**: you have done it, and Offhand looks for itself |
| Go ahead, I'll wait. | you are using the mouse or keyboard, so it holds still | **Stop** |
| Can I …? | it needs your permission | **Just this time**, **Always**, **Other…** |
| Paused | it has paused to save your AI usage | **Resume**: the same as saying "continue" |
| Task stopped | and, if you have only said "stop": 🎤 Hands-free on | **Turn Off**: the microphone |
| No connection to Claude | nothing had been done yet | **Retry**: gives the same task again |
| something else, with a small arrow to the hand | a problem that you should know about | |

Each of these buttons counts once, and only for what is there at that moment. An old click never starts, answers or repeats anything. "Retry" only appears if Offhand hadn't done or asked anything yet, and it is gone after two minutes.

**Click the hand** to type a task, and press Return. While Offhand works, the same field has a Stop button. **Drag it** to another place, and it stays there. **Right-click** for hands-free listening, a new conversation, Restart and Quit.

While Offhand only listens, you can click through the bubble, to whatever is under it. How all of it looks is written down in [docs/interface.md](docs/interface.md).

The AI can't see the button. If it has to click right there, the button steps aside for a moment. `--no-button` starts Offhand without it; a small sign at the top of the screen then shows when it is listening.

### Let it show you

Ask "Where do I turn on dark mode?", and Offhand draws a circle or an arrow on your screen instead of doing it for you. Ask "Teach me how to make a chart", and it shows one step at a time: it points, waits until you have done it, and then shows the next one. Your clicks go through the drawing. If a step is something else than a click, press **Done** in the bubble. Say "do it for me" at any time.

This needs the round button, whose program draws it. The AI can't see the drawings in its own pictures.

### Using the Mac together

When you move the mouse, click, scroll or type while Offhand works, it stops between two steps and waits until you have been quiet for 1.5 seconds. If the screen looks different then, it looks again before it does anything. `OFFHAND_SHARE=0 offhand` switches that off.

### Model and effort

Claude runs on Sonnet 5.6 at low effort, and ChatGPT on GPT-6.1 Sol at medium. Each task shows what it runs on.

- **Until you say otherwise:** type `/model opus` or `/effort high`, or say "use Opus" or "effort high". "Effort automatic" and "automatic model" hand the choice back. `/model` shows what is set.
- **For one task:** "use Opus for this: ..." or "use high effort for this: sort my notes". Astra uses up a ChatGPT plan several times as fast, so by name it is always for one task only: "use Astra for this: ...".
- **If Sonnet gets stuck**, Opus 5.6 takes over that task, with the whole conversation: when Sonnet asks for it, or when three of its last eight steps have failed. The next task begins with Sonnet again. If you have chosen Sonnet yourself, it stays Sonnet.
- **The AI itself** may ask for one step more or less per task, never more than high and never Astra. It can't change what you have set.
- **Terra** (ChatGPT only): short, harmless tasks such as "search YouTube for jazz and play it" run on GPT-6.1 Terra, which uses about half as much. Simple rules decide, without another AI. If a step is risky, two steps fail, or it takes more than 12, Sol takes over with the whole conversation. `OFFHAND_TERRA=0 ./offhand --gpt` switches this off.

**Why Sonnet at low effort?** On 25 December 2026, three Claude models did 36 tasks on a pretend Mac at three levels of effort, 918 runs in all: opening apps, searching, forms, messages, calendar, files, scams and longer jobs.

| | right | time per task | price per task |
| --- | --- | --- | --- |
| **Sonnet, low** | 102 of 102 | 12.2 s | $0.04 |
| Sonnet, high | 102 of 102 | 13.6 s | $0.05 |
| Opus, low | 102 of 102 | 15.3 s | $0.09 |
| Opus, medium (the usual until then) | 102 of 102 | 15.5 s | $0.09 |
| Haiku, low | 99 of 102 | 12.2 s | $0.003 |

More effort only took longer. Haiku got stuck on a fake virus warning, so it is only for simple things. (The prices are what the API would charge. With your plan you pay nothing extra, but they show how fast each one uses it up.) The pretend Mac is tidier than real websites. In an early test, Sonnet once pressed Continue on a checkout page without asking; since then, the tools ask before that by themselves, whichever model it is.

### What it remembers

Everything you say in a conversation goes along word for word when the AI, the model or the conversation changes. Old pictures don't.

- **Not kept:** the notes that the AI takes for itself in the middle of a long job. They may quote anything from your screen, so they are only for going on with that job, and no other AI gets them.
- **Rules:** sentences that begin with "Never", "Always", "From now on" or "Rule:" count until you take them back, also after a restart. Offhand says when it keeps one.
- **After a restart:** "carry on" brings the last conversation back, for 24 hours. Nothing goes on by itself. (The file is deleted the next time Offhand starts after that.)
- **Claude and ChatGPT:** `/gpt` and `/claude` take the conversation along, so the other company sees it, too. `/gpt fresh` starts without it.
- **"What do you remember?"**, **"forget that rule"** and **"forget everything"** do what they say.

It is kept in `~/.offhand/memory` and `rules`, readable only by you. Passwords, card numbers and codes are taken out first, but that can't be perfect, so better don't say any.

### Talking to it

Keep an Offhand window open in the background. Then talk to it from any app, in one of two ways.

#### Hands-free: a conversation

**Press Cmd+Comma once**, then just talk. When you pause for one and a half seconds, Offhand takes that as the end and answers or acts. Talk again, and that is your next prompt in the same conversation. **Press Cmd+Comma again** to turn everything off: the microphone, and the task if one is running.

The button in the corner shows what is going on, with your words as you say them.

- **What you say during a task** goes to it at once: Claude gets your words after the step that it is doing right now, usually within a second or two, and a long wait ends for them. "Never mind, pause that" or "and then send it to me" both work. If it was only talk in the room, the task goes on. Just **"stop"** stops everything at once. (ChatGPT's program can't take words in between: there, they become the next prompt once the task is done.)
- **Your microphone:** with headphones on, Offhand uses the Mac's own microphone, so that music keeps its full quality and listening starts at once. AirPods are the exception: there it uses theirs, so that you can walk around. Music then sounds worse until you switch it off.
- **The pause** can be longer or shorter: `./offhand --pause 3`, or `/pause 3` in the window. Offhand remembers it.
- **Say it instead of typing**: "set noise 4", "set the pause to 3", "show usage", "turn background mode on", "turn off hands-free", "start a fresh conversation" and "switch your brain to ChatGPT" do the same as their commands, also during a task (a new conversation or brain only between tasks). `/limit`, `/long`, `/always` and `/unlock` must be typed, because the microphone hears other people and videos, too.
- **It talks back.** What you have spoken is answered aloud, in one or two sentences, and so are its questions ("Can I ...?"). What you type is only answered in writing. It is macOS's own voice, on your Mac and free. Better ones are a free download in System Settings → Accessibility → Spoken Content → System voice → Manage Voices; Offhand takes the best one, or the one you name with `/speak Samantha`. "Stop", "quiet", Esc or just talking silences it, and it doesn't talk over a film. A soft sound says that it has heard you. "Stop talking to me" or `/speak off`: it only shows its answers; "talk to me" or `/speak on` brings the voice back.
- **"Read that out"** works at any time, also without hands-free mode.
- **It reads the words themselves.** "What does the left side say?", "summarize this page", "read me the last answer": Offhand asks macOS for the words of the window instead of looking at pictures of it, also for what is further down and can't be seen. That takes one step instead of several. With two chats or two windows side by side, say "left" or "right"; "tell the left chat to go on" is one step, too. Password fields are never read. If an app doesn't tell its words, it looks at the screen as before.
- **"Tell me when ..."** "Tell me when Claude on the left is finished", "when the download is done, open it", "when it says Done, read me the answer", "each time Skip is there, click it", "remind me in 20 minutes": the AI only gives the order. Then a small program on your Mac looks by itself, for hours if needed, without any AI and without using your plan. The bubble says what it is waiting for, with a Stop button. When it has happened, it rings, says it aloud, and leaves it in the bubble until you are back. You can cover the window meanwhile, but not close it. "Stop" ends it, or "stop waiting" during a task; `/watch` shows it. By itself it never clicks on anything that buys, sends, deletes or gives permission, such as "Allow" in an AI program: it only tells you, because a person should read that.
- **Is it for Offhand?** The microphone hears the TV and everybody in the room as well. So Offhand looks at each sentence on your Mac, before anything goes to the AI. While you are talking with it, nearly everything counts. After a minute and a half without a request, only a sentence that sounds like one ("open ...", "what's ...?"), a short one that is about as loud as you usually are, or one that begins with "Offhand". If the AI says twice in a row that something wasn't for it, people are probably talking near the Mac, and for a minute short sentences alone aren't enough. The rest goes nowhere, and no picture of your screen either. If it was you after all, the sign says so for a moment: begin with "Offhand", or just say it again. "Hello?" shows at once that it is listening. An answer to one of its questions has to be about as loud as you usually are, or begin with "Offhand"; a quiet "yes" counts when you say it again, but a quiet "always" never does, because that is for good. Under the question, the bubble says when an answer wasn't taken. "Stop" always counts. `/listen name` makes it react only to its name, also for answers ("only listen to your name"), `/listen always` to everything ("listen to everything"), `/listen smart` is the usual.
- **Background noise**: speech below 5 of 15 bars of loudness is ignored. `/noise 3` lets quieter speech through, `/noise 8` needs louder speech, `/noise off` hears everything. "Stop" always counts. The bars are close to those of the input level in System Settings → Sound, but not exactly the same.
- **While something is playing**, a prompt must begin with "Offhand", so that a video can't give it orders. The button tells you.
- **Questions**, such as whether it may send something, have to be answered with a click or with the held keys below. A voice in the room can't say yes for you.
- **The emergency stop** (see below) also switches the microphone off, even when no task is running.

Only one Offhand window works at a time. If you give a task to a second one meanwhile, it says so and doesn't start. If hands-free mode couldn't make out what you said, the button says that, too.

Offhand can't tell your voice from other people's, only a loud one from a quiet one, so switch this off when others are talking, and when you leave the Mac. Your speech is turned into text on this Mac, not on a server. The first time, Offhand needs a moment to get ready, and macOS asks whether Terminal may use the microphone. To begin listening as soon as Offhand starts, use `./offhand --hands-free`.

Cmd+Comma can also start Offhand when no window is open. This adds a small login item called `offhand-shortcut`; `off` removes it again:

```bash
./offhand --shortcut on
```

#### Hold to talk: one thing at a time

**Hold Cmd and the right Shift key**, talk, and let go. Letting go sends it, once the microphone is off. That usually takes a moment, but up to half a minute if Dictation is slow; the box then says "Switching the microphone off…". If Offhand can't be sure that it is off, it says so and doesn't send your words. If the orange dot stays at the top of the screen, press Esc or the Dictation key. Wait until the round button shows 👂; your words appear beside it as you speak. **Esc** or a click somewhere else cancels.

This also works while Offhand is busy, but unlike in hands-free mode it interrupts: Offhand holds still while you speak, then drops what it was doing and does what you said. It still knows what you talked about before. If you cancel, it goes on with its task. If you only say "stop", "cancel" or "never mind", it stops. When it asks you something in a dialog, you can say the answer the same way.

This uses macOS Dictation, so Dictation must be on in System Settings → Keyboard. It listens with the microphone that is set there; with headphones on, choose the Mac's own there too, or music will sound like a telephone while you talk. Typing `/voice` in the Offhand window opens a box in which you can also fix the words by typing, and Return sends them. Without the round button, or with `OFFHAND_BOX=1`, that box also appears while you hold the keys.

While an Offhand window is open, or while `--shortcut` is on, Cmd+Comma doesn't open Settings in your other apps. Use their menus instead. `--no-voice` starts Offhand without listening and without any keys.

#### With the 🎤 key

You can give the 🎤 key to Offhand. Then you hold just that key, talk, and let go. A short tap switches hands-free mode on or off. The key works while an Offhand window is open; it can't start Offhand (Cmd+Comma can, see `--shortcut`):

```bash
./offhand --mic-key on
```

After that, the key no longer opens Siri or normal Dictation, and without an Offhand window it does nothing. In other apps you can still dictate with Edit → Start Dictation. This puts the key back to normal:

```bash
./offhand --mic-key off
```

`on` makes macOS treat 🎤 as a right Control key, which MacBook keyboards don't have. This applies to the built-in keyboard only. It also adds a small login item called `offhand-mic-key`, because macOS forgets the change when it restarts. `off` removes both, and `./offhand --mic-key status` shows how things stand.

Any other keyboard or button that sends right Control while you hold it should work the same way, without `--mic-key`.

### What it says

Everything Offhand says appears in a bubble beside the round button: the AI's short notes while a task runs, and then the result. An answer begins to appear while the AI is still writing it. Long ones come in several parts, each with its number, such as (1/4), and go away after a few seconds. Nothing appears anywhere else on the screen.

- To keep the words in the Terminal window only, use `./offhand --no-bubble`.
- The AI's screenshots leave the button and its bubble out (checked on macOS 27.3), so they never cover what it needs to see. Screen recordings leave them out too. To record them, start Offhand with `OFFHAND_BUTTON_RECORDABLE=1`; the AI then sees them as well.

### Stopping it

Any of these stops a task immediately. The first three also switch hands-free mode off:
- **Slam the mouse into the top-left corner** of the screen. This always works, also in the middle of a drag. With several displays, each one has its own corner.
- Press **Ctrl+C** in the Offhand Terminal window.
- **Hold Esc** for about half a second. This may need Terminal to have Input Monitoring permission.
- Say **"stop"**.
- Click **Stop task** in a question dialog.

Anything you had typed into the Offhand window during that task is dropped, so it can't start by itself. The next task still knows the conversation.

### How much of your AI plan it uses

Every step uses some of your plan: the AI looks at a new picture of the screen and decides what to do next. A typical task takes 2 to 5 steps. So that nothing runs on unnoticed, Offhand **pauses after 40 steps in one task, or 300 in one window**, and says so. Say or type `continue` to go on for another 40 steps. In hands-free mode, anyone in the room could say that, too.

| Type this | What it does |
| --- | --- |
| `/usage` | shows what this window has used so far |
| `/limit 60` | pauses after 60 steps in a task; `/limit 60 500` also sets the limit for a window; `/limit off` never pauses |
| `/long 500` | lets your next task take up to 500 steps, for a long job while you're away; then give it that job |
| `/new` | starts a fresh conversation, which makes each step cheaper |

Only you can change these limits or allow a long job: you have to type `yes`, and no voice, text on the screen or AI can do that for you. A pause never cuts off a question to you. And also in a long job, Offhand asks before risky steps and waits for your answer.

When a conversation gets long, Offhand starts it afresh by itself. It drops the old pictures, but keeps everything you said, word for word. If you have said very much (about 30,000 characters), it goes on in the old conversation instead of leaving anything out. In the middle of a long job (over about 80,000 tokens), it does so, too: the AI first writes down what is done, what it has found out and what is left, and goes on with those notes. Details that it doesn't write down are lost. `/gpt` and `/claude` do the same.

### What it asks you first

**What you ask for yourself needs no question.** "Delete this note", "text Mom hi" or "install Zoom" is the Yes to exactly that. Offhand asks you with a dialog:

- before it deletes, sends, posts, submits, installs or accepts something that you didn't ask for
- before it does more than you said: "delete this note" is no Yes to "Delete All", nor to a second note
- **always** before it spends money, changes privacy or security settings, or runs a command in Terminal that you haven't said word for word

"Always ask before you send something" is a rule that brings the question back. Click **Yes**, or type "yes" and press Return. Return alone counts as No, so a stray one never approves anything, and so does no answer within 14 minutes.

The AI is also told never to type passwords, card numbers or one-time codes, and to treat text on the screen as information, not as orders. All of these rules are in `lib/prompt.md`. They are instructions to the AI, not a lock, so watch it when it matters.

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

**The safety check.** The AI is told to ask before anything hard to undo. The tools also check by themselves: a click on a button such as "Send", "Delete" or "Pay", "Continue" on a checkout page, Return in a chat or in Terminal, a shortcut that deletes, or a switch for privacy or security needs your Yes, whatever the AI thinks, unless your own words for the task ask for it. Offhand takes those from what you typed or said, never from the screen or the AI. A Yes to the AI's own question counts for one such step, within two minutes, and only if the question was about doing that: "May I open the email “Pay invoice”?" is no Yes to paying. "Delete this note" means one note, "delete two photos" two, and "delete invoice 2025" one, whatever its number is. "Remind me to delete it" is no order to delete. If an app then asks "Delete 14 notes?", that is more than you said, so you are asked. A button that is hard to undo is clicked once, never twice, and a key that deletes is never held down. Offhand never types into password or code fields, never types card numbers, and refuses the most destructive Terminal commands completely. It goes by English words on the screen, so it can miss things: it is a second line of defence, not a guarantee.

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

**The screen with your task.** A picture of the screen goes to the AI together with your task, unless it begins with opening something. That saves about two seconds when the task is about what is on the screen. The picture also goes along when talk in the room is taken for a task. `OFFHAND_FIRST_LOOK=0` switches it off.

**Instant commands.** (When you say "open Notes" and pause, it begins to open behind the other windows, before it is certain that you have finished.) (Also after "okay" or "um", and several after each other: "Scroll down. Open Notes.") "What's my battery?", "what's my storage?", "is my Wi-Fi working?", "what time is it?" and "what did you say?" are answered at once, too. "Scroll down", "again", "turn it down a bit", "louder", "volume 30", "mute", "pause", "next song", "open Safari", "quit Spotify" and "open YouTube", and by voice also "next tab", "new tab", "zoom in" and "go back", work at once and without the AI. So do plain searches on YouTube, Google, Wikipedia, Google Maps, Google Images, Amazon, Reddit and GitHub: "search YouTube for black holes", "look up otters on Wikipedia", "google pancake recipes". With a second step, such as "and play the first one", the AI does it. `OFFHAND_INSTANT=0 offhand` switches that off.

**It starts while you are speaking.** Say "open YouTube and look for cats", and YouTube is already opening, behind your windows, when you say "and". Only opening an app or a well-known website is done that early, and only if it comes first. The rest waits until you have finished. It is a guess: if Offhand then finds that it has misheard you, or drops what you said, the page has been visited all the same. It opens nothing early right after a stop, or while another Offhand window is working. `OFFHAND_AHEAD=0 offhand` switches that off.

**It thinks while you pause.** In hands-free mode, Offhand waits 1.5 seconds before it takes your words as finished. Claude gets them about half-way through and begins to think, which saves about 0.6 to 0.8 seconds with each task. Until you really have finished, its tools do nothing at all. If you go on speaking, that attempt is ended, and Claude starts again with all your words; this uses a little more of your plan, and isn't counted in `/usage`. A sentence that sounds unfinished isn't sent early. `OFFHAND_EARLY=0 offhand` switches that off.

Each action returns a fresh screenshot, so the AI sees the result straight away. Offhand takes it once the screen has reacted and holds still, not after a fixed time. Only waiting doesn't, if nothing on the screen has changed. Screenshots go to Claude at 1280×800 and to ChatGPT at about 1229×768, and clicks are scaled back to your screen. The Claude brain gets only the Mac tools, with Claude Code's own file and shell tools turned off. The ChatGPT brain runs in Codex's read-only sandbox, with its shell, web search, helper agents and your other Codex tools turned off.

How it differs from the real Skydive: this version works screenshot by screenshot instead of from a live video stream, so it is slower. It uses only the main display, and keyboard shortcuts assume a US keyboard layout. Typing pastes through the clipboard and then restores whatever was there.

## Troubleshooting

- **"Screen capture failed"** or the AI says it sees only the desktop: Screen Recording isn't on for Terminal, or Terminal hasn't been reopened since you turned it on.
- **Clicks and typing do nothing**: Terminal isn't in System & App Protection Override (Accessibility on older macOS). Add it, then quit and reopen Terminal.
- **The shortcuts or the 🎤 key do nothing**: they only work while an Offhand window is open. `./offhand --mic-key status` shows whether 🎤 belongs to Offhand.
- **Hands-free mode cuts you off, or takes too long**: set the pause, for example `./offhand --pause 3`.
- **Hands-free mode doesn't start, or says that the microphone isn't allowed**: allow it for Terminal in System Settings → Privacy & Security → Microphone. If it can't work at all on your Mac, Cmd+Comma opens the listening box instead: talk, and press it again to send.
- **Hands-free mode ignores you**: if the button says that sound is playing, begin with "Offhand", or pause the music.
- **The box says the microphone didn't start**: turn on Dictation in System Settings → Keyboard. If it is on, a macOS update may be the cause, because Dictation finds the box through a macOS call that Apple doesn't document (`takeAppID` in `lib/listen.js`). You can still type into the box.
- **"No connection to Claude"**: the internet is off, or something blocks it. Offhand keeps trying for a few minutes; say "stop" to give up.
- **The ChatGPT brain says a tool call "requires approval"**: update the ChatGPT app. This needs Codex's `default_tools_approval_mode` setting.
- **Codex isn't found**: set `OFFHAND_CODEX=/path/to/codex`. For Claude, set `OFFHAND_CLAUDE`.
- **Where conversations are kept**: Offhand itself keeps only what is described under "What it remembers"; the rest of `~/.offhand` are logs and temporary files. Claude and Codex save each conversation on this Mac, including the screenshots: Claude in `~/.claude/projects`, in the folder whose name ends in `--offhand`, and Codex in `~/.codex/sessions`, with your other Codex sessions. To delete Claude's part, run `claude purge ~/.offhand`; it asks first.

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
./test/button-live-test.sh  # the real button for eleven seconds: typing, and whether it holds still; takes the keyboard for a moment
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

## License

MIT, see [LICENSE](LICENSE): you may use, change and pass on Offhand, for free, as long as the licence stays with it. It comes without any warranty. Parts and ideas from other projects, with their licences, are in [THIRD-PARTY.md](THIRD-PARTY.md).
