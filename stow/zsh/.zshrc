#!/usr/bin/env zsh

# ── Profiling Infrastructure ─────────────────────────────────
# Activated by: ZSH_PROF=1 zsh   or   dot profiler
# Writes structured timing data to $ZSH_PROF_LOG (tab-separated).
# Wraps source/. to auto-instrument every sourced file.
if [[ -n "$ZSH_PROF" ]]; then
    zmodload zsh/datetime
    zsh_start_time=$EPOCHREALTIME
    zsh_last_time=$zsh_start_time
    : "${ZSH_PROF_LOG:=/tmp/zsh-profile-$$.log}"
    export ZSH_PROF_LOG
    : > "$ZSH_PROF_LOG"

    log_step() {
        local now=$EPOCHREALTIME
        local delta=$(( (now - zsh_last_time) * 1000 ))
        local elapsed=$(( (now - zsh_start_time) * 1000 ))
        printf "%0.2f\t%0.2f\t%s\n" "$elapsed" "$delta" "$1" >> "$ZSH_PROF_LOG"
        zsh_last_time=$now
    }

    # Wrap source/. to auto-log every sourced file
    _prof_source() {
        local _pf="$1"
        local _pl="${_pf/$HOME/~}"
        log_step "source:begin $_pl"
        builtin source "$@"
        local _rc=$?
        log_step "source:end   $_pl"
        return $_rc
    }
    alias source='_prof_source'
    alias .='_prof_source'
else
    log_step() { :; }
fi

log_step "Starting .zshrc"

# ── Oh My Zsh ────────────────────────────────────────────────
export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME=""

plugins=(
    git
    zsh-autosuggestions
    zsh-syntax-highlighting
)

# Render git_prompt_info synchronously so the branch shows on the very
# first prompt (OMZ defaults to async, which only populates after a redraw).
zstyle ':omz:alpha:lib:git' async-prompt no

if [[ -d "$ZSH/custom/plugins/zsh-completions" ]]; then
    plugins+=(zsh-completions)
    [[ -d "$ZSH/custom/plugins/zsh-completions/src" ]] && \
        fpath+="$ZSH/custom/plugins/zsh-completions/src"
fi

log_step "Loading Oh My Zsh"
source "$ZSH/oh-my-zsh.sh"
log_step "Oh My Zsh loaded"

# ── zsh-syntax-highlighting: explicit styles ──────────────────
# Defaults set only [arg0]=fg=green (no bold), which is invisible on many themes.
typeset -gA ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[arg0]='fg=green,bold'
ZSH_HIGHLIGHT_STYLES[arg0_command]='fg=green,bold'
ZSH_HIGHLIGHT_STYLES[arg0_alias]='fg=cyan,bold'
ZSH_HIGHLIGHT_STYLES[arg0_builtin]='fg=green,bold'
ZSH_HIGHLIGHT_STYLES[arg0_function]='fg=green,bold'
ZSH_HIGHLIGHT_STYLES[arg0_precommand]='fg=green,bold,underline'
ZSH_HIGHLIGHT_STYLES[arg0_hashed-command]='fg=green,bold'
ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=red,bold'

# ── Custom config ─────────────────────────────────────────────
if [[ -z "${DOTFILES:-}" ]]; then
    # ${(%):-%N} expands to the path of the currently sourced file in zsh
    local zshrc_path=${(%):-%N}
    if [[ -n "$zshrc_path" ]]; then
        DOTFILES="${zshrc_path:A:h:h:h}" # stow/zsh/.zshrc -> dotfiles root
    else
        DOTFILES="$HOME/Projects/dotfiles"
    fi
fi
export DOTFILES

source_if_exists() {
    [[ -s "$1" ]] || return 0
    # LOCAL_OPTIONS reverts any shell options the file changes (e.g. a stray
    # `set -e`) when this function returns, so a buggy sourced file can't abort
    # the rest of init; `return 0` keeps a non-zero exit from propagating.
    setopt local_options
    . "$1"
    return 0
}

# Fedora's /etc/profile.d defaults EDITOR to nano; ~/.env can still override this.
command -v vim &>/dev/null && export EDITOR=vim VISUAL=vim

log_step "Sourcing env/aliases/functions"
source_if_exists "$HOME/.env"
source_if_exists "$HOME/.env.sh"
source_if_exists "$HOME/.path"
source_if_exists "$HOME/.aliases"
source_if_exists "$HOME/.functions"

