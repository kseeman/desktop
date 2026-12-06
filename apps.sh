#!/usr/bin/env bash

set -euo pipefail

# -----------------------------------------------------------------------------
# App setup
# -----------------------------------------------------------------------------
#
# install.sh makes this machine's session; this makes it the machine. It
# installs everything the box runs that is not the desktop itself — the
# development and infrastructure tooling (docker, tailscale, the .NET/Azure
# toolchain, 1Password), the games (Lutris, Steam, XIVLauncher) — enables the
# services behind them, and, with --restore-from, puts back the app state a
# wipe takes and no manifest can reinstall.
#
# Deliberately in this repo and not the dotfiles: the dotfiles reach every
# machine, including the work Mac, and stay purely editor/shell/terminal.
# This repo is cloned by exactly one box.

# -----------------------------------------------------------------------------
# Variables
# -----------------------------------------------------------------------------

DESKTOP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=false
RESTORE_FROM=""

# Resolved rather than assumed, the same way snapshot.sh does.
XDG_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"

for arg in "$@"; do
    case "$arg" in
        --dry-run)
            DRY_RUN=true
            ;;
        # Takes the = form because this loop has no lookahead for a value.
        --restore-from=*)
            RESTORE_FROM="${arg#--restore-from=}"
            ;;
    esac
done

# -----------------------------------------------------------------------------
# The dotfiles
# -----------------------------------------------------------------------------

if [[ ! -f "$HOME/.dotfiles/lib/install.sh" ]]; then
    echo "The dotfiles are not installed: ~/.dotfiles/lib/install.sh is missing."
    echo "Run the dotfiles' install.sh first; apps are installed on top."
    exit 1
fi

DOTFILES_DIR="$(cd "$HOME/.dotfiles" && pwd -P)"

source "$DOTFILES_DIR/lib/os.sh"
source "$DOTFILES_DIR/lib/install.sh"

# Nothing here links into a repo, but lib/install.sh requires the array.
REPO_ROOTS=("$DESKTOP_DIR" "$HOME/.dotfiles" "$DOTFILES_DIR")

if [[ "$(dotfiles_detect_os)" != "linux" || "$(dotfiles_detect_distro)" != "arch" ]]; then
    echo "These apps are for an Arch-based Linux box, and this is not one."
    exit 1
fi

info "Setting up apps from:"
echo "$DESKTOP_DIR"

if [[ "$DRY_RUN" == true ]]; then
    echo "Running in dry-run mode. No changes will be made."
fi

# -----------------------------------------------------------------------------
# Packages
# -----------------------------------------------------------------------------

install_app_packages() {
    info "Installing app packages..."

    # steam is a multilib package. Checked up front so a missing repo fails
    # here with a cause, not mid-manifest with a pacman error. A dry run only
    # previews, so it reports the problem and keeps going.
    if ! pacman -Sl multilib &>/dev/null; then
        echo "The multilib repository is not enabled, and steam needs it."
        echo "Uncomment [multilib] in /etc/pacman.conf, run 'sudo pacman -Sy',"
        echo "and rerun."

        [[ "$DRY_RUN" == true ]] || exit 1
    fi

    install_pacman_manifest "$DESKTOP_DIR/packages/apps-pacman.txt"
    install_aur_manifest "$DESKTOP_DIR/packages/apps-aur.txt"
}

# -----------------------------------------------------------------------------
# Services
# -----------------------------------------------------------------------------

enable_services() {
    info "Enabling services..."

    # enable --now is idempotent; an already-running unit is left alone.
    run "sudo systemctl enable --now docker.service tailscaled.service"

    if id -nG "$USER" | grep -qw docker; then
        echo "User $USER already in the docker group."
    else
        run "sudo usermod -aG docker '$USER'"
        echo "Added $USER to the docker group. Takes effect at next login."
    fi
}

# -----------------------------------------------------------------------------
# User-level CLIs
# -----------------------------------------------------------------------------

install_user_clis() {
    info "Installing user-level CLIs..."

    # Both install themselves into ~/.local/bin and manage their own updates,
    # which is why they are curl installers rather than manifest entries.
    if command -v bd &>/dev/null; then
        echo "bd already installed."
    else
        run "curl -fsSL https://raw.githubusercontent.com/steveyegge/beads/main/scripts/install.sh | bash"
    fi

    if command -v claude &>/dev/null; then
        echo "claude already installed."
    else
        run "curl -fsSL https://claude.ai/install.sh | bash"
    fi
}

# -----------------------------------------------------------------------------
# Restore
# -----------------------------------------------------------------------------

# Puts back the machine state a wipe takes: app state under the home
# directory, local secrets, game data. The layout is the one the pre-wipe
# backup wrote (top-level dirs named below); anything absent from the backup
# is skipped with a message rather than failing the run.
#
# -u never overwrites a file newer on the machine, which is what makes
# rerunning this safe after the machine has moved on. Repo checkouts and
# anything inside them are not this script's to restore — clone those.
restore_app_state() {
    info "Restoring app state from $RESTORE_FROM..."

    # Both are fatal on a real run but only reported on a dry run, so the
    # dry-run-first habit works before the backup drive is mounted.
    if [[ ! -d "$RESTORE_FROM" ]]; then
        echo "Restore directory not found: $RESTORE_FROM"

        [[ "$DRY_RUN" == true ]] || exit 1
    fi

    if ! command -v rsync &>/dev/null; then
        echo "rsync is required for --restore-from. Install it and rerun."

        [[ "$DRY_RUN" == true ]] || exit 1
    fi

    local tree
    for tree in \
        ".claude:$HOME/.claude" \
        ".vaults:$HOME/.vaults" \
        "config:$XDG_CONFIG" \
        ".xlcore:$HOME/.xlcore" \
        "lutris:$XDG_DATA/lutris" \
        "Games:$HOME/Games" \
        "torrent-stack:$HOME/torrent-stack"; do

        local subdir="${tree%%:*}"
        local dest="${tree#*:}"

        if [[ ! -d "$RESTORE_FROM/$subdir" ]]; then
            echo "Skipping $subdir: not in the backup."
            continue
        fi

        run "mkdir -p '$dest'"
        run "rsync -aHu '$RESTORE_FROM/$subdir/' '$dest/'"
    done

    # The backup excludes the torrent data on purpose, but compose bind-mounts
    # ./downloads; without this, docker creates it root-owned and the client
    # cannot write.
    if [[ -d "$RESTORE_FROM/torrent-stack" ]]; then
        run "mkdir -p '$HOME/torrent-stack/downloads'"
    fi
}

# -----------------------------------------------------------------------------
# Run
# -----------------------------------------------------------------------------

install_app_packages

enable_services

install_user_clis

if [[ -n "$RESTORE_FROM" ]]; then
    restore_app_state
fi

echo ""
echo "======================================"
if [[ "$DRY_RUN" == true ]]; then
    echo " Dry run complete: nothing was changed"
else
    echo " Apps installed"
fi
echo "======================================"
echo ""
echo "Steps that stay manual:"
echo "  - Log out and back in if the docker group was just added"
echo "  - sudo tailscale up    # join the tailnet"
echo "  - op signin            # 1Password CLI; torrent-stack/start.sh needs it"
echo "  - ~/torrent-stack/start.sh once both of the above are done"
echo ""
