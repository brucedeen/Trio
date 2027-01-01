---
name: trio-dev-sync
description: Merge the latest nightscout/Trio origin/dev into Bruce's personal branch feature/sub5min-cgm-cadence without losing the Libre ~1-minute CGM cadence changes, the LibreLoop forwarding-toggle revert, the UnlockManager bypass, or the other fork features. Runs end to end, resolves the known merge and build issues itself from the Known-issues table, and always ends with a "What you're getting" report of the upstream changes in user terms. Use when asked to "update from dev", "update from the (head) sources", "sync with upstream", "pull latest Trio", "merge dev", or "check if upstream adopted the 1-minute changes".
---

# Trio dev sync (personal 2-person fork)

This fork is used by Bruce and their sister only. Upstream is nightscout/Trio (read-only; remote `origin` in the
original checkout, `upstream` in fresh clones). The durable copies of both branches live on GitHub at
**brucedeen/Trio** and **brucedeen/LibreLoop** (remote `fork`) — always finish a sync by pushing there (step 9).

## How to run this

- Run all nine steps without pausing for confirmation. Everything up to the push is reversible (stash, merge, commits
  on our own branch), and the push to `fork` is the agreed end state of every sync.
- When something breaks, look it up in **Known issues → fix** at the bottom first. Apply the fix and keep going.
  Stop and ask only if a fork invariant cannot be preserved without a design decision, or if the only way forward is a
  force-push or discarding work.
- Step 1 writes the report inputs to `/tmp/trio-sync/`. Always end with the step 8 report, even if the sync stopped
  early — Bruce reads only the final message, and the conversation may not survive an Xcode restart.
