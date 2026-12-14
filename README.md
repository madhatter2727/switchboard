# Switchboard

**A local-first macOS AI workspace.** One native chat window for every AI model running on your Mac, with an **Auto** mode that picks the right model for each job, voice input and output, notes, and safe, undoable control of your files, calendar, reminders and documents. Nothing is sent to the cloud.

> Formerly called *Model Picker*. Built for Apple Silicon Macs.

## Why it exists

Running models locally usually means juggling several apps (Osaurus, Ollama, LM Studio, plain `llama.cpp` servers), each with its own window and its own idea of what is loaded. Switchboard puts them behind one chat screen, decides which model fits the task, starts engines only when they are needed, and shuts them down when they are idle so the machine stays usable.

## Key features

**Model routing**
- **Auto mode** chooses a model once per chat from the content of the request: pictures go to a vision model, code to a coding model, file/calendar/web tasks to an agent-capable model, and quick or long-form writing to a small or larger model respectively.
- One list of every local model, grouped by the engine that runs it. You can always hand-pick a model; clicking Auto switches the chat back.
- **Switch models mid-chat.** Change the model, or return to Auto, from the button above the message box or the list on the left. The conversation stays, and each reply says which model answered.
- Engines it starts itself are stopped after 15 idle minutes and on quit. Apps it did not start are never stopped.
- An OpenAI-compatible helper on `127.0.0.1:7777` exposes the same routing (`auto` model) to other local tools.

**Voice**
- **Read aloud** speaks any reply with [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) running locally, skips code blocks, and starts playing quickly on long replies.
- **Talk mode** is hands-free conversation using Apple's on-device speech recognition (macOS 26 `SpeechAnalyzer`), with an adjustable pause length.
- Dictation into the chat box via the mic button.

**Notes**
- Record a voice note, get an on-device transcript, edit and save it, search your notes, and ask questions answered only from your own notes.

**Search my files**
- Add folders and search them by meaning and by exact words. A local SQLite index (FTS5 plus embeddings) is built in place; files are never copied or moved.

**Hands on your Mac, with guardrails**
- Tool-capable models can find, open, copy, move, rename, make folders and trash files, and add calendar events and reminders.
- Every action that changes something shows an **Approve** card first. **Undo** reverses the last action. Nothing is ever permanently deleted: files go to the Trash.
- File access is restricted to your home folder and refuses `~/Library`, hidden folders and system locations.

**Documents**
- Reads PDFs (including scanned pages via a local OCR model), Word and text files, spreadsheets, and Keynote / Numbers files in full.
- Creates Word-compatible documents, Excel `.xlsx` spreadsheets (including formulas), PDFs and `.pptx` slideshows (openable in Keynote) from a chat request.

**Vision and web**
- Paste or drag in pictures; a local vision model describes them.
- Read-only web search and page reading, with no account or key.

**In-app help**
- A built-in "How to use Switchboard" page.

## Architecture

```
┌───────────────────────────── Switchboard.app (Swift) ─────────────────────────────┐
│  WKWebView chat UI (web/)  ◀── bridge ──▶  Swift services (mac/Sources/…)          │
│                                                                                    │
│  Auto router · tool runner · Approve / Undo log · PathGuard · Calendar / Reminders │
│  Talk / dictation · Notes · File search index · Document readers & writers         │
└───────────────┬───────────────────────────────┬────────────────────────────────────┘
                │ OpenAI-style HTTP             │ 127.0.0.1:7777 routing helper
                ▼                               ▼
   Local engines (loopback only)        Other local apps can reuse Auto
   Osaurus · Ollama · LM Studio · llama.cpp servers · MLX
   Kokoro (read aloud) · speech-to-text (notes) · OCR · embeddings
```

```
mac/                     Swift package: native app, tool layer, local HTTP helper
  Sources/ModelPicker/     app, proxy/router, file and calendar tools, documents, speech
  *-engine/, *-start.sh    launch scripts for Switchboard's own local servers
  install-app.sh           builds and installs the app bundle
web/                     chat UI (plain HTML/CSS/JS, no build step)
bench/                   speed and tool-calling benchmarks used to pick models
test-sandbox/            small fixtures and scripts for safe, throwaway testing
examples/                sample output (a generated game)
```

