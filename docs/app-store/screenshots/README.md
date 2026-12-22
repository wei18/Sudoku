# App Store screenshots — preview tree

This tree is a preview of the store storyline. It is never uploaded.

- Every slot is a symlink to its mapped baseline (`sync` output). A slot must never be a regular file: `scan:store_baseline_orphans` fails on a regular file, a missing link, or a link that no longer matches `MAP` (#1109). Until #1109 these slots held 17 solid-black placeholder PNGs from #365.
- A link shows its baseline as it is today. The iPad and Mac `03-board` slots still point at snapshot baselines, which cannot render Liquid Glass (#1054). Those previews show no glass and are not what the app looks like.
- The screenshots that go to App Store Connect are in [`../screenshots-ascspec/`](../screenshots-ascspec/), built by `mise run store:screenshots build-ascspec`.
- The full procedure (capture, build, check, upload) is in `.claude/skills/appstore-screenshot-pipeline/SKILL.md`.

## What `sync` produces

```sh
mise run store:screenshots list                 # print the mapping and any missing baseline
mise run store:screenshots sync [--app sudoku]  # create or refresh the links
mise run store:screenshots clean                # remove the links
```

`sync` creates relative symlinks at `<app>/<device>/<locale>/NN-screen.png` that point at the committed snapshot-test baselines under `Packages/*/Tests/*/__Snapshots__/`. Re-recording a snapshot therefore updates the preview with no copy step. The mapping is the `MAP` array in `mise-tasks/store/screenshots`.

## Why this tree cannot be uploaded

Snapshot baselines are raw renders with an alpha channel, at the snapshot layout size. App Store Connect requires exact pixel sizes and no alpha, and rejects these files before review. `build-ascspec` composites the same sources into framed images at the required size (iPhone 6.9" 1290×2796, iPad 13" 2064×2752, Mac 2880×1800), RGB, no alpha.

`TASKS.md` in this folder is a historical task spec for an approach that was not pursued.
