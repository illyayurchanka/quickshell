# Quickshell config

Desktop shell for Hyprland: bar, side panel, control panel, notifications, OSD (volume /
brightness / keyboard layout), launcher, screenshot picker, wallpaper. Started with `qs` (Hyprland `exec-once`); edits reload live.

## Layout

```
shell.qml                 root: creates every module
common/                   shared, imported as `qs.common`
  Theme, Icons, Glass     look: colours, Nerd Font glyphs, the "liquid glass" surface
  Globals, DashState      app-wide state (open panels, side panel mode)
  AppFocus                jump to an app's window
services/                 data singletons, `qs.services`
  GmailFeed, AgentsFeed, LogseqTodo, Cider, Notifs (notification daemon)
modules/<feature>/        one folder per UI piece, `qs.modules.<feature>`
  bar/ sidepanel/ settings/ notifications/ osd/ launcher/ screenshot/ wallpaper/
  settings/parts/         control-panel building blocks (labels, icons, coin, globe)
scripts/                  helpers the shell runs (symlinked into ~/.local/bin)
  qs-gmail qs-agents qs-logseq qs-screenshot
assets/                   images, ASCII animation
```

Paths inside the project are resolved with `Quickshell.shellPath("assets/...")`, so files can
move between folders without breaking.

Not in git (see `.gitignore`): `cider-token`, `logseq-token`, `gmail.json`.

## IPC

`qs ipc show` lists everything. Main targets: `settings` (open / close / toggle /
openPage wifi|bt|audio), `sidepanel`, `launcher`, `bar`, `osd`, `notifications`,
`screenshot`.

## Gmail accounts

One keyring item per account (`service qs-gmail`, any distinct `account` name):

```
secret-tool store --label="qs-gmail" service qs-gmail account work
```

The secret is `address:app-password`. Only General and Notifications mail is shown; the
filters are `CATEGORIES` in `scripts/qs-gmail`.