Design notes:
- The UI is plain web technology inside a native shell, so interface changes need no build step.
- Everything binds to `127.0.0.1`; no outbound traffic except the optional web-search tool.
- Document formats (`.xlsx`, `.pptx`, ZIP/XML packaging, DEFLATE reading) are implemented in Swift with no third-party libraries.
- Changing actions go through a single plan → approve → execute → undo-log path.

## Requirements

- Apple Silicon Mac, macOS 14 or later. Talk mode and on-device dictation use macOS 26 speech APIs.
- Swift command-line tools (`xcode-select --install`).
- At least one local model engine, for example [Osaurus](https://osaurus.ai), [Ollama](https://ollama.com), [LM Studio](https://lmstudio.ai) or a `llama.cpp` server. Model weights are **not** stored in this repo.
- Optional engines for voice, OCR and file search (Kokoro, a speech-to-text model, an embedding model) are started from the scripts in `mac/`; their model files must be downloaded separately.

## Build and run

```bash
git clone https://github.com/madhatter2727/switchboard.git
cd switchboard/mac
./install-app.sh
open -n "$HOME/Applications/Switchboard.app"
```

`install-app.sh` builds a release binary with SwiftPM, assembles `Switchboard.app` in `~/Applications`, and installs the background routing helper as a LaunchAgent. Some launch scripts reference model locations in `~/Models`; adjust them to match where your weights live.

Useful commands once built:

```bash
Switchboard --route-auto 'BODY_JSON'   # show which model Auto would pick, sending nothing
```

## Project highlights

- A routing layer that is deterministic and inspectable (keyword and capability rules), with a dry-run command.
- Safe-by-default automation: allow-listed paths, explicit approval for every change, and a persistent undo log.
- Prompt-cache friendly agent loop: the system prompt stays byte-identical across a chat so local engines can reuse their cache.
- Resource-aware engine management: on-demand start, idle shutdown, and ownership tracking so it only stops what it started.
- Zero-dependency Office/PDF writers and readers written directly against the file formats.
- Roughly 9,000 lines of Swift and 2,400 lines of JavaScript.

## Privacy

Everything runs on your Mac. Chats, notes, recordings and search indexes are stored locally in `~/Library/Application Support/Model Picker/` (the folder keeps its old name so upgrades keep your data). No keys, chats, photos or model files are kept in this repo.

## Screenshot

The built-in "How to use Switchboard" guide, including the "Change the model any time" section added with mid-chat model switching.

![Switchboard help guide](docs/switchboard-help.png)

## Milestones

- Oct 21, 2026: Model Picker core: Auto routing, model groups, attachments, saved web pages, documents read in full, on-demand engines. Renamed to Switchboard.
- Oct 21, 2026: Picture fixes, Apple Notes/Pages tools, menu bar icon, delete-all-chats, speech with macOS 26 SpeechAnalyzer.
- Oct 22, 2026: Apple (built-in) model via Apple Brain; voice click-to-start/stop; new app icon.
- Oct 27, 2026: New look (Beauty M1 and M2), memory bar, Auto approve, vision-aware Auto.
- Oct 29, 2026: Notes (record, search, edit, ask), document reading with OCR, Search my files.
- Nov 1–2, 2026: 3D scenes with 3D Coder, auto-fix, Think harder; Qwen3.5 9B; lean model list.
- Nov 10, 2026: Read aloud on each reply.
- Nov 13, 2026: Read aloud M1 with Kokoro voices and speeds; M2 web search and page reading; M3 hands-free Talk mode; M4 Gemma 4 26B (Big Brain); M5 faster replies through prompt caching.
- Nov 16, 2026: M6 newest Raptor support.
- Nov 18, 2026: M7 Typd dictation and Open in Finder; M8 spreadsheets; M9 PDFs; M10 reminders; M11 slideshows; M12 PowerPoint, Keynote, and Numbers reading.
- Nov 19, 2026: M13 in-app help guide.
- Nov 23, 2026: M14 Notes flow, result rows with Undo/Open/Edit, Talk pause handling; M15 Talk restart, Auto by job size, Word docs; M16 truthful Reminders and Calendar Undo, today's date for every model, full slideshows.
- Nov 25–27, 2026: Bonsai 2.5 27B added as a hand-pick model, then removed because it slowed the Mac; coding back on Bonsai 9B.
- Dec 11, 2026: Home-folder paths removed from the web app; every reply shows which model answered; **mid-chat model switching** from a button above the message box or the sidebar, with the conversation kept; Help guide fix; README rewrite and milestone self-test.

## Status

An actively developed personal project.
