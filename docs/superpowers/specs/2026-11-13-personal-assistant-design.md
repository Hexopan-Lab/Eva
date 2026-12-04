# Eva as a personal assistant — design

## Intent

Eva's users are business and product people, not engineers. They install Eva, pick a brain, and
talk to it. No terminal, no agent frameworks, no Linux. Today every bot boots its own Linux VM
and runs Hermes or Harness² inside it: the first launch builds a Debian image for minutes, each
bot boots a VM, and every message carries an agent prompt of many thousand tokens (Hermes needs a
64K context), which is slow on a laptop's local model and needs a large one.

## Decisions (made with the user, 2026-11-13)

- **Direct assistant.** Eva talks straight to a model with a short prompt. The VM runtime,
  Hermes, Harness², the key broker, the task board and `evactl` are removed.
- **Linux removed for now.** `platforms/linux` was built around VM bots and shared the core.
- **Three brains:**
  1. **On this Mac (private).** llama.cpp's `llama-server` (pinned build b12000, 2026-10-30) ships
     inside Eva.app. Eva recommends GGUF models from `ggml-org` on Hugging Face by the Mac's
     memory, chip and free disk, downloads them with a progress bar and verifies their SHA-256.
     The server listens on 127.0.0.1 with a per-launch API key and stops when Eva quits.
     Ollama already running on the Mac is picked up too.
  2. **Cloud, with your API key.** Claude, OpenAI, Gemini, OpenRouter, Groq, Grok, DeepSeek,
     Mistral, or any OpenAI-compatible server. Keys stay in Eva's private `secrets.json`
     (0600, not backed up), calls go straight from the Mac to the provider.
  3. **Coding agents by click.** Claude Code and Codex install with their official installers
     and open in a project folder inside an Eva window (an embedded terminal, so the user never
     opens Terminal.app). Antigravity is a desktop app: Eva opens its download page, detects it
     and opens a folder in it.

## Experience

- **First run:** welcome (the face wakes up, asks the user's name) → "How should I think?"
  (On this Mac / With an API key / Later) → model pick sized to the Mac, or key paste with a
  live check → "Say hello".
- **Home:** a large animated face with an aura, a greeting, suggestion cards, a centered
  composer, and a privacy line saying where the words go ("Stays on this Mac" or "Sent to
  Anthropic with your key").
- **Chat:** conversations in the sidebar, streaming Markdown, a collapsible "Thinking" block for
  reasoning models, copy / read aloud / retry, files dropped in are read as text (text, Markdown,
  CSV, JSON, code, PDF, Word, RTF).
- **Voice:** dictation in the composer, and a talk mode: tap the face, speak, Eva answers aloud.
- **Settings:** You (name, about you, tone), Brain (models and keys), Voice, Appearance (the 35
  themes), Notch, Privacy.
- **Notch** (⌘⇧9) stays: the face in the island, a small chat with the current conversation.

## Non-goals

- Tools that act on the Mac (files, shell, browsing) from the assistant. Coding agents cover
  that for people who want it.
- Image input to local models (needs the mmproj files; later).
- Signing and notarization for distribution beyond this Mac (unchanged: ad-hoc).

## Data

New database `assistant.sqlite` (the old `eva.sqlite` and bot disks are left alone):
`conversation(id, title, createdAt, updatedAt)` and `message(id, conversationId, role, text,
reasoning, attachments, model, createdAt, inputTokens, outputTokens, durationMs)`.
Models download to `~/Library/Application Support/Eva/models/`.

## Round 2 (2026-11-13, after the user's review)

- **Three picks** instead of one recommendation: Smartest, Balanced, Fastest & lightest
  (`MacProfile.picks`); all other models behind "Show all".
- **Coding agents removed** from Eva; users run Claude Code, Codex or Antigravity in their own apps.
- **One harness, in Eva** (`EvaCore/Harness.swift`): short system prompt, 12 tools, at most 8
  rounds; a false "I've added it" without a tool call is retried once. Hermes is not used: its
  64K-context prompt made local models slow.
- **Eva's computer**: one Debian VM (Apple Containerization) restored from the earlier Eva, with
  its firewall, used only by the computer tools (`run_command`, `write_file`, `fetch_web_page`),
  commands as the unprivileged user `eva`. Nothing in the VM can reach the Mac; the VM uses
  nothing from the host.
- **To-dos, calendar, notes** in Eva's database (migration v2), readable and writable by Eva.
- **To-dos are acted on**: when due (or at once without a time) Eva works on each one, or marks
  it "For you" with a reminder (`TaskRunner`).
- **Developer mode**: Computer page (terminal, command log, reset), full tool details in chat,
  `evactl` in the app bundle. (A Logs page was added and then removed at the user's request.)
- **Computer controls** in Settings: on/off, processors and memory (next start), reset, and
  remove (deletes the computer and its Linux download; switching it on sets it up again).
- **Notch rebuilt**: a fixed-size layer-only island and a fixed-size non-activating quick-ask
  panel, made once; ⌘⇧9 and Esc kept.
- **Voice crash fixed**: speech and microphone callbacks no longer run as main-actor closures.
- The Linux host port stays removed; "Debian" is the VM's system.
- **Events are acted on too** (migration v3): when an event starts Eva does it or reminds the
  user, and always notifies.

## Round 4 (2026-11-13): Eva lives in her computer

The user asked for everything to be in Eva's computer except the model.

- **Eva moved into the VM.** `Resources/Guest/eva-agent` (Python 3, standard library only) is
  the harness, the toolbox, the to-do and event scheduler and the notifications. It runs as root
  in the VM without network admin powers; commands it runs for the user drop to `eva`. The
  Swift harness, toolbox, chat clients and `TaskRunner` are gone.
- **Her memory is in the VM**: SQLite at `/var/lib/eva` on a separate ext4 disk
  (`computer/data.ext4`), so *Reset* gives a fresh system and keeps her memory; *Remove*
  deletes both. The Mac's earlier `assistant.sqlite` is copied in once (`moved-to-eva` marks it).
- **The model stays on the Mac.** `EvaBridge.ModelBroker` serves a Unix socket relayed into
  the VM (`/run/eva/model.sock`): `/brain`, `/local/<model>/…` to llama.cpp, `/<provider>/…`
  with the key added on the Mac. Keys never enter the VM.
- **The app is a client.** `EvaBridge.AgentClient` talks HTTP to Eva over a socket the VM relays
  out (`/run/eva/agent.sock`); answers stream as server-sent events.
- **Costs accepted**: the computer starts with the app and stays on (2 GB by default); the first
  start builds it (a minute or two, begun during onboarding); Eva can't answer until it is up.
- **False claims** are now checked per kind: a sentence claiming a note, event or to-do needs a
  successful tool of that kind in the same answer.
- **Voice removed** at the user's request: dictation, talk mode, read-aloud, the microphone
  entitlement and usage strings.
