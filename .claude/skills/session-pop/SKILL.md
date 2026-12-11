---
name: session-pop
description: Restore the latest stashed Claude session for this project after a devcontainer rebuild (like git stash pop). Use via /session-pop [name-fragment] [--keep].
disable-model-invocation: true
allowed-tools: Bash(.claude/scripts/session_stash.sh *)
---

Run `.claude/scripts/session_stash.sh pop $ARGUMENTS` from the project root and report its output verbatim.
If the user did not name a stash and several exist, run `list` first and say which one was popped (the newest).
The restored transcript is NOT loaded into this running session: tell the user to exit and run `claude --continue`
(or `claude --resume`) to pick it up. Do nothing else.
