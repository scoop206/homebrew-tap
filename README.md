# scoop206/homebrew-tap

Homebrew formula for [frame](https://github.com/scoop206/frame), worktree
workspaces for Claude Code run inside Neovim. macOS and Linux.

## Install

```bash
brew install scoop206/tap/frame
```

Use the full name. Homebrew 6 and later only load formulae from taps you trust,
and naming this one in full trusts it alone, not the rest of the tap.

frame also needs two things on your `PATH` that this doesn't install:

- **Neovim** 0.10 or newer (`nvim`). Use your own. If you have none: `brew install neovim`
- **[Claude Code](https://claude.com/claude-code)** (`claude`)

Optional: fzf for the session picker, Docker for `frame services`, and on macOS
Ghostty and terminal-notifier. The install prints the details.

## Upgrade

Stop your frames before upgrading frame or Neovim, and bring them back after.
Run this in a plain terminal, not inside a frame:

```bash
frame stop --all
brew upgrade scoop206/tap/frame   # and/or: brew upgrade neovim
frame restore --all
```

Off macOS, `frame restore --all` prints the commands to run instead of opening
tabs. Upgraded frame without stopping? Running frames keep working, on the old
layout until they next boot. Neovim is different: a running frame can break once
the version it started on is deleted.

Keep your own buffers, services and settings in `~/.config/frame`. Anything
edited inside the Homebrew install is replaced by an upgrade.

## Uninstall

```bash
frame stop --all
brew uninstall scoop206/tap/frame
brew untap scoop206/tap
brew untrust --formula scoop206/tap/frame
```

That leaves your settings and frame's records. To remove those too, delete
`~/.config/frame`, `~/.local/share/frame` and `~/.local/state/frame`.

## Issues

Report problems, including install problems, in the
[frame repo](https://github.com/scoop206/frame/issues). Include the output of
`frame --version` and `brew config`.
