# agy-customizations-for-everyday

[![CI](https://github.com/racastellanosm/agy-customizations-for-everyday/actions/workflows/ci.yml/badge.svg)](https://github.com/racastellanosm/agy-customizations-for-everyday/actions/workflows/ci.yml)
[![Bash](https://img.shields.io/badge/Bash-3.2%2B-4EAA25?logo=gnubash&logoColor=white)](#requirements)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Linux-blue)](#requirements)
[![Runtime](https://img.shields.io/badge/Runtime-Zero%20Node%20%2F%20Python-orange)](#why-agy-customizations-for-everyday)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Lightweight, zero-dependency Bash scripts to make **Google Antigravity CLI (`agy`)** much more informative — featuring a **dynamic terminal window title** and a **2-line IDE-style HUD status line**.

![Antigravity CLI custom title and status line](docs/preview.png)

---

## Why `agy-customizations-for-everyday`?

- **Zero heavy runtimes:** Two self-contained Bash scripts using only `jq` and `git` (optional), compatible even with macOS's stock **Bash 3.2**. No Node.js, Python, or build steps required.
- **Real Orchestrator visibility (Planner + Executor + effort):** Displays both the active **Planner** and **Executor** models along with their thinking effort levels dynamically (resolving from `stdin`, `settings.json`, and live `transcript.jsonl`).
- **Provider-aware 5h & 7d quotas:** Shows only the 2 relevant rolling windows (`5h` and `7d`), automatically switching between **Gemini** (`gemini-*`) and **3rd-party** (`3p-*`, e.g., Claude / GPT) quota buckets based on the active model.
- **Adaptive IDE-style HUD layout:** Aligns Model & Plan Tier on the left and Folder & Git branch on the right (Line 1), and Context & Quotas on the left with Agent Status on the right (Line 2) using `terminal_width` — gracefully falling back to compact left alignment in narrow splits.
- **Dynamic window title included:** Syncs your terminal window/tab title with the active conversation name (including `/rename`), with clean fallbacks to the current folder name.
- **Nerd Font icons + Unicode fallback:** Crisp 24-bit TrueColor ANSI palette with Nerd Font glyphs out of the box, plus a 1-env-var Unicode fallback (`AGY_USE_NERD_FONT=0`).

---

## What's Included

| Script | Purpose | Key Details |
| :--- | :--- | :--- |
| [`bin/agy-statusline.sh`](bin/agy-statusline.sh) | 2-line TUI HUD status line | Model / Orchestrator (Planner + Executor), Plan Tier, Folder, Git branch + dirty `*`, Context bar + token counts (`82k/1M`), 5h/7d Usage bars + refresh countdowns, Background tasks (`task_count`), Agent State |
| [`bin/agy-title.sh`](bin/agy-title.sh) | Dynamic terminal window title | Tracks `conversation_title` (fallback to folder name or `"Antigravity"`), truncates cleanly at 60 chars |

---

## Requirements

- **Antigravity CLI (`agy`)**
- **`jq`** (`brew install jq` on macOS, `apt install jq` on Debian/Ubuntu)
- **`git`** *(optional, for branch & dirty status)*
- **A Nerd Font** *(recommended for icons, e.g. FiraCode Nerd Font)*:
  ```bash
  brew install --cask font-fira-code-nerd-font
  ```
  *(If you prefer standard Unicode without installing a Nerd Font, set `AGY_USE_NERD_FONT=0`.)*

---

## Quick Start

1. **Clone the repository:**
   ```bash
   git clone https://github.com/racastellanosm/agy-customizations-for-everyday.git ~/.agy-customizations-for-everyday
   ```

2. **Ensure both scripts are executable:**
   ```bash
   chmod +x ~/.agy-customizations-for-everyday/bin/agy-statusline.sh ~/.agy-customizations-for-everyday/bin/agy-title.sh
   ```

3. **Configure `~/.gemini/antigravity-cli/settings.json`:**
   ```json
   {
     "title": {
       "type": "command",
       "command": "$HOME/.agy-customizations-for-everyday/bin/agy-title.sh",
       "enabled": true
     },
     "statusLine": {
       "type": "command",
       "command": "$HOME/.agy-customizations-for-everyday/bin/agy-statusline.sh",
       "enabled": true
     }
   }
   ```
   Restart `agy` (or run `/statusline` and `/title on` inside `agy`) to apply.

---

## Configuration & Local Testing

### Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `AGY_USE_NERD_FONT` | `1` | `1` for Nerd Font glyphs, `0` for standard Unicode fallbacks |
| `AGY_STATUSLINE_DEBUG` | `0` | Set to `1` to dump the raw `stdin` JSON payload to `/tmp/agy-statusline-debug.json` |
| `AGY_SETTINGS_FILE` | `$HOME/.gemini/antigravity-cli/settings.json` | Path to `agy` settings for Orchestrator fallback |

### Testing Locally

You can test either script directly by piping a sample JSON payload via `stdin`:

```bash
printf '{"model":{"display_name":"Gemini 4 Neon (High)","effort":"high"},"plan_tier":"Google AI Pro","workspace":{"current_dir":"'"$PWD"'"},"agent_state":"idle","context_window":{"used_percentage":14},"quota":{"gemini-5h":{"remaining_fraction":0.88,"reset_in_seconds":8900},"gemini-weekly":{"remaining_fraction":0.83,"reset_in_seconds":450000}},"terminal_width":120}' \
  | ~/.agy-customizations-for-everyday/bin/agy-statusline.sh
```

---

## Contributing

Contributions are welcome!

- **Core principles:** Keep both scripts single-file, **Bash 3.2-compatible** (avoid `${var,,}`, `declare -A`, `mapfile`), fast, and free of heavy runtimes.
- **Before opening a PR:**
  1. Run syntax checks: `bash -n bin/agy-statusline.sh bin/agy-title.sh tests/run_tests.sh`
  2. Run the test suite: `./tests/run_tests.sh`
- **Ideas welcome:** Linux / WSL verification, optional color themes (e.g., Catppuccin / Tokyo Night), module visibility toggles, and support for new `agy` model/tier formats.

---

## License & Inspiration

- Released under the [MIT License](LICENSE).
- Visual layout inspired by [`chahine/agy-statusline`](https://github.com/chahine/agy-statusline).
