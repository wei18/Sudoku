# Release tags: what is live on the App Store

Status: living. Mechanism added by #1061.

## An empty tag list means nothing has shipped

An empty `git tag --list 'release/*'` means no version of either app has reached the App Store. It does not mean the tool is broken. `mise run release:tag all all` says so per app and platform, and exits 0.

As of 2026-12-24 that is the case: neither Sudoku nor Minesweeper has shipped (distribution is TestFlight only), so no `release/*` tag exists. The measurement is in #1061. The first tag appears the first time `release:tag` runs after a version goes on sale. Delete this paragraph then.

## Two tag families

| Tag | Meaning | Created by |
|---|---|---|
| `tf/<app>-<platform>/<build>` | This commit was archived and uploaded to TestFlight as build `<build>` | `mise run tf:upload … --i-am-sure`, on upload success |
| `release/<app>-<platform>/<version>` | Version `<version>` of this app and platform reached the App Store from this commit | `mise run release:tag`, which runs automatically (see below) |

Never delete or move a `tf/*` tag. It is the only link from a build number to a commit, and `release:tag` depends on it.

## How a release tag is found

1. `ASCRegister store-versions` asks the ASC API (read-only) for every `appStoreVersion` of the app on that platform, with its build.
2. It keeps versions that are on sale now (`READY_FOR_SALE` / `READY_FOR_DISTRIBUTION`) or were on sale before (`REPLACED_WITH_NEW_VERSION` / `REMOVED_FROM_SALE`).
3. For each one, the build number names a `tf/<app>-<platform>/<build>` tag. Its commit is the commit that shipped.
4. `release:tag` creates the annotated tag `release/<app>-<platform>/<version>` on that commit and pushes it.

Past states are included on purpose. If no run happens while a version is live, the next run still tags it after a newer version replaces it. No version that shipped is lost between two runs.

## When the tag is cut

The owner presses Release in the ASC web UI (the release type is `MANUAL`), so no repo command runs at the moment of release. Instead, the tagging runs inside two commands the release path already uses:

| Hook | Why it is reached without remembering anything |
|---|---|
| End of `mise run preflight:submission` | The submission checklist requires the preflight before every submission, and again right before Submit. The previous version is still on sale (or already replaced) at that point, so it gets tagged before the next one ships. |
| After each successful upload in `mise run tf:upload … --i-am-sure` | Every new build goes through it, so a release is tagged by the next TestFlight upload at the latest. |

Both hooks are warn-only. A tagging problem never changes the preflight verdict or the upload result. The preflight prints a `==> release tags` line before it runs, because a gate that pushes tags should say so.

To tag at once, for example right after pressing Release or at the start of an incident, run it by hand:

```
mise run release:tag all all             # tag everything that reached the store
mise run release:tag sudoku ios --dry-run  # print what it would tag; create nothing
```

The task is idempotent. A version that already has its tag on the right commit is reported and skipped.

## When it stops with an error

The task exits 1 and names the version. It never overwrites a tag.

| Message | Meaning | What to do |
|---|---|---|
| `… with no build` | ASC returned the version without a build | Look up the build in ASC, find its commit, tag by hand |
| `build <N> has no tf/<app>-<platform>/<N> tag` | The build was not uploaded by `tf:upload` (for example an Xcode Cloud build) | Find the commit the build came from, then `git tag -a release/<app>-<platform>/<version> <commit>` and push it |
| `… exists on <sha>, but ASC says …` | A release tag already points at a different commit | Decide which commit is right. The task leaves the existing tag alone |

## Using the tags

- Shipped baseline for a hotfix: `git switch -c hotfix/<topic> release/sudoku-ios/<version>`.
- What is unreleased: `git log release/sudoku-ios/<version>..main`.
- Latest release of one app and platform: `git tag --list 'release/sudoku-ios/*' --sort=-v:refname | head -1`.

## Tests

- `swift test --package-path Packages/ASCRegisterKit --filter StoreVersions`: which ASC versions count as released.
- `mise run test:release_tag`: the git half (create, re-run, dry-run, conflict, missing `tf/*` tag, missing build) in a disposable repo.
