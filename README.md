# Dotbento

An opinionated bootstrap for the development machines I support:

- macOS with Zsh, Ghostty, Starship, Zed, Neovim, and Pi
- Omarchy Linux with its shell and terminal defaults, plus Zed, Neovim, and Pi

Dotbento intentionally does not replace Omarchy's Bash, Starship, or terminal
configuration.

## Documentation

The [design notes](docs/README.md) explain the decisions and tradeoffs behind
each supported tool:

- [bootstrap](docs/bootstrap.md) and [Git ownership](docs/git.md)
- [Ghostty](docs/ghostty.md), [Zsh](docs/zsh.md), and
  [Starship](docs/starship.md)
- [Neovim](docs/neovim.md), [Zed](docs/zed.md), [VS Code](docs/vscode.md), and
  [Pi](docs/pi.md)
- the shared [visual system](docs/visual-system.md)

## Install

```bash
git clone https://github.com/funsaized/dotbento.git ~/dotbento
cd ~/dotbento

./install.sh --dry-run             # inspect config changes
./install.sh                       # asks before changing files
./install.sh --packages            # also asks before installing dependencies
./install.sh --packages --yes      # approved, non-interactive bootstrap
```

Existing files are moved to `<name>.bak-<timestamp>` before replacement.
Python 3 is required to merge Pi settings. Package installation never happens
unless `--packages` is passed. Without
`--yes`, all changes require interactive approval.

Dotbento detects macOS and Omarchy Linux. Other platforms stop without making
changes.

## What gets configured

| Config | macOS | Omarchy Linux |
|---|---:|---:|
| Zed | settings and keymap merge | settings and keymap merge |
| Neovim | symlink | copy |
| Pi | instructions/prompts/skills symlink; settings merge | instructions/prompts/skills symlink; settings merge |
| Git | included from existing config | included from existing config |
| Zsh, Starship, Ghostty | symlink | keep Omarchy defaults |

Neovim is copied on Omarchy because `omarchy-nvim-refresh` owns and replaces
`~/.config/nvim`. Re-run Dotbento after an Omarchy Neovim refresh to restore
this opinionated setup. macOS uses a symlink so edits remain visible to Git.

`XDG_CONFIG_HOME` is respected, falling back to `~/.config`.

## Neovim

The LazyVim setup matches the plugins enabled on the reference Omarchy machine:

- Neo-tree, Snacks explorer, dial, and inc-rename
- Smear cursor animation (`:SmearCursorToggle` to toggle)
- JSON and SchemaStore support
- Markdown rendering and preview
- TypeScript with vtsls (types and navigation)
- Oxc extras: oxlint diagnostics and oxfmt via `<leader>cf`
- DAP core (generic debugger UI) and Neovim-Lua DAP
- the standard LazyVim editing, completion, Git, diagnostics, and UI plugins

On Omarchy, Neovim loads the current theme from
`~/.local/state/omarchy/current/theme/neovim.lua` at startup. On macOS it uses
the bundled Aether/Gruvy Glass fallback. Restart Neovim after changing an
Omarchy theme; Dotbento deliberately avoids a live-reload watcher and a cache of
every possible colorscheme.

Remote sessions retain OSC 52 clipboard support, with Wayland integration on
Omarchy and `pbcopy`/`pbpaste` integration on macOS.

## Zed

Zed uses Vim mode with LazyVim's Space leader. Use `<leader>cf` or
`Alt+Shift+F` to format. JS and TS use vtsls, Oxlint, and Oxfmt, and JSON
and JSONC use Oxfmt.

Run `./install.sh --only=zed` to merge the shared settings and keybindings.
Keep MCP credentials, SSH connections, and local Java paths in your Zed
settings. See [the Zed guide](docs/zed.md) for keybindings and formatter setup.

## VS Code

The optional Dotbento profile carries over Zed's Vim shortcuts, Which Key
menu, Catppuccin theme, and explicit Oxc formatting workflow.

```bash
python3 vscode/export-profile.py > /tmp/Dotbento.code-profile
```

In VS Code, open **File → Preferences → Profiles**, choose **Import Profile**
from the **New Profile** menu, and select the generated file. See the
[VS Code guide](docs/vscode.md) for shortcuts and formatter setup.

## Pi

