---
name: session-stash
description: Save this project's Claude session (transcript + memory) into the workspace so it survives a devcontainer rebuild. Use via /session-stash [name].
disable-model-invocation: true
allowed-tools: Bash(.claude/scripts/session_stash.sh *)
---

Run `.claude/scripts/session_stash.sh stash $ARGUMENTS` from the project root and report its output verbatim.
Then remind the user: rebuild the devcontainer, log in again, and run `/session-pop` followed by `claude --continue`.
Do nothing else.