# Source all scripts in snippets directory
if [[ -d "$DOTFILES/snippets" ]]; then
    log_step "Sourcing snippets"
    for snippet in "$DOTFILES"/snippets/*.sh; do
        [[ -r "$snippet" ]] && source "$snippet"
    done
fi

# ── GPG TTY ──────────────────────────────────────────────────
if [[ -t 0 ]]; then
    _gpg_tty=$(tty 2>/dev/null) && export GPG_TTY="$_gpg_tty"
    unset _gpg_tty
fi

# ── Prompt (two-line, OMZ-powered, no external prompt manager) ──
# git_prompt_info comes from OMZ's lib/git.zsh and is available
# regardless of ZSH_THEME — so we set ZSH_THEME="" above and drive
# PROMPT ourselves.
ZSH_THEME_GIT_PROMPT_PREFIX="%F{8}on%f %F{magenta}  "
ZSH_THEME_GIT_PROMPT_SUFFIX="%f "
ZSH_THEME_GIT_PROMPT_DIRTY=" %F{yellow}!%f"
ZSH_THEME_GIT_PROMPT_CLEAN=""

PROMPT='%F{8}╭─%f %F{cyan}%n%f%F{8}@%f%F{cyan}%m%f  %F{blue}%~%f $(git_prompt_info)
%F{8}╰─%f %(?.%F{green}.%F{red})❯%f '
RPROMPT='%F{8}%*%f'

# ── Ghostty cockpit ───────────────────────────────────────────
nexus() { python3 "$HOME/.config/ghostty/nexus.py" }
if [[ -o interactive && "$TERM_PROGRAM" == ghostty && -t 1 ]]; then
    _nexus_prompt_stats() {
        local stats
        stats=$(python3 "$HOME/.config/ghostty/nexus.py" --status 2>/dev/null)
        RPROMPT="${stats} %F{8}%*%f"
    }
    _nexus_prompt_tick() {
        # sched also fires between commands, when ZLE is inactive; precmd
        # has already refreshed the stats there.
        if zle; then
            _nexus_prompt_stats
            zle reset-prompt
        fi
        sched +3 _nexus_prompt_tick
    }
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _nexus_prompt_stats
    zmodload zsh/sched
    _nexus_prompt_stats
    sched +3 _nexus_prompt_tick
fi

# ── NVM (Lazy Load Optimization) ──────────────────────────────
log_step "NVM setup (lazy)"
# Prefer an existing installation if an inherited path is stale.
if [[ ! -s "${NVM_DIR:-}/nvm.sh" ]]; then
    if [[ -s "${XDG_CONFIG_HOME:-$HOME/.config}/nvm/nvm.sh" ]]; then
        NVM_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/nvm"
    elif [[ -s "$HOME/.nvm/nvm.sh" ]]; then
        NVM_DIR="$HOME/.nvm"
    else
        NVM_DIR="${NVM_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/nvm}"
    fi
fi
export NVM_DIR
load_nvm() {
    log_step "Loading NVM (first use)"
    unset -f nvm node npm npx
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
}
nvm()  { load_nvm; nvm "$@"; }
node() { load_nvm; node "$@"; }
npm()  { load_nvm; npm "$@"; }
npx()  { load_nvm; npx "$@"; }

# ── External Tools ────────────────────────────────────────────
log_step "Flutter"
_add_to_path "$HOME/flutter/bin"

# Bun — PATH is already added by .path. The completion file is heavy
# (compdef machinery), so it loads on first `bun`/`bunx` invocation.
log_step "Bun (lazy completion)"
export BUN_INSTALL="$HOME/.bun"
if [ -x "$BUN_INSTALL/bin/bun" ] && [ -s "$BUN_INSTALL/_bun" ]; then
    bun()  { unset -f bun bunx; source "$BUN_INSTALL/_bun"; bun "$@"; }
    bunx() { unset -f bun bunx; source "$BUN_INSTALL/_bun"; bunx "$@"; }
fi

# GCloud — path.zsh.inc and completion.zsh.inc together add ~50ms.
# Stubs only exist if the SDK is actually installed locally.
log_step "GCloud (lazy)"
if [ -d "$HOME/google-cloud-sdk" ]; then
    load_gcloud() {
        log_step "Loading GCloud (first use)"
        unset -f gcloud gsutil bq load_gcloud
        [ -f "$HOME/google-cloud-sdk/path.zsh.inc" ] && . "$HOME/google-cloud-sdk/path.zsh.inc"
        [ -f "$HOME/google-cloud-sdk/completion.zsh.inc" ] && . "$HOME/google-cloud-sdk/completion.zsh.inc"
    }
    gcloud() { load_gcloud; gcloud "$@"; }
    gsutil() { load_gcloud; gsutil "$@"; }
    bq()     { load_gcloud; bq "$@"; }
fi

log_step "Finished .zshrc"

# ── Profiling Cleanup ─────────────────────────────────────────
if [[ -n "$ZSH_PROF" ]]; then
    unalias source 2>/dev/null
    unalias . 2>/dev/null
fi

# ── Bun ───────────────────────────────────────────────────────
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
[ -s "$BUN_INSTALL/_bun" ] && source "$BUN_INSTALL/_bun"

# The next line updates PATH for the Google Cloud SDK.
if [ -f '/home/kayaman/google-cloud-sdk/path.zsh.inc' ]; then . '/home/kayaman/google-cloud-sdk/path.zsh.inc'; fi

# The next line enables shell command completion for gcloud.
if [ -f '/home/kayaman/google-cloud-sdk/completion.zsh.inc' ]; then . '/home/kayaman/google-cloud-sdk/completion.zsh.inc'; fi

# ── ESP-IDF ───────────────────────────────────────────────────
# Activate the ESP-IDF v6.0.1 environment on demand (don't auto-source:
# export.sh mutates PATH and is meant to be loaded per-shell when needed).
alias get_idf='. $HOME/esp/esp-idf/export.sh'
export PATH=$PATH:/home/kayaman/.platformio/penv/bin