`pi/AGENTS.md`, the review/planning/handoff templates in `pi/prompts`, and the
`plan-review-adversarial` skill are linked into `~/.pi/agent` (or `PI_CODING_AGENT_DIR`).
The installer merges `pi/settings.json` and `pi/pinata.json` into
machine-local files and backs up changes. Pi enables codemode by default. The merge preserves
unrelated settings, including Pi's theme, packages, and device identity and
[Piñata](https://github.com/funsaized/pinata) settings for local tools and providers.

The model cycle starts with OpenAI GPT-6 Luna at xhigh. It includes GPT-6.3
Astra (Codex and Codex Fast) and GPT-6.2 Astra at medium, GPT-6.2 Sol (OpenAI
and Codex Ultrafast) at low, and DeepSeek V4.1 Flash (`deepseek-flash`) at max.
Pi 1.10.0 includes standard Codex Astra 6.3. For Fast and Ultrafast, install
`pi install npm:pi-openai-codex-fast` and sign in to OpenAI Codex with `/login`.
Per-model compaction reserves are 72k tokens for the OpenAI models and 600k
for DeepSeek; the compaction threshold depends on each model’s catalog window. Cache-miss notices are
enabled. See [context management](docs/pi.md#context-management) for the retained
history budgets and catalog assumptions.
Run `/reload` after resource changes; start a new session to apply startup model
defaults. Existing sessions can restore their previous model.

Use `/review [focus]` in a fresh session for independent adversarial review. It
is a prompt, not an enforced read-only agent or an automatic model switch.

Use `/plan <task>` to investigate and maintain root `PLAN.md`, optionally run
`/plan-review-adversarial [plan-path] [feedback-output-path]` (defaults: `PLAN.md`
and `PLAN-REVIEW.md`), then reconcile feedback in the planning session. Start a
fresh Pi session in the repo and run `/implement-plan [plan-path]` to implement
from that durable handoff. These prompts do not switch models or enforce edit
permissions. See [the planning workflow](docs/pi.md#planning-and-fresh-session-handoff).

Install Pi separately using its [installation instructions](https://pi.dev),
then authenticate with `/login`. `--packages` installs Ponytail and
pi-web-access from reviewed commits, plus Pi Atelier 0.13.0, when `pi` is on
PATH. Ponytail is version 4.10.0. For a Pi-only package install:

```bash
pi install git:github.com/DietrichGebert/ponytail@e3ba2aa6f1e6f0bc4d69eb09c9f0d0a93af56156
pi install git:github.com/nicobailon/pi-web-access@ba36f6a3fad8abad3836e3c005ef7aecf2b886d2
pi install npm:pi-atelier@0.13.0
```

Ponytail starts in its own default mode (`full` unless configured otherwise).
Use `/ponytail status` to inspect it or `/ponytail off` to disable it for a
session. Pi Atelier adds a status rail and live sidebar (`/atelier` or F6); its
preferences remain in the local `pi-atelier.json`. Herdr's Pi integration
remains managed by Herdr, not Dotbento.

### Web access and Tavily credentials

On Omarchy, Pi uses the bundled `web_search` and `web_fetch` when available.
The installer disables search in `pi-web-access` and keeps its content tools.
It also migrates an existing Piñata `webExtension` pointing at Dotbento's
`pi-web-access` checkout so workers use Omarchy for `web_search` and keep
`web_enable`, `fetch_content`, and `get_search_content` from `pi-web-access`.
Omarchy defaults to keyless Exa. To use Tavily, supply `TAVILY_API_KEY` in the
environment where Pi runs. Restart Pi and start fresh Piñata workers after migration.

On macOS, `pi-web-access` provides both search and content tools.
`pi/web-search.json` contains **no key**. The installer merges it into a private
machine-local file. Its search policy selects Tavily. Its page fetching uses
direct HTTP, with browser cookies and hosted extraction fallbacks disabled.
Curator UI, summary generation by default, source-check tooling, and video
features are disabled to keep the initial setup small.

pi-web-access chooses its config path differently from Pi itself:

1. `$PI_CODING_AGENT_DIR/web-search.json` when that variable is set.
2. With `XDG_CONFIG_HOME`, `$XDG_CONFIG_HOME/pi/web-search.json`, unless only the
   legacy `~/.pi/web-search.json` already exists.
3. Otherwise `~/.pi/agent/web-search.json`, with the same legacy-file fallback.

Supply `TAVILY_API_KEY` through a private shell/secret-manager setup, or set
`tavilyApiKey` **only in the machine-local config**. That field also supports an
environment reference such as `${TAVILY_API_KEY}` or a trusted `!command` secret
resolver. Never put the actual key in `pi/web-search.json`, shell commands saved
in history, or repository files. Installation preserves local credentials;
config and backup files are restricted to mode `0600`.

Restart Pi after installation or config changes. When `pi-web-access` supplies
search, it needs a Tavily key and uses Tavily exclusively.

## macOS shell

The Zsh setup initializes Starship, direnv, zoxide, fzf, and optional language
toolchains when they are installed. Homebrew's actual prefix is detected rather
than assuming `/opt/homebrew`.

`--packages` installs the command-line tools, Zsh plugins, Ghostty, Zed,
and the required Nerd Font through Homebrew. Operator Mono remains an
optional commercial font.

## Omarchy

Omarchy's Bash aliases, prompt, terminal, and package conventions remain in
charge. `--packages` uses `omarchy pkg add` only for the editor/tooling packages
Dotbento needs; it does not install a second shell stack.

## Git identity

Dotbento adds its shared Git settings as an include in the global config Git
already uses: `~/.gitconfig` when present, otherwise
`$XDG_CONFIG_HOME/git/config`. Existing identity and credential helpers remain
untouched, and the repository does not track a name or email:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

## Verification

```bash
./scripts/scan-secrets.sh
bash -n install.sh scripts/scan-secrets.sh zsh/.zshrc
python3 -m unittest discover -s scripts -p 'test_*.py'
XDG_CONFIG_HOME="$PWD" nvim --headless +qa
```
