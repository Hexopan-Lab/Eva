<p align="center">
  <img src="IconLogo/eva-logo.png" width="148" alt="Eva logo: a glossy black face with two white eyes on a white tile">
</p>

<h1 align="center">Eva</h1>

<p align="center">
  <strong>A personal assistant that lives on your Mac.</strong><br>
  Local, private and free. No internet needed, no account, no API key, no subscription.
</p>

<p align="center">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-111?logo=apple&logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple_silicon-required-111">
  <img alt="Runs offline" src="https://img.shields.io/badge/internet-not_needed-2E8B57">
  <img alt="Local engine: llama.cpp" src="https://img.shields.io/badge/local_engine-llama.cpp-5B5BD6">
</p>

<p align="center">By <a href="https://github.com/Hexopan-Lab">Hexopan Lab</a></p>

<p align="center">
  <img src="marketing/images/eva-home.png" width="900" alt="Eva's home screen: her face, a greeting, a composer, and cards for today, what is on her mind and what she knows about you">
</p>

---

Eva is someone to talk to who helps you get things done. She runs entirely on your laptop: the
model that thinks, the memory that remembers you, your to-dos, calendar and notes. Nothing you
say to her leaves the computer, and she works with Wi-Fi switched off.

## What she does

- **Talks with you.** Type, dictate with the mic, or press *Talk* (⇧⌘T) for a spoken
  back-and-forth: she listens, answers aloud and listens again.
- **Remembers you.** Tell her who matters to you, what you're working on and how you like
  things. She keeps it and uses it in later conversations, and can look back through everything
  you've said before.
- **Thinks things over.** When it's quiet she goes over recent conversations, keeps what's worth
  keeping, writes a short journal entry and sometimes has an idea for you. Nothing happens on an
  idea until you say *Yes, do it*.
- **Keeps your day.** To-dos, a calendar and notes. Ask her to add things in plain words. When a
  to-do is due she does what she can herself, and reminds you of what only you can do.
- **Has a home of her own.** Eva lives in a small Linux computer inside the app. She can run
  commands and write files there, and it cannot see your Mac, your files or your home network.

## Screenshots

<p align="center">
  <img src="marketing/images/eva-welcome.png" width="900" alt="First launch: Eva introduces herself and asks what to call you">
</p>

<p align="center">
  <img src="marketing/images/eva-chat.png" width="900" alt="A conversation: Eva adds a calendar event and a to-do, then recalls what she knows about the user">
</p>

<p align="center">
  <img src="marketing/images/eva-mind.png" width="900" alt="Eva's mind: her journal entry with an idea to accept or decline, beside the list of things she remembers">
</p>

<p align="center">
  <img src="marketing/images/eva-todos.png" width="900" alt="To-dos: one task Eva will take tomorrow at 10:00">
</p>

<p align="center">
  <img src="marketing/images/eva-privacy.png" width="900" alt="Privacy settings: thinks on this Mac, memory on this Mac, voice recognized on this Mac, internet switched off">
</p>

## Private by design

| What                                   | Where it lives                                             |
| -------------------------------------- | ---------------------------------------------------------- |
| The model (Gemma 4 E2B, built in)      | On the Mac, run by llama.cpp. No cloud model is ever called |
| Chats, to-dos, calendar, notes         | A disk of Eva's own, `~/Library/Application Support/Eva/computer/data.ext4` |
| What she remembers, and her journal    | The same disk. See, edit or erase all of it in *Mind*      |
| Your voice                             | Recognized by macOS on the device. No audio is stored or sent |
| Internet                               | Off. Eva's computer starts with no network card at all     |

If you want her to look things up, Settings → Privacy & data → *Let Eva go online* gives her web
search and page reading after a restart. Then her searches go to the search engine and the pages
she opens, and still nothing else does. It is off unless you turn it on.

## Free

Eva costs nothing to use. The model ships inside the app, so there is no key to buy, no usage
bill and no sign-up.

## Build and install

Requirements: an Apple silicon Mac with macOS 26 or newer, the Command Line Tools
(`xcode-select --install`) and `zstd` (`brew install zstd`).

```bash
scripts/build-app.sh             # release build → build/Eva.app and build/Eva.dmg
scripts/build-app.sh --install   # …and copy it to /Applications (quit Eva first)
scripts/build-app.sh --debug     # faster debug build, no DMG
```

The first build downloads llama.cpp's server, a Linux kernel, the fonts and the model once
(cached in `.cache/`); after that building and running need no internet. The first launch sets
up Eva's computer, which takes a minute or two, and macOS asks for the microphone the first time
you speak to her.

## How it works

```
┌─ Mac ──────────────────────────────────────────────────────────────┐
│  Eva.app: home · chat · to-dos · calendar · notes · mind · notch    │
│     │ agent socket                        ▲ model socket            │
│     ▼                                     │                         │
│  ┌─ Eva's computer: Debian VM ──────────┐ │  llama.cpp on the Mac   │
│  │  eva-agent (Python)                  ├─┘  (Gemma 4 E2B)          │
│  │   prompt + tools, up to 8 rounds     │                           │
│  │   scheduler: to-dos, events, dreams  │                           │
│  │   memory: SQLite on its own disk     │                           │
│  └──────────────────────────────────────┴──✕ your Mac, files, network
└─────────────────────────────────────────────────────────────────────┘
```

Everything that is Eva runs in her computer: the harness, the scheduler and her memory. The Mac
keeps the model (it needs the GPU) and the windows. Two Unix sockets are the only links between
them. Her tools cover to-dos, events, notes, `remember` / `recall` / `forget`, running commands
and writing files in her own computer, and web search only when you switch the internet on.

| Path                  | What it is                                                        |
| --------------------- | ----------------------------------------------------------------- |
| `Sources/EvaApp`      | The SwiftUI app                                                   |
| `Sources/EvaCore`     | Shared models                                                     |
| `Sources/EvaBridge`   | The model bridge and the client that asks Eva                     |
| `Sources/EvaRuntime`  | Eva's computer: image, disks, VM boot, sockets                    |
| `Sources/evactl`      | Developer CLI for Eva's computer                                  |
| `Resources/Guest`     | `eva-agent` (Eva herself) and the VM setup scripts                |
| `Tests/`              | Swift tests and the agent's Python tests                          |

## Tests

```bash
python3 -m unittest discover -s Tests/AgentTests
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

## Shortcuts

| Keys | Does                 |   | Keys | Does       |
| ---- | -------------------- | - | ---- | ---------- |
| ⇧⌘T  | Talk with Eva        |   | ⌥⌘1  | To-dos     |
| ⌘N   | New chat             |   | ⌥⌘2  | Calendar   |
| ⌘.   | Stop answering       |   | ⌥⌘3  | Notes      |
| ⌥⌘0  | Home                 |   | ⌥⌘4  | Mind       |

## Good to know

- **The model is small.** Gemma 4 E2B is quick and handles conversation, memory, to-dos and
  notes well. Long multi-step jobs are beyond it, and now and then it says it did something it
  didn't; Eva's harness catches most of those.
- **Voice** uses the speech recognition and voices built into macOS, so quality follows the
  languages installed in System Settings. There is no wake word.
- **Signing.** The app is signed for the Mac that builds it. Sharing a build needs a Developer ID
  signature and notarization.