- A new failure that is not in the table gets a row added to the table in the same commit as the sync.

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
| `LiveActivity/LiveActivity+Helper.swift` | `isNarrowDynamicIsland` env key bridging `isDynamicIslandLimitedInWidth` (iOS 27+), `addIsNarrowDynamicIsland()`, `compactTrendArrow(...)` (full size), and `bgAndTrend(... includeTrend:)` — iPhone Duo's vertical island shows `109` on top and the arrow `→` alone below (no delta) |
| `LiveActivity/Views/LiveActivityView.swift` + `LiveActivity.swift` | Compact leading passes `includeTrend: !isNarrowDynamicIsland`; compact trailing shows only `compactTrendArrow` when narrow (delta label otherwise); both compact views carry `.addIsNarrowDynamicIsland()` |
| `Trio/Sources/Models/WatchMessageKeys.swift` | `cgmCadence`, `readingDate` (= "date"), `readingMgdl` (= "mgdl") keys (watch sync work, 2026-12-12) |
| `Trio/Sources/Services/WatchManager/AppleWatchManager.swift` | `scheduleWatchStatePush` pushes after `pushCoalescingWindow` (0.5 s) with **no** `apsManager.isLooping` wait; `thinnedForWatch` (3 h full-res + 5-min history); points sent as `readingDate`/`readingMgdl` only; `lastSentPayload` answers a watch request instantly; `didReceiveUserInfo` handles `requestWatchUpdate`; payload carries `cgmCadence` |
| `Trio/Sources/Models/WatchGlucoseObject.swift` + `WatchState.swift` (phone) | `WatchGlucoseObject.mgdl: Int`; `WatchState.cgmCadence = Trio.Config.cgmReadingTargetCadence` |
| `Trio Watch App Extension/State/WatchState.swift` | `static var cgmCadence` (UserDefaults, default 300); `ownReadingFreshFor = cgmCadence + 30`; `readingMatchTolerance = cgmCadence / 2` (replaces literal 150s); `glucoseValues(from:range:)` decodes `mgdl` via `WatchGlucoseRange.display/color`, legacy `glucose`+`color` still accepted; glucose range parsed **before** the readings |
| `Trio Watch App Extension/State/WatchState+Requests.swift` | `requestWatchStateUpdate()` falls back to `transferUserInfo([requestWatchUpdate: watchState])` when the phone is unreachable (deduped via `outstandingUserInfoTransfers`) |
| `Trio Watch App Extension/Views/Main/TrioMainWatchView.swift` | `datedAfter = WatchState.cgmCadence + 60`; `isPhoneStateDated` after `2 * WatchState.cgmCadence + 60` (upstream: literal 6/5/10 min) |
| `Trio Watch Complication/TrioWatchComplication.swift` | `timelineStep = 60` (upstream `5 * 60`) |
| Tests | `TrioTests/WatchGlucosePayloadTests.swift`, `Trio Watch App Tests/WatchGlucosePayloadDecodingTests.swift` |
| `Trio/Sources/Modules/Treatments/View/TreatmentsRootView.swift` | One fork section between the chart `Section` and the carbs `Section`: `if state.displayPresets { Section { MealPresetCardView(state: state, scrollProxy: proxy) }.listRowBackground(Color.chart) }` (`proxy` is the body's `ScrollViewReader` proxy) (comment starts `// Fork: meal presets as a card`). Upstream edits this body constantly; if the hunk conflicts, keep upstream's body and re-insert these 5 lines (added 2026-12-26) |
| `Trio/Sources/Modules/Treatments/View/MealPreset/MealPresetCardView.swift` + `MealPresetSearch.swift` | New files (ours only): preset search dropdown, serving counts 1–10, save-from-form row; `MealPresetLedger` delta math. Test: `TrioTests/MealPresetSearchTests.swift` |
| Meal log shortcut (2026-12-26) | New files `Trio/Sources/Modules/Treatments/View/MealPreset/MealLogShortcut.swift` + `MealLogShortcutSettingSection.swift`, test `TrioTests/MealLogShortcutTests.swift`. Touch points, each one line with a `// Fork:` comment: `TreatmentsStateModel.swift` — `MealLogShortcut.recordSavedMeal(...)` right after `carbsStorage.storeCarbs(...)` in `saveMeal`, and `MealLogShortcut.sendPendingMeal()` at the top of `cleanupTreatmentState()`; `BolusCalculatorConfigRootView.swift` — `MealLogShortcutSettingSection()` after the Display Meal Presets section. The card publishes `MealLogShortcut.presetItems` |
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

**Collect the changelog inputs for the final report** (do this before merging; afterwards the range is gone):
```bash
mkdir -p /tmp/trio-sync; BASE=$(git merge-base HEAD origin/dev); echo $BASE > /tmp/trio-sync/base
git log --first-parent --merges --format='%s|%b' $BASE..origin/dev \
  | sed -E 's/^Merge pull request (#[0-9]+) from [^|]*\|/\1 /' > /tmp/trio-sync/prs.txt            # "#1944 Fix Delayed Critical Alarms…"
git log --first-parent --no-merges --format='%s' $BASE..origin/dev | grep -v APP_DEV_VERSION >> /tmp/trio-sync/prs.txt   # direct commits, if any
git diff --raw $BASE origin/dev | awk '$1 ~ /^:160000/ {print $NF, substr($3,1,7), "->", substr($4,1,7)}' > /tmp/trio-sync/submodules.txt
{ git grep -h "^APP_DEV_VERSION" HEAD; git grep -h "^APP_DEV_VERSION" origin/dev; } > /tmp/trio-sync/version.txt   # old line, new line
```
For any PR whose title does not say what the user will notice, read it: `gh pr view <n> --repo nightscout/Trio --json title,body --jq '.title + "\n" + .body' | head -60`
(gh is logged in as brucedeen).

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

### 3. LibreLoop carry-forward — MERGE upstream in, never rebase
LibreLoop's `.gitmodules` URL is **our fork** (brucedeen/LibreLoop), so a fresh clone's `origin` is the fork, not
loopandlearn. Fetch upstream through a remote named `upstream` (create if absent), then **merge** dev's pointer into
our branch. Do NOT `checkout -B <dev pointer> && cherry-pick` — that rebases the branch, forces a force-push, and
orphans the LibreLoop pins that earlier Trio commits reference (learned 2026-12-12).
```bash
DEV_LL=$(git ls-tree origin/dev LibreLoop | awk '{print $3}')
cd LibreLoop
git remote get-url upstream >/dev/null 2>&1 || git remote add upstream https://github.com/loopandlearn/LibreLoop.git
git fetch upstream
git checkout -q feature/sub5min-cgm-cadence-next-dev
git merge --no-edit $DEV_LL                            # upstream's branch is now `trio` (was trio-next-dev)                            # fast-forwardable on the fork; old pins stay reachable
grep -c "forwardingSection" LibreLoopUI/Views/LibreLoopSettingsView.swift   # expect 2 (declaration + list entry)
cd ..
```
If the merge conflicts in `LibreLoopSettingsView.swift`, upstream changed the section list — keep upstream's version
plus the one line `forwardingSection` after `debugInfoSection`, then `git add` and `git commit`.

Pushing LibreLoop: the remote that points at brucedeen must be **SSH** (`git@github.com:brucedeen/LibreLoop.git`).
`git submodule sync` silently rewrites the tracked remote to the https `.gitmodules` URL, which then fails to push
from a non-interactive shell ("could not read Username"). Fix with
`git -C LibreLoop remote set-url fork git@github.com:brucedeen/LibreLoop.git`.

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

**`.gitmodules` conflict** (first seen 2027-01-01, when upstream renamed every submodule branch to `trio` and moved
SyaiKit to ETolboom/SyaiKit): take dev's file, then put our LibreLoop URL back — the only line we own:
```bash
git show origin/dev:.gitmodules > .gitmodules   # then set [submodule "LibreLoop"] url = https://github.com/brucedeen/LibreLoop.git
git add .gitmodules LibreLoop && git commit --no-edit
```
The superproject may also report `CONFLICT (submodule): LibreLoop` with "Could not read <sha>" even though our
LibreLoop already contains dev's pointer; `git add LibreLoop` with the worktree on our merged commit resolves it.
If a submodule's URL changed, `git submodule sync -- <name>` before `update --init`.

### 5. Submodules dev bumped
```bash
git status --short | grep '^ M' | awk '{print $2}'      # submodules now pointing elsewhere
git submodule update --init <those>                    # fetch inside one only if "fatal: not our ref"
# per-submodule changelog for the report (old -> new from /tmp/trio-sync/submodules.txt)
while read -r s old new; do git -C "$s" log --oneline "$old..$new" > "/tmp/trio-sync/sub-$s.txt" 2>/dev/null; done < /tmp/trio-sync/submodules.txt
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
# meal preset card (2026-12-26)
grep -c "MealLogShortcut" Trio/Sources/Modules/Treatments/TreatmentsStateModel.swift Trio/Sources/Modules/BolusCalculatorConfig/View/BolusCalculatorConfigRootView.swift   # expect 2 and 1 (the second call is wrapped onto the next line, so no trailing dot)
grep -n "MealPresetCardView(state: state, scrollProxy: proxy)" Trio/Sources/Modules/Treatments/View/TreatmentsRootView.swift   # expect 1
ls Trio/Sources/Modules/Treatments/View/MealPreset/MealPresetCardView.swift Trio/Sources/Modules/Treatments/View/MealPreset/MealPresetSearch.swift TrioTests/MealPresetSearchTests.swift
# watch sync (2026-12-12)
grep -c "isLooping" Trio/Sources/Services/WatchManager/AppleWatchManager.swift   # expect 0
grep -n "cgmCadence" Trio/Sources/Models/WatchMessageKeys.swift "Trio Watch App Extension/State/WatchState.swift" "Trio Watch App Extension/Views/Main/TrioMainWatchView.swift"   # hits in all three
grep -n "readingMgdl\|thinnedForWatch\|lastSentPayload" Trio/Sources/Services/WatchManager/AppleWatchManager.swift   # expect several
grep -n "timelineStep: TimeInterval = 60" "Trio Watch Complication/TrioWatchComplication.swift"
grep -nE "\b150\b|> (5|6|10) \* 60" "Trio Watch App Extension/State/WatchState.swift" "Trio Watch App Extension/Views/Main/TrioMainWatchView.swift"   # expect none (literal cadences crept back; the 6-hour `-6 * 60 * 60` retention is fine)
```
After the build, `GetBuildLog` with pattern `DEV_BRANCH_WARNING_DISABLED` should match the `Compile Trio (arm64)` task.

**Stale Xcode after a submodule bump that moved or added files** (2027-01-01: TidepoolService added a file, MedtrumKit
moved `MedtrumPumpManager.swift` into a subfolder): `BuildProject` fails with "has no member" or "Build input file
cannot be found: .../MedtrumKit/PumpManager/MedtrumPumpManager.swift". Xcode's in-memory model of the nested projects'
synchronized groups is stale — `XcodeLS` on the folder still shows the old layout. Touching the pbxproj fixes a plain
file addition but not a move; clearing `DerivedData/Trio-*/Build/Intermediates.noindex/XCBuildData` does not help
either. Bruce has to close and reopen the workspace. Meanwhile verify the merge with a clean command-line build in a
fresh DerivedData folder (about 8 minutes; the shared DerivedData gives bogus "failed with exit code 0" errors when
Xcode builds at the same time):
```bash
xcodebuild build -workspace Trio.xcworkspace -scheme Trio -destination "platform=iOS Simulator,id=00371594-7419-46AD-B665-57BA61CB2F8E" \
  -derivedDataPath /tmp/trio-dd-clean ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO > /tmp/trio-clean-build.log 2>&1
grep -E "BUILD SUCCEEDED|BUILD FAILED" /tmp/trio-clean-build.log
```
Always `-workspace`; the bare `.xcodeproj` lacks the packages the submodules declare (ASN1, BigInt) and fails to resolve.

### 8. Report — "What you're getting"
This is the deliverable. Write it as the final message, in this order, in plain language. Bruce uses the app on a
phone and a watch first and reads git second, so lead with what changes for them, not with commit hashes.

1. **Headline.** Done or not, pushed or not, and anything Bruce must do by hand (quit and reopen Xcode, delete a
   module cache, re-check a setting, reinstall on the phone/watch).
2. **What you're getting from upstream.** One bullet per line of `/tmp/trio-sync/prs.txt`, grouped:
   - *You will notice* — behaviour or UI: alarms, bolus calculator, treatments, watch, Live Activity, settings, defaults.
     Say what changes on screen or in dosing, and flag anything that changes a default or needs a setting re-checked.
   - *Your devices* — Libre / LibreLoop, pump drivers, LoopKit, and the per-submodule moves from `sub-*.txt`
     (summarise each submodule in one line; "version bump only" is fine).
   - *Under the hood* — Core Data migrations, CI, tests, refactors: one or two lines total.
3. **Did upstream adopt the 1-minute work?** Yes/no with the `filterTime` evidence from step 1, and whether LibreLoop
   upstream changed the forwarding mechanism or the toggle.
4. **Fork features.** "All invariants verified" or which one needed a re-insert and what was done.
5. **Issues hit and how they were resolved.** One line each; name the Known-issues row, or say it is new and was added.
6. **State.** Short table: commits created (sha, what); ahead/behind (`git rev-list --count origin/dev..HEAD` /
   `HEAD..origin/dev`); dev version old → new from `version.txt`; submodules moved; fork push verified (sha match);
   churn left uncommitted. Post-build swiftformat/xcstrings churn is expected — leave it, say so.

### 9. Push the result to the fork (the durable copy)
```bash
git push fork feature/sub5min-cgm-cadence                 # superproject (remote "fork" = brucedeen/Trio)
git -C LibreLoop push fork feature/sub5min-cgm-cadence-next-dev   # in a fresh clone the fork remote is "origin"
```
Verify: `gh api repos/brucedeen/Trio/branches/feature/sub5min-cgm-cadence --jq .commit.sha` equals `git rev-parse HEAD`.

## Remotes
| Repo | `fork` / fresh-clone `origin` | upstream (read-only) |
|---|---|---|
| Trio | `git@github.com:brucedeen/Trio.git` | `origin` = nightscout/Trio (in this checkout) |
| LibreLoop | `brucedeen/LibreLoop` (also the `.gitmodules` URL) | `upstream` = loopandlearn/LibreLoop |

## Fresh checkout bootstrap (new `Trio_dev-<date>` folder, or sister's Mac)
Clone from the fork — it carries the branch, the LibreLoop pointer, and this skill:
```bash
git clone --branch feature/sub5min-cgm-cadence --recurse-submodules https://github.com/brucedeen/Trio.git Trio
cd Trio
git remote add upstream https://github.com/nightscout/Trio.git     # for `git fetch upstream dev`; then read "origin/dev" above as "upstream/dev"
git -C LibreLoop remote add upstream https://github.com/loopandlearn/LibreLoop.git
```
If an older local checkout is ahead of the fork (unpushed work), fetch from it instead:
`git fetch /Users/bruce.deen/Downloads/BuildTrio/Trio_dev-261010-0910/Trio feature/sub5min-cgm-cadence`.

## Known issues → fix (check here before asking)

| Symptom | Cause | Fix |
|---|---|---|
| `git merge-tree` preview shows a conflict other than `LibreLoop` | upstream edited next to a fork touch point | read the diff; after merging keep upstream's hunk and re-insert our lines from the invariants table (TreatmentsRootView 5 lines, TreatmentsStateModel 2 lines, BolusCalculatorConfigRootView 1 line, LibreLoopSettingsView 1 line) |
| `CONFLICT` in `.gitmodules` | upstream renamed submodule branches or moved a submodule's GitHub home | step 4 recipe: take dev's file, restore our LibreLoop URL, `git add`, `git commit --no-edit` |
| `CONFLICT (submodule): LibreLoop` / "Could not read <sha>" | superproject cannot see dev's pointer inside our LibreLoop merge commit | `git add LibreLoop` with the worktree on our merged commit |
| `fatal: not our ref` on `git submodule update` | pointer not fetched yet, or the submodule URL changed | `git submodule sync -- <sub>` if the URL changed, then `git -C <sub> fetch origin`, then update again |
| LibreLoop push: "could not read Username" | `git submodule sync` rewrote `fork` to the https URL | `git -C LibreLoop remote set-url fork git@github.com:brucedeen/LibreLoop.git` |
| push rejected as non-fast-forward | the branch was rebased or cherry-picked instead of merged | do not force-push; `git reset --hard fork/<branch>` and redo step 3 as a merge |
| a `git commit` after the merge made a plain commit, not a merge | `git merge` output was piped and its failure missed | `git reset --soft HEAD~1`, fix conflicts, `git commit --no-edit` |
| `BuildProject`: "Build input file cannot be found" or "has no member" for a submodule file | Xcode's in-memory project model is stale after a submodule moved or added files | verify with the clean command-line build in step 7; tell Bruce to quit Xcode (Cmd+Q) and reopen the workspace |
| `BuildProject`: "operation in progress" or "failed with exit code 0" | Xcode build service stuck, or two builds sharing DerivedData | same Cmd+Q and reopen; command-line builds use `-derivedDataPath /tmp/trio-dd-clean` |
| missing `.pcm` / "Cannot load underlying module" | stale explicit-module cache after an SDK or Xcode update | quit Xcode, `rm -rf ~/Library/Developer/Xcode/DerivedData/SDKExplicitPrecompiledModules`, rebuild |
| `xcodebuild` cannot resolve ASN1 / BigInt | built the bare `.xcodeproj` | always `-workspace Trio.xcworkspace` |
| "Hey Trioneer, watch out!" alert on launch | `DEV_BRANCH_WARNING_DISABLED` missing from the override | step 6 |
| `buildForTesting` fails on MinimedKit signing | submodule test targets carry upstream's team | `xcodebuild test -scheme "Trio Tests"` on a simulator with `CODE_SIGNING_ALLOWED=NO` |
| dirty `*.xcstrings`, watch `.xcscheme`, swiftformat re-wraps after a build | Xcode and build-phase churn | stash it or leave it; never commit it, never `git checkout --` it |
| `git checkout --` rejected | auto-mode safety rule | `git stash push -- <paths>` instead |
| the conversation is gone from Xcode's archive after a restart | Xcode dropped the session | the transcript survives as `<sessionId>.jsonl` in `ClaudeAgentConfig/projects/-Users-bruce-deen-Downloads-BuildTrio-Trio-dev-261010-0910-Trio/`; mine it with a `python3 -I` script over the `user` / `assistant` text blocks |
