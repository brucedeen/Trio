---
name: trio-dev-sync
description: Merge the latest nightscout/Trio origin/dev into Bruce's personal branch feature/sub5min-cgm-cadence without losing the Libre ~1-minute CGM cadence changes, the LibreLoop forwarding-toggle revert, or the UnlockManager bypass. Use when asked to "update from dev", "sync with upstream", "pull latest Trio", "merge dev", or "check if upstream adopted the 1-minute changes".
---

# Trio dev sync (personal 2-person fork)

This fork is used by Bruce and their sister only. Upstream is `origin` = nightscout/Trio (read-only).
The work branch and its LibreLoop branch are **local-only** — they exist in no remote. Treat them as precious.

## The invariants — must survive every merge

Verify each of these after merging (step 7 has the exact grep). If any is missing, the merge lost it.

| File | Must contain |
|---|---|
| `Trio/Sources/Config/Config.swift` | `cgmReadingTargetCadence: TimeInterval = 120`, `cgmReadingInterval = cgmReadingTargetCadence - 30`, `loopInterval = cgmReadingInterval` |
| `Trio/Sources/APS/Storage/GlucoseStorage.swift` | `filterTime: TimeInterval = Trio.Config.cgmReadingInterval` (upstream has `3.5 * 60`) |
| `Trio/Sources/Helpers/MainChartHelper.swift` | `scrubSnapInterval: TimeInterval = Trio.Config.cgmReadingTargetCadence` |
| `Trio/Sources/Modules/Home/View/Chart/ChartElements/ChartSelectionRow.swift` | `window = MainChartHelper.Config.scrubSnapInterval / 2`, `determinationHold = 2 * MainChartHelper.Config.scrubSnapInterval` |
| `Trio/Sources/Modules/Home/View/Chart/MainChartView.swift` | `quantum = MainChartHelper.Config.scrubSnapInterval`; no literal `300` / `150` time windows; uses `ChartSelectionLookup.glucose/determination` |
| `Trio/Sources/Services/LiveActivity/LiveActivityAttributes+Helper.swift` | `maxChartPoints = 72` + `thinnedForPayload` (keeps ActivityKit payload under its size cap) |
| `Trio/Sources/Services/UnlockManager/UnlockManager.swift` | `unlock()` body is just `true` (deliberate: no Face ID prompt) |
| LibreLoop submodule | HEAD = dev's LibreLoop pointer **+ one commit**: `Revert "Hide the minute-by-minute forwarding toggle"` (adds `forwardingSection` back to `LibreLoopUI/Views/LibreLoopSettingsView.swift`) |

Upstream LibreLoop (loopandlearn) ships the whole per-minute forwarding mechanism (`experimentalMinuteByMinuteForwarding`,
throttle, warning sheet) but hides the toggle and defaults it off. Our entire LibreLoop carry-forward is un-hiding it.

## Procedure

Work from the repo root (`.../Trio_dev-*/Trio`). Do steps in order; each one is cheap to verify.

### 1. Preflight (read-only)
```bash
git fetch origin dev
git log --oneline origin/dev..HEAD            # our commits over dev
git diff --stat origin/dev...HEAD             # should be ~8 files + LibreLoop pointer
git diff --stat $(git merge-base HEAD origin/dev) origin/dev -- <each invariant file above>   # did upstream touch our files?
git ls-tree origin/dev LibreLoop              # dev's new LibreLoop pointer
git merge-tree --write-tree --name-only HEAD origin/dev   # conflict preview, no tree changes
```
Expected: the only conflict is `LibreLoop` (both sides moved it). Anything else → read that diff before proceeding.

**"Did upstream adopt it?" check** (Bruce asks this): `git show origin/dev:Trio/Sources/APS/Storage/GlucoseStorage.swift | grep filterTime`.
If it still says `3.5 * 60`, no. Also grep dev's *added* lines for new hardcoded cadence assumptions in UI code:
```bash
git diff $(git merge-base HEAD origin/dev) origin/dev -- Trio/Sources/Modules/Home Trio/Sources/Helpers Trio/Sources/Services/LiveActivity Trio/Sources/APS/Storage LiveActivity \
  | grep -E "^\+" | grep -nE "\b(300|150|600)\b|5\.minutes|5 \* 60|3\.5 \* 60"
```

