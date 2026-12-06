# desktop

A Lua-configured Hyprland desktop for Arch-based Linux: a Quickshell bar,
switchable rices with palettes that can come from the wallpaper, generated
themes for everything else that carries a colour, and snapshot tooling to make
changes to all of it reversible.

It is installed on top of [dotfiles](https://github.com/kseeman/dotfiles),
which own the shell, Neovim, tmux and kitty. This repo themes those by writing
`$XDG_CACHE_HOME/dotfiles/theme/`, and they work unchanged without it.

## Install

The dotfiles first, then this:

```sh
git clone https://github.com/kseeman/dotfiles ~/Repos/dotfiles
~/Repos/dotfiles/install.sh

git clone https://github.com/kseeman/desktop ~/Repos/desktop
~/Repos/desktop/install.sh            # --dry-run to see what it would do
```

It installs the packages in `packages/`, verifies the config, installs a
**Hyprland (dotfiles)** login session pointing at this checkout, renders the
theme files and links the bar's helper scripts into `~/.config/hypr/scripts`.
Pick the session once at the greeter; sddm remembers it.

The session names this checkout's path, so if you move it, run `install.sh`
again.

## Apps

`apps.sh` is the rest of the machine — everything this box runs that is not
the desktop itself. It installs the development and infrastructure tooling
(docker with its service and group, tailscale into the homelab, the .NET/Azure
toolchain, 1Password and its CLI, `bd` and `claude`) and the games (Lutris,
wine, Steam, XIVLauncher), from `packages/apps-{pacman,aur}.txt`:

```sh
~/Repos/desktop/apps.sh               # --dry-run to see what it would do
~/Repos/desktop/apps.sh '--restore-from=/run/media/<user>/<backup drive>/<backup dir>'
```

`--restore-from` rsyncs app state back from a pre-wipe backup — `~/.claude`,
machine-local `~/.config` entries, `~/.xlcore`, Lutris state, `~/Games`, and
the torrent stack (minus its data) — and never overwrites files newer on the
machine. Repo checkouts are not its to restore; clone those. It ends by
printing the steps that stay manual: re-login for the docker group,
`sudo tailscale up`, `op signin`, then `~/torrent-stack/start.sh`.

These live here and not in the dotfiles on purpose: the dotfiles reach every
machine, including the work Mac, and stay purely editor/shell/terminal.

## Uninstall

```sh
~/Repos/desktop/uninstall.sh          # before the dotfiles' uninstall.sh
```

Removes the links into this repo and the session entry. Packages, the idle
settings the bar owns and the generated theme cache are left and reported.

## Day to day

```sh
./rice.sh                             # list rices, marking the active one
./rice.sh switch slate                # wear a different one
./nested.sh                           # try the config in a nested compositor
./verify-config.sh init.lua           # check a config before it reaches a login
```

## Snapshots

```sh
./snapshot.sh <label>                 # capture the desktop's state
./restore.sh --dry-run                # see what putting it back would change
./archive.sh put                      # encrypted copy to removable storage
```

Snapshots go to `$XDG_DATA_HOME/dotfiles/snapshots`, never into this repo: they
hold shell history and secrets.

## Layout

```
init.lua            entry point Hyprland is started with
config/ bindings/   the Hyprland configuration itself
lib/                palette, roles, rice resolution, paths
providers/          which program fills each role (bar, lock, wallpaper, ...)
rices/<name>/       one directory per look: palette.lua and rice.lua
quickshell/pill/    the bar, vendored from Ricelin (see VENDORED.md)
render-theme.lua    renders *.in templates from the active palette
qt/ wlogout/        templates for the rest of the generated configs
session/            the login session entry template
hyde/               HyDE's user-tier files, kept but inert
packages/           pacman and AUR manifests; apps-*.txt belong to apps.sh
apps.sh             the box's apps and services, and --restore-from a backup
```

`CLAUDE.md` holds the reasoning behind most of this — read it before changing
anything structural.
