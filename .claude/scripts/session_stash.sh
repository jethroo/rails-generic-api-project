#!/usr/bin/env bash
# Usage: session_stash.sh stash [name] | pop [name] [--keep] | list
# Copies this project's Claude session data (transcript + memory) to/from <repo>/tmp/claude-session-stash/,
# which lives on the workspace bind mount and therefore survives a devcontainer rebuild.
# Login credentials are never copied.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
stash_root="$root/tmp/claude-session-stash"
enc="$(printf '%s' "$root" | sed 's/[^a-zA-Z0-9]/-/g')"
src="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$enc"

cmd="${1:-}"; shift || true

list() { ls -1 "$stash_root" 2>/dev/null | sort || true; }

case "$cmd" in
  stash)
    [ -d "$src" ] || { echo "No session data found at $src" >&2; exit 1; }
    name="$(date +%Y%m%d-%H%M%S)${1:+-$1}"
    mkdir -p "$stash_root/$name"
    cp -a "$src" "$stash_root/$name/"
    echo "Stashed to tmp/claude-session-stash/$name ($(du -sh "$stash_root/$name" | cut -f1))"
    echo "Snapshot is as of now; run it again right before a rebuild if more was said since."
    ;;
  pop)
    keep=0; pattern=""
    for a in "$@"; do if [ "$a" = "--keep" ]; then keep=1; else pattern="$a"; fi; done
    pick="$(list | { if [ -n "$pattern" ]; then grep -- "$pattern" || true; else cat; fi; } | tail -1)"
    [ -n "$pick" ] || { echo "No matching stash. Available:"; list; exit 1; }
    mkdir -p "$(dirname "$src")"
    cp -au "$stash_root/$pick/$enc" "$(dirname "$src")/"
    echo "Restored stash '$pick' into $src"
    [ "$keep" = 1 ] || { rm -rf "$stash_root/$pick"; echo "Stash dropped (use --keep to retain)."; }
    echo "Now exit and run:  claude --continue   (or claude --resume to choose)"
    ;;
  list) list ;;
  *) echo "usage: $0 stash [name] | pop [name] [--keep] | list" >&2; exit 2 ;;
esac
