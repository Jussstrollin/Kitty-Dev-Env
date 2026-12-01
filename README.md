( AI is used in this project, Usage note is at the end !)

# kitty-dev-harness 🚀

A zero-bloat, language-agnostic development workspace orchestrator for [Kitty](https://sw.kovidgoyal.net/kitty/). 

Spins up a complete, tabbed terminal IDE environment in milliseconds—complete with an **adaptive SHA-256 file watcher**, **live syntax-highlighted log stream**, and your favorite terminal editor.

---

## Features

* **Instant Multi-Tab Orchestration:** One command launches your Shell, Auto-Compiler, Live Log Viewer, optional AI Chat, and Editor into organized, named Kitty tabs.
* **Adaptive SHA-256 File Watching:** Watches source trees for changes using cryptographically accurate checksums.
  * Scans `./src/`, `./Source/`, `./Resource/`, and `./Resources/` for file changes (whichever exist).
  * `.dwtignore` support: drop a `.dwtignore` in your project root with `find -path` style globs (e.g. `*/bin/*`, `*/obj/*`, `*.log`) to exclude build artifacts from triggering rebuilds. Editor swap/backup files (`*.swp`, `*~`, `.DS_Store`, …) are always ignored.
  * Duplicate watcher protection: a second instance for the same project exits immediately via `flock`.
  * Debounced: a change must stay stable for one poll interval before compiling, so save-sprees don't spam rebuilds.
  * Manual compile: press `c` (or Enter/Space) in the Compiler tab anytime to force a rebuild — handy when the watcher can't see the file you care about.
  * Automatically backs off from 2s to 5s when idle to save CPU cycles.
  * Avoids `inotify` buffer overflow, pipe deadlocks, and false triggers caused by atomic swap-file writes in Neovim/VS Code.
  * Compile runs in its own session and is killed as a process group on rebuild; exit codes are reported and `notify-send` fires on failure.
* **Live Cool Logs:** Streams only new log bytes through `bat` (append-style, like `tail -f`) without locking file descriptors or re-dumping the whole file. Waits for the log file to be created if it doesn't exist yet.
* **Editor & Language Agnostic:** Works with **Neovim, Helix, Vim, Micro, or Nano** (including multi-word commands like `nvim --clean`), and any language that can run a build script (`dotnet`, `cargo`, `make`, `gcc`, `zig`, `go`).
* **Optional AI Chat Tab:** Spawn a tab running any CLI chatbot command (e.g. `agy --conversation=...`) alongside your workspace with `-ai`.
* **Relative Paths Welcome:** `-r`, `-c`, and `-l` all accept relative paths (resolved against your current directory). `-r` defaults to the current directory if omitted.
* **Non-Intrusive Tabs:** Spawned tabs use `--dont-take-focus`, so your editor tab keeps focus.
* **Defensive Shell Design:** Flag parsing, executable bit validation (`-x`), path checks, kitty preflight (remote control, `gum`, `bat`), and clean exit codes.

---

## Workspace Layout

When launched, your Kitty window is organized into up to 5 dedicated tabs:

```
┌──────────────────────────────────────────────────────────────────────────────────────┐
│                                                                                      │
│                                                                                      │
│                                      $EDITOR .                                       │
│                              (Neovim / Helix / etc.)                                 │
│                                                                                      │  
├──────────────────────────────────────────────────────────────────────────────────────┤
│ [Project | Editor] [Project | TERM] [Project | Compiler] [Project | Log] [Proj | AI]│
└──────────────────────────────────────────────────────────────────────────────────────┘
```

* **Editor Tab:** Automatically sets the Kitty window title and opens your editor inside the project root.
* **Terminal Tab:** A clean shell ready for ad-hoc commands, Git, or running tests.
* **Compiler Tab:** Runs `Watch_Build.sh`—watches `src/`, `Source/`, and `Resources/`, triggering your compile script upon file change.
* **Log Tab** *(Optional)*: Runs `Watch_Log.sh`—tails your log file and displays updates cleanly using `bat`. Only spawned if `-l` is provided.
* **AI Chat Tab** *(Optional)*: Spawns a tab running your chosen CLI chatbot. Only spawned if `-ai` is provided.

---

## Prerequisites

Ensure you have the following installed on your system:

* **Kitty Terminal**
* **bat** (for syntax-highlighted log streaming):
  ```bash
  # Arch / EndeavourOS
  sudo pacman -S bat
  # Ubuntu / Debian
  sudo apt install bat
  # Fedora
  sudo dnf install bat
  ```
* **Coreutils** (`sha256sum`, `find`, `sort`, `cut` — standard on all Linux distros)

* **NOTE** `Watch_Build.sh` requires **gum** for its compile prompt.

> [!NOTE]  
> Kitty must allow remote control. Ensure this line is present in `~/.config/kitty/kitty.conf`:  
> ```conf
> allow_remote_control yes
> ```

> [!IMPORTANT]
> `Watch_Build.sh` needs **at least one** of `src/`, `Source/`, `Resource/`, or `Resources/` to exist inside your project root, or it will exit with an error. If your build writes artifacts inside those directories, add patterns for them to `.dwtignore` (see below) or you'll get a rebuild loop.

---

## Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Jussstrollin/Kitty-Dev-Env.git
   cd Kitty-Dev-Env
   ```

2. ** READ THE SOURCE FILE, you should learn to read for malicious things. **

3. **Make scripts executable:**
   ```bash
   chmod +x *.sh
   ```

4. *(Optional)* Add to your `$PATH` or create a convenient alias:
   ```bash
   ln -s "$(pwd)/Dev_DWT.sh" ~/.local/bin/dev-harness
   ```

---

## Usage

```bash
./Dev_DWT.sh -c <COMPILE_SCRIPT> -e <EDITOR> [-r <PROJECT_ROOT>] [-l <LOG_FILE>] [-n <NAME>] [-ai "<AI COMMAND LINE>"]
```

### Options

| Flag | Argument | Description | Required? |
| :--- | :--- | :--- | :---: |
| `-c`, `--CompileScript` | `Compile.sh` | Path to your executable compile script (relative ok) | **Yes** |
| `-e`, `--Editor` | `nvim` / `nvim --clean` | Editor command line (first word must be in `$PATH`) | **Yes** |
| `-r`, `--Root` | `.` / `/path/to/project` | Project root directory (default: current directory) | No |
| `-l`, `--LogFile` | `Latest.log` | Path to your application's output log (created on demand if missing) | No |
| `-n`, `--Name` | `"MyProject"` | Custom prefix for Kitty tab titles (Default: `Project`) | No |
| `-ai`, `--AI` | `"agy --conversation=..."` | Full AI command line to open in a dedicated AI tab (quote it) | No |
| `-h`, `--help` | — | Display the help menu and exit | No |

### `.dwtignore`

Place a `.dwtignore` file in your project root to exclude paths from the build watcher. Each line is a `find -path` style glob matched against the full path — `*` matches across `/`:

```
# .dwtignore
*/bin/*
*/obj/*
*.log
Latest.log
```

### Example

How i Use mine (its shoved in an alias in zsh):

```bash
./Dev_DWT.sh \
  -r ~/Projects/DefenseWithTowers \
  -c ~/Projects/DefenseWithTowers/Compile.sh \
  -l ~/Projects/DefenseWithTowers/Latest.log \
  -e nvim \
  -n "DWT"
```

With an AI tab :
```bash
./Dev_DWT.sh \
  -r ~/Projects/DefenseWithTowers \
  -c ~/Projects/DefenseWithTowers/Compile.sh \
  -e nvim \
  -n "DWT" \
  -ai "agy --conversation=3c374e40-b3a0-493d-a4a5-f413d0e11f08"
```

---

## How It Works (Behind the Scenes)

```mermaid
flowchart TD
    Launch["./Dev_DWT.sh"] --> Check{"Validate Paths & Executable Bits"}
    Check --> Pre{"Preflight: kitty, remote control, gum, bat"}
    Pre -->|Valid| Tabs["Kitty IPC: Spawn Tabs (--dont-take-focus)"]
    
    Tabs --> T1["Tab: TERM (always)"]
    Tabs --> T2["Tab: Compiler (always)"]
    Tabs --> T3{"Log provided?"}
    Tabs --> T4{"AI provided?"}

    T3 -->|Yes| SpawnLog["Tab: Watch_Log.sh"]
    T3 -->|No| SkipLog["(no log tab)"]
    T4 -->|Yes| SpawnAI["Tab: AI Chat Command"]
    T4 -->|No| SkipAI["(no AI tab)"]

    Launch --> Ed["Editor opens in current tab (keeps focus)"]
    
    subgraph Watch_Build Loop
        T2 --> LockB{"flock: already watching?"}
        LockB -->|Yes| ExitB["Exit : duplicate watcher"]
        LockB -->|No| HashB["SHA-256 of src/ Source/ Resource/ Resources/"]
        HashB --> ExB["minus .dwtignore + built-in swap/backup patterns"]
        ExB --> CompB{"Hash Changed?"}
        CompB -->|No| BackoffB["Adaptive Backoff (up to 5s)"]
        CompB -->|Yes| PendB{"Stable for 1 poll?"}
        PendB -->|No| PendB2["Record pending hash, repoll"]
        PendB -->|Yes| RunBuild["Kill old compile group, run CompileScript"]
        RunBuild --> StatB["Report exit code / notify-send on failure"]
    end

    subgraph Watch_Log Loop
        SpawnLog --> WaitL{"Log file exists?"}
        WaitL -->|No| WaitL
        WaitL -->|Yes| HashL["Fingerprint: size + SHA-256 of last 1MiB"]
        HashL --> CompL{"Changed?"}
        CompL -->|No| BackoffL["Sleep & Poll (1-3s)"]
        CompL -->|Yes| StreamL["bat only the new bytes (append-style)"]
    end
```

---

## License

This project is open-source and available under the [MIT License](LICENSE).

---

## Acknowledgements :
Big thanks for the creator and maintainers of [bat](https://github.com/sharkdp/bat/) for providing such a cooler cat.

While not directly used in this project, another thanks to the creator and contributors of [gum](https://github.com/charmbracelet/gum) for such a noob friendly Terminal UI creation.

And lastly, for the creator and maintainers of [Kitty](https://sw.kovidgoyal.net/kitty/) for making a noob friendly IPC controls thingy.

---

## Ai usage :
    I WROTE almost all the lines, AI, more specifically AGY : Gemini (HIGH), is there to glaze and trash talk me for making mistakes (provide correction) alongside common mistakes/things overlooked.
    
    tho, It did write the majority of this README, im way too lazy to document this. but i did add corrections here and there.
