# Sourced by every git hook that `lefthook install` generates (`rc:` in
# lefthook.yml), after the hook's `LEFTHOOK=0` check and before it looks for
# a lefthook binary. POSIX sh: the hooks run under /bin/sh.
#
# Why (#1134): when lefthook is not on PATH (mise not activated in the shell,
# or this worktree's .mise.toml not trusted yet), the generated hook walks a
# fallback chain that ends at `mint run csjones/lefthook-plugin`. Mint clones
# that package while the hook's GIT_INDEX_FILE is still exported, so the
# clone's checkout overwrites the committing worktree's index with the
# plugin's files. Mint also drops lefthook's exit status, so failing hook
# commands let the commit through.
#
# So the hook only ever uses LEFTHOOK_BIN, a lefthook on PATH, or the
# lefthook pinned in .mise.toml. If none resolves, the commit stops here with
# a message. `mise run test:lefthook_resolution` checks this.
if [ -z "${LEFTHOOK_BIN:-}" ] && ! lefthook -h >/dev/null 2>&1; then
  if command -v mise >/dev/null 2>&1 \
    && LEFTHOOK_BIN="$(mise which lefthook 2>/dev/null)" \
    && [ -x "$LEFTHOOK_BIN" ]; then
    export LEFTHOOK_BIN
  else
    unset LEFTHOOK_BIN
    {
      echo "lefthook: no lefthook binary for the $(basename "$0") hook (#1134)."
      echo "  lefthook is not on PATH, and \`mise which lefthook\` did not resolve it here."
      echo "  Fix: run \`mise trust && mise install\` in this worktree, then commit again."
      echo "  The hook will not fall back to mint/npm/etc.: that path can overwrite this worktree's index."
      echo "  To skip the hooks on purpose: LEFTHOOK=0 git commit ..."
    } >&2
    exit 1
  fi
fi