### 2. Stash Xcode artifact churn (never commit it, never `git checkout --` it)
Xcode has the project open and continuously regenerates `*.xcstrings` (superproject **and** inside DanaKit, G7SensorKit,
LibreLoop, LoopKit, MedtrumKit), strips `BlueprintName` from the watch `.xcscheme`s, and the swiftformat build phase
re-wraps a few upstream Swift files. The auto-mode classifier rejects `git checkout --`; `git stash` is the accepted,
reversible route.
```bash
git status --short                                     # see what's dirty
git stash push -m "xcode-churn-before-dev-merge" -- <dirty tracked files>
for s in DanaKit G7SensorKit LibreLoop LoopKit MedtrumKit; do git -C $s stash push -q -m "xcstrings-churn"; done
```
`LoopAlgorithm/` untracked at the root is an orphaned ex-submodule dir — ignore it.
If the watch xcschemes re-dirty instantly and `git diff origin/dev -- <scheme>` is empty, commit them (they equal dev's).

### 3. LibreLoop carry-forward
```bash
DEV_LL=$(git ls-tree origin/dev LibreLoop | awk '{print $3}')
cd LibreLoop && git fetch origin
REVERT=$(git log --format=%H --grep='Revert "Hide the minute-by-minute forwarding toggle"' -1 HEAD)
git checkout -q -B feature/sub5min-cgm-cadence-next-dev $DEV_LL
git cherry-pick $REVERT
git log --oneline -3                                   # expect: revert on top of $DEV_LL
cd ..
```
If the cherry-pick conflicts, upstream changed `LibreLoopSettingsView.swift`'s section list — re-add one line
`forwardingSection` after `debugInfoSection` and continue.

### 4. Commit the pointer bump FIRST, then merge
Committing the LibreLoop bump before merging makes our pointer a descendant of dev's, so git fast-forwards the
submodule and the merge has **zero** conflicts.
```bash
git add LibreLoop
git commit -m "Bump LibreLoop to $(git -C LibreLoop rev-parse --short HEAD) (upstream + forwarding-toggle revert)"
if git merge --no-edit origin/dev > /tmp/merge.log 2>&1; then echo OK; else grep -E "CONFLICT|error:" /tmp/merge.log; fi
```
**Never pipe `git merge` through `tail`/`head`** — it masks the exit code and a later `git commit` will create a
mislabeled non-merge commit (this happened once; `git reset --soft HEAD~1` undoes it).

### 5. Submodules dev bumped
```bash
git status --short | grep '^ M' | awk '{print $2}'      # submodules now pointing elsewhere
git submodule update --init <those>                    # fetch inside one only if "fatal: not our ref"
```

### 6. Build config check (the "Hey Trioneer, watch out!" alert)
The real override file is **`/Users/bruce.deen/Downloads/BuildTrio/ConfigOverride.xcconfig`** (two levels above the
repo; `Config.xcconfig` includes `../../ConfigOverride.xcconfig`). It must contain:
```
DEVELOPER_TEAM = RSPTX6679Y
SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) DEV_BRANCH_WARNING_DISABLED
```
The flag is checked in `Trio/Sources/Services/DevelopmentBranchAlerter/DevelopmentBranchAlerter.swift`. Confirm with
`grep DEV_BRANCH ../../ConfigOverride.xcconfig`. (Sister's machine needs the same line in her own override.)

### 7. Build + verify invariants
Use `XcodeSwitchScheme` → `Trio`, then `BuildProject`. Then:
```bash
grep -n "cgmReadingTargetCadence\|cgmReadingInterval" Trio/Sources/Config/Config.swift Trio/Sources/APS/Storage/GlucoseStorage.swift Trio/Sources/Helpers/MainChartHelper.swift
grep -n "scrubSnapInterval" Trio/Sources/Modules/Home/View/Chart/ChartElements/ChartSelectionRow.swift Trio/Sources/Modules/Home/View/Chart/MainChartView.swift
grep -c "maxChartPoints" Trio/Sources/Services/LiveActivity/LiveActivityAttributes+Helper.swift   # expect ≥ 3
grep -n "^        true" Trio/Sources/Services/UnlockManager/UnlockManager.swift
git -C LibreLoop log --oneline -2                       # revert on top of dev's pointer
grep -nE "TimeInterval\(300\)|addingTimeInterval\(-150\)" Trio/Sources/Modules/Home/View/Chart/MainChartView.swift   # expect none
```
After the build, `GetBuildLog` with pattern `DEV_BRANCH_WARNING_DISABLED` should match the `Compile Trio (arm64)` task.

### 8. Report
State: commits created, ahead/behind counts (`git rev-list --count origin/dev..HEAD` / `HEAD..origin/dev`), which
submodules moved, whether upstream adopted anything (step 1 check), and what churn was left uncommitted. Post-build
swiftformat/xcstrings churn is expected — leave it, say so.

## Fresh checkout bootstrap (new `Trio_dev-<date>` folder)
The branch lives only in an older checkout. Pull it across locally:
```bash
OLD=/Users/bruce.deen/Downloads/BuildTrio/Trio_dev-261010-0910/Trio      # whichever has the branch
git fetch "$OLD" feature/sub5min-cgm-cadence:feature/sub5min-cgm-cadence
git checkout feature/sub5min-cgm-cadence
git -C LibreLoop fetch "$OLD/LibreLoop" feature/sub5min-cgm-cadence-next-dev:feature/sub5min-cgm-cadence-next-dev
git submodule update --init --recursive
```
Then run the procedure above. Find which old checkout has it with:
`for d in /Users/bruce.deen/Downloads/BuildTrio/Trio_*/Trio; do echo "$d $(git -C $d rev-parse --short feature/sub5min-cgm-cadence 2>/dev/null)"; done`
