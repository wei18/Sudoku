# Sourced by every git hook that `lefthook install` generates (`rc:` in
# lefthook.yml), before the hook resolves a lefthook binary. POSIX sh: the
# hooks run under /bin/sh.
#
# Why (#1134): when lefthook is not on PATH (mise not activated in the shell,
# or this worktree's .mise.toml not trusted yet), the generated hook tries a
# chain of other launchers. One of them, `mint run csjones/lefthook-plugin`,
# clones that package while the hook's GIT_INDEX_FILE is still exported, so
# the clone's checkout overwrites the committing worktree's index with the
# plugin's files. Mint also drops lefthook's exit status, so failing hook
# commands let the commit through.
#
# So the hook only ever uses LEFTHOOK_BIN, a lefthook on PATH, or the
# lefthook pinned in .mise.toml. If none resolves, the hook stops here with a
# message. `mise run test:lefthook_resolution` checks this.
#
# `lefthook -h` (not `command -v`) matches the generated hook's own probe: a
# mise shim on PATH exists but fails to run in an untrusted worktree.
if [ -z "${LEFTHOOK_BIN:-}" ] && ! lefthook -h >/dev/null 2>&1; then
  if command -v mise >/dev/null 2>&1 \
    && LEFTHOOK_BIN="$(mise which lefthook 2>/dev/null)" \
    && [ -x "$LEFTHOOK_BIN" ]; then
    export LEFTHOOK_BIN
  else
    {
      echo "lefthook-rc: no lefthook binary for the $(basename "$0") hook (#1134)."
      if command -v mise >/dev/null 2>&1; then
        echo "  lefthook is not on PATH, and \`mise which lefthook\` did not resolve it here."
        echo "  Fix: run \`mise trust && mise install\` in this worktree."
      else
        echo "  Neither lefthook nor mise is on this hook's PATH (a GUI git client?)."
        echo "  Fix: commit from a shell where mise is on PATH."
      fi
      echo "  Then retry (git commit, or git rebase --continue / cherry-pick --continue)."
      echo "  The hook will not try lefthook's other fallbacks: one of them can overwrite this worktree's index."
      echo "  To skip the hooks on purpose: LEFTHOOK=0 (--no-verify does not skip prepare-commit-msg)."
    } >&2
    exit 1
  fi
fi
