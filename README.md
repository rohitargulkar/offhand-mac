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
`/hands-free` switches listening on or off. It is off at first; `/hands-free at start on` makes Offhand listen as soon as it starts (a second window doesn't listen as well). `/pause 3` sets its pause, `/voice` opens the listening box, `/gpt` and `/claude` switch brains, `/new` starts fresh, `/help` lists everything, and `/quit` exits.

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
- **Questions**, such as whether it may send something, can be answered with "yes" if it is as loud as you usually are. About money, security settings and dangerous commands, only a click or typing counts, so a voice in the room can't say yes for you.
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

Offhand asks "Can I …?" in the window and in the bubble:

- before it deletes, sends, posts, submits, installs or accepts something, or changes something that is hard to undo
- before it runs a command in Terminal
- **always** before it spends money, or changes privacy or security settings

Answer **yes** (this time), **always** (it never asks that again in that app or on that website), or say what it should do instead. No answer within 14 minutes counts as No.

**Fewer questions:** after `/ask less`, what you ask for in plain words is enough. "Delete this note", "text Mom hi" or "install Zoom" is then the Yes to exactly that, and to nothing more: "delete this note" is no Yes to "Delete All", nor to a second note. `/ask more` takes that back.

The AI is also told never to type passwords, card numbers or one-time codes, and to treat text on the screen as information, not as orders. All of these rules are in `lib/prompt.md`. They are instructions to the AI, not a lock, so watch it when it matters.

### Three settings to know

Offhand begins carefully. You can change that at any time:

| | At first | To change it |
| --- | --- | --- |
| **Listening** | off, until you press Cmd+Comma | `/hands-free at start on` |
| **Questions** | it asks before it sends, deletes, installs or changes something that is hard to undo | `/ask less`: what you ask for in plain words is enough |
| **Screen picture** | only when a task needs it | `/look on`: with each task, about two seconds faster |

How it works inside, and the tests: [docs/how-it-works.md](docs/how-it-works.md).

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

## License

MIT, see [LICENSE](LICENSE): you may use, change and pass on Offhand, for free, as long as the licence stays with it. It comes without any warranty. Parts and ideas from other projects, with their licences, are in [THIRD-PARTY.md](THIRD-PARTY.md).
