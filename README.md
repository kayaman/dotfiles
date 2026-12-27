# dotfiles

```sh
bash <(curl -fsSL https://dot.ai-assisted.dev)
```

A clean, modern **Zsh** setup with **Oh My Zsh** and a custom two-line prompt, tailored for developers.

Supports **Linux (openSUSE Tumbleweed / Ubuntu / Fedora / Raspberry Pi OS)**.

## Features

- **Shell:** Zsh + Oh My Zsh
- **Prompt:** custom two-line PROMPT in `.zshrc` (uses OMZ's `git_prompt_info`; no external prompt manager)
- **Plugins:** `zsh-autosuggestions`, `zsh-syntax-highlighting`, `zsh-completions`
- **Modern CLI Tools:**
  - [eza](https://eza.rocks) (better `ls`)
  - [bat](https://github.com/sharkdp/bat) (better `cat`)
  - [fzf](https://github.com/junegunn/fzf) (fuzzy finder)
  - [ripgrep](https://github.com/BurntSushi/ripgrep) (better `grep`)
  - [fd](https://github.com/sharkdp/fd) (better `find`)
  - [delta](https://github.com/dandavison/delta) (better `git diff`)
- **Development Managers:** `nvm` (Node), `uv` (Python), `rustup` (Rust)
- **DevOps:** [gh](https://cli.github.com) (GitHub CLI), [terraform](https://www.terraform.io), [aws-cli](https://aws.amazon.com/cli/) v2
- **Containers:** Podman + podman-compose + podman-docker on all Linux targets; Buildah + Distrobox on openSUSE/Fedora (`docker` resolves to Podman via the `podman-docker` shim)

> Note: Zed editor is x86_64-only on Linux and is automatically skipped on ARM (Raspberry Pi).

## Installation

### One-liner (recommended)

```bash
bash <(curl -fsSL https://dot.ai-assisted.dev)
```

The bootstrap script clones the repo to `~/Projects/dotfiles` (override with `DOTFILES_DIR=~/your/path`) and runs `install.sh`. If the repo is already present it pulls the latest changes instead of re-cloning. The short URL is served via CloudFront — see [`terraform/`](terraform/) for the infrastructure.

### Manual installation

Clone the repository to your preferred location (e.g., `~/Projects/dotfiles`):

```bash
git clone https://github.com/kayaman/dotfiles.git ~/Projects/dotfiles
cd ~/Projects/dotfiles
```

#### Native Linux (openSUSE / Ubuntu / Fedora)

Installs the full suite of CLI tools, dev environments, and container engines (Podman + podman-compose + podman-docker, plus Buildah + Distrobox on openSUSE/Fedora).

```bash
bash install.sh
```

#### Raspberry Pi OS (64-bit)

Same installer as native Linux — Pi is detected automatically via `/proc/device-tree/model`. Architecture-specific downloads (e.g. SOPS) and ARM-incompatible tools (Zed) are handled.

```bash
bash install.sh
```

### Selecting components

The installer installs everything by default **except** Claude Code, Codex, Copilot, and OpenCode, which are opt-in. Use `--with` / `--without` to override:

```bash
bash install.sh --with claude              # also install the Claude CLI + config
bash install.sh --with opencode            # install OpenCode
bash install.sh --without keyd              # skip key remapping
bash install.sh --without podman           # skip Podman and friends
bash install.sh --with claude --without chrome,vscode
bash install.sh --help                     # list all components and their defaults
```

Flags work with the one-liner too: `bash <(curl -fsSL https://dot.ai-assisted.dev) --with claude`. Names may be comma-separated or the flag repeated.

Toggleable components: `cursor`, `android`, `omz`, `nvm`, `uv`, `rust`, `sops`, `zed`, `claude` (opt-in), `codex` (opt-in), `copilot` (opt-in), `opencode` (opt-in), `keyd`, `solaar`, `lefthook`, `gh`, `terraform`, `aws-cli`, `vscode`, `podman`, `alacritty`, `ghostty`, `chrome`, `cedilla`, `shell`, `fonts` (JetBrainsMono Nerd Font), `git-config` (git identity from `dotfiles.toml`), `dot-filter` (secret-redaction git filter). To add a new one, register it in `COMPONENT_DEFAULT` in `install.sh`, guard its install step with `run_component <name> <fn>`, and add a presence probe to `component_present`.

### OpenCode

`--with opencode` installs the OpenCode CLI via its official installer, without
changing shell startup files. It installs to `~/.opencode/bin`, which the Zsh
config adds to `PATH`. Linux x86_64 and ARM64 are supported; OpenCode also
requires SSE4.2 and POPCNT on x86_64. Run `opencode` to connect a provider.

### Keyboard remapping with keyd

keyd installs by default from its pinned upstream release if necessary,
validates the config, and enables and reloads the systemd service. This requires
sudo, a running systemd, and keyd 2.6 or newer. The config maps **Insert to
Backspace** and **Caps Lock to Shift** on all matched keyboards. In a GNOME
session, the installer also adds **Super+Shift+S** to the screenshot interface
shortcuts, preserving existing bindings. This handles keyboards whose screenshot
key emits that shortcut. keyd can also match some devices that emit keyboard
events; edit the IDs if needed.

In GNOME, the installer also registers **Ctrl+Alt+Shift+Super+Space** to open
the **Emoji Picker** app through `emoji-picker`. This handles keyboards whose
emoji key sends that chord. The Emoji Picker app must be installed.

Tap **Right Alt** to focus Ghostty and **Right Ctrl** to focus Chrome. Holding
either key retains its modifier function. The GNOME installer uses the app
switcher shortcuts and places both apps among the first nine Favorites, moving
them when necessary. Both desktop applications must be installed.

The **Calculator** key opens the **Laizy PWA** in GNOME. keyd turns it into
Ctrl+Alt+Shift+Super+F15, which the installer registers as a GNOME custom
shortcut. The PWA must be installed as the `chrome-dlikfckfjbbkflfoaclfflgdhmpcjmdl-Default` desktop app.

The stowed `~/.config/keyd/default.conf` is the source, not a file the daemon
reads. The installer copies it to `/etc/keyd/default.conf` and keeps a root-owned
baseline at `/etc/keyd/.dotfiles-default` so later runs can update unmodified
managed copies. A different existing config or a symlink is left untouched;
preserve or merge it manually before running the installer again. After editing
the source, rerun `bash install.sh` to validate and apply it. Use
`bash install.sh doctor` to check the file and service. To disable
remapping, run `sudo systemctl disable --now keyd`. For a broken keymap, keyd's
emergency sequence is **Backspace + Escape + Enter**. Uninstalling dotfiles
does not stop keyd or remove its system config.

### Claude key with Solaar

The **Screen Lock** key on the Logitech MX Keys S toggles the Claude
extension's side panel in Chrome (its **Ctrl+E** shortcut). The key sends
Super+L, which keyd cannot tell apart from a typed Super+L, so Solaar handles it
instead: the installer installs Solaar if needed, diverts the key over HID++,
and the stowed `~/.config/solaar/rules.yaml` presses Ctrl+E. **Super+L still
locks the screen.** Ctrl+E goes to the focused window, so use the key in Chrome.

The keyboard must be connected to this computer when the installer runs;
otherwise it warns and you can rerun it later. Solaar reads its rules only at
startup, so the installer restarts it when the rules changed. If Solaar is not
running, the key locks the screen as usual. To undo the diversion, run
`solaar config 'MX Keys S' divert-keys 'Screen Lock' Regular`.

### Dry run, health check, uninstall

```bash
bash install.sh --dry-run     # show what a run would install — no sudo, no changes
bash install.sh doctor        # verify an installed machine: components, symlinks, config
bash install.sh --verbose     # echo every command (set -x) for debugging
bash install.sh --uninstall   # remove all stow symlinks; print (don't run) tool removal cmds
```

`doctor` exits non-zero if any enabled component is missing or any stow-managed file doesn't resolve into the repo — CI runs it after every install test. `--uninstall --dry-run` composes: preview removal without touching disk.

### Cursor AppImage

The default `cursor` component installs the official Linux AppImage for x86_64 or
ARM64, the FUSE 2 runtime, a `cursor` command, and a desktop menu entry. ARM32 is
skipped. The AppImage lives in `~/.local/share/cursor/Cursor.AppImage`; re-running
the installer preserves an existing executable. The download release series is
set by `CURSOR_VERSION` in `install.sh` using [Cursor's official downloads](https://cursor.com/download).
Skip with `bash install.sh --without cursor`. Launch with `cursor .` or the app menu.

### Android development

The default `android` component installs Android Studio and its bundled JDK, SDK command-line tools,
ADB/Fastboot, Android API 36 and build tools, emulator with a Google APIs x86_64 image,
NDK and CMake. Official Studio and command-line archives are checksum-verified.
Linux x86_64 is supported; ARM hosts skip this component. Skip with `--without android`.

Studio lives in `~/.local/share/android-studio`; the SDK defaults to `~/Android/Sdk`
(or `ANDROID_HOME` / `ANDROID_SDK_ROOT`). Restart Zsh to load the SDK paths and bundled
`JAVA_HOME` unless you already set one. Launch `android-studio` or use the desktop menu.
The installer prompts for SDK licenses. Downloads require several GB of disk space.

Create an AVD in Studio's Device Manager. For acceleration, enable CPU virtualization
and ensure your user can access `/dev/kvm` (usually join the `kvm` group, then log out
and back in). For a physical device, enable USB debugging and approve the computer
on the device; check with `adb devices`. Distribution packages supply USB rules.
Use each project's `./gradlew` for Gradle and Kotlin versions.

Override SDK package versions with `ANDROID_API`, `ANDROID_BUILD_TOOLS`, `ANDROID_NDK`,
and `ANDROID_CMAKE` when running the installer or doctor. Install extra platforms via
`sdkmanager` or Studio's SDK Manager. See the [official SDK manager documentation](https://developer.android.com/tools/sdkmanager).
The headless container install matrix skips this large GUI component.

### Crash-proof tmux sessions (`tmux-persist`)

The `tmux-persist` component (on by default) makes tmux sessions survive a crash
or reboot. [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) and
[tmux-continuum](https://github.com/tmux-plugins/tmux-continuum), configured at
the end of the stowed `tmux.conf`, save every session, window, pane directory
and visible scrollback every 15 minutes, and restore the last save when the tmux
server starts. A systemd user unit, `tmux-persist.service`, starts that server at
boot (linger is enabled when allowed), so the sessions come back with no login or
keypress. Panes running Claude Code are relaunched as `claude --continue`, which
resumes that directory's latest conversation. Save by hand with `prefix + Ctrl-s`
and restore with `prefix + Ctrl-r`.

The plugins live in `~/.tmux/plugins`, outside the stowed `~/.config/tmux`. The
unit is copied rather than linked. Without a systemd user manager (containers),
only the plugins are installed. `install.sh doctor` also fails if a running tmux
server has lost continuum's save hook. Never run `systemctl --user stop
tmux-persist.service`: stopping it kills every tmux session.

### Versions

Tool versions (sops, lefthook, gh, terraform, nvm, nerd-fonts, shfmt, keyd) are pinned at the top of `install.sh` for reproducible installs; [Renovate](https://docs.renovatebot.com) bumps them via PRs validated by CI (see `.github/renovate.json5` — requires the Renovate GitHub app to be enabled on the repo).

## Structure

```
dotfiles/
├── bootstrap.sh                  # One-liner bootstrap: clones repo and runs the right installer
├── install.sh                    # Installer for Native Linux (openSUSE/Ubuntu/Fedora)
├── stow/                         # Stow packages — each is symlinked into $HOME
│   ├── zsh/                      # .zshrc, .aliases, .functions, .path
│   ├── git/                      # .gitconfig, .gitignore_global
│   ├── ripgrep/                  # .config/ripgrep/config
│   ├── readline/                 # .inputrc
│   ├── tree/                     # .treeglobal (global ignore patterns for tree)
│   ├── kitty/                    # .config/kitty/kitty.conf
│   ├── keyd/                     # .config/keyd/default.conf
│   ├── solaar/                   # .config/solaar/rules.yaml (Screen Lock key -> Claude panel)
│   ├── ghostty/                  # .config/ghostty/config
│   ├── xcompose/                 # .XCompose (cedilla fix on US keyboard)
│   ├── cedilla/                  # .config/environment.d/cedilla.conf (GTK/Qt cedilla input module)
│   ├── tmux/                     # .config/tmux/tmux.conf (prefix: C-a)
│   ├── vim/                      # .vimrc
│   └── zellij/                   # .config/zellij/config.kdl
├── snippets/                     # Additional shell scripts auto-sourced by .zshrc
├── claude/                       # Curated ~/.claude config (settings, hooks, skills)
├── scripts/                      # Setup scripts
├── systemd/                      # User units copied into place by installer components
└── README.md
```

## Customization

- **Snippets**: Add any `.sh` file to the `snippets/` directory, and it will be automatically sourced by `.zshrc`.
- **Aliases**: Edit `stow/zsh/.aliases` for your custom command shortcuts.
- **Functions**: Add reusable functions to `stow/zsh/.functions`.
- **Configuration & Secrets**: Copy `dotfiles.toml.example` to `dotfiles.toml` to manage your Git identity, API tokens, and feature toggles:
  ```bash
  cp dotfiles.toml.example dotfiles.toml
  # Edit dotfiles.toml with your favorite editor
  ```
  **Advanced**: For encrypted secrets, create `dotfiles.sops.toml` and encrypt it using [SOPS](https://github.com/getsops/sops). If present, it will take precedence and securely decrypt values on-the-fly. Values in the `[secrets]` section are automatically exported as environment variables.
- **Environment**: Use `.env` or `.env.sh` (ignored by git) in your home directory for machine-specific secrets and tokens not managed via SOPS.
- **Claude Code config**: A curated slice of `~/.claude` (`settings.json`, `hooks/`, `skills/`) is versioned under `claude/`. After changing your Claude setup, capture it with `./scripts/claude-sync.sh backup` and commit. On a new machine, run the installer with `--with claude` to install the Claude CLI and restore this config automatically (or run `./scripts/claude-sync.sh restore` directly), reinstalling marketplaces and enabled plugins from `settings.json`. Login tokens (`.credentials.json`) are intentionally **not** synced — run `claude` to authenticate.

## The `dot` command

`dot` is a Zsh function (defined in `stow/zsh/.functions`, available after install) that manages the dotfiles repo and its config/secrets. Run `dot help` for the authoritative list — the commands below mirror it.

| Command | Description |
| --- | --- |
| `dot sync [msg]` | Commit local changes, `pull --rebase`, then push |
| `dot push [msg]` | Commit all changes and push to origin |
| `dot pull` | Pull from origin and re-apply stow links |
| `dot status` | `git status` plus ahead/behind origin |
| `dot diff` | Uncommitted diff (staged + unstaged) |
| `dot edit` | Open the dotfiles repo in `$EDITOR` / `code` |
| `dot cd` | `cd` into the dotfiles directory |
| `dot doctor` | Health check: stow links, required tools, filter hook, startup time, `dotfiles.toml` |
| `dot update` | Pull, re-stow every package, then dry-run the installer |
| `dot config get <section.key>` | Read a value from `dotfiles.toml` |
| `dot config list [section]` | List keys in a section (or all sections) |
| `dot config apply` | Export `[secrets]` into the current shell |
| `dot filter-install` | Register the git clean filter on this machine |
| `dot filter-show` | List active `.dotfilter` patterns |
| `dot filter-add <pattern>` | Append an ERE pattern to `.dotfilter` |
| `dot check` | Dry-run: show lines that would be redacted |
| `dot profiler [--raw]` | Profile shell startup time (slowest-first) |

### Secret redaction (`.dotfilter`)

Add ERE patterns (one per line) to `$DOTFILES/.dotfilter`. At `git add` time, lines matching any pattern are replaced with a redaction marker **in the git index only** — working-tree files are never modified, so your real secrets stay usable locally while staying out of commits. Run `dot filter-install` once per machine to activate the filter.

## After Installation

The installer already sets your git identity (when `dotfiles.toml` has a `[git]` section), registers the secret-redaction filter, and installs JetBrainsMono Nerd Font. What's left:

1. Restart your terminal or run `exec zsh`, and select **JetBrainsMono Nerd Font** in your terminal emulator so prompt symbols render.
2. If you haven't yet, create your config and re-run the git identity step:
   ```bash
   cp dotfiles.toml.example dotfiles.toml   # fill in [git] name/email (+ signingkey)
   ./scripts/setup-git.sh                   # interactive; or --non-interactive from the toml
   ```
3. Set up keys and upload them to GitHub (interactive, need a GitHub token):
   ```bash
   ./scripts/setup-ssh-github.sh            # generate/select an SSH key + upload
   ./scripts/setup-gpg-github.sh            # generate/select a GPG key + upload
   ```
4. Verify the machine: `bash install.sh doctor`. Use `dot config apply` to export `[secrets]` into your shell.
