# Personal NOOP fork — workflow (read before working on NOOP)

Shared by every agent (Claude Code, Codex) working on NOOP for this household. One repo:
`tianyizheng/noop`, a fork of `ryanbr/noop`. Shared clone: `linuxbox:~/src/noop`
(remotes `origin` = ryanbr/noop, `fork` = tianyizheng/noop).

## Branches
- `main` — mirror of upstream `main`. Never commit here.
- `fix/<topic>` — one fix, branched from upstream `main`, one PR to `ryanbr/noop`.
- `personal` — what the phone runs: an upstream release tag + fixes not yet released upstream,
  plus this file, `personal/build-ios-ipa.sh` and `.github/workflows/personal-ios.yml`.
  Pushing does not build.

## Flow (standing approval — agents do every step without asking)
The user tells one agent (Claude Code or Codex) to fix or improve something. That agent then:
1. Searches upstream issues/PRs, then claims the work in the table below (or opens a draft PR).
2. Fixes it on `fix/<topic>` from `origin/main`, with tests, and opens the upstream PR (template,
   honest hardware note). Improvements that upstream wouldn't want can live only on `personal`.
3. Cherry-picks the commit onto `personal` and pushes. No approval needed for pushes to this fork.
4. Builds on the user's Mac by default (free and faster): `personal/build-ios-ipa.sh <build>` from
   the repo root, build = "Installed build" below + 1. Only without a Mac (e.g. Codex on linuxbox),
   use the manual cloud build: `gh workflow run personal-ios.yml --ref personal -f build=<n>`.
5. Once the build and its tests pass, installs it from linuxbox: copy the IPA there, then
   `~/.local/lib/ledger-sideload/noop-install.sh <file.ipa>` (or `<actions-run-id>` for a cloud build).
   It re-signs with the server's Apple ID, installs over Wi-Fi as an in-place update, and keeps the
   previous build as `NOOP.prev.ipa`.
6. Reports the build number and what to check on the phone, and updates the table. The phone shows
   the build in NOOP's strap log header (Live → Strap log → Copy): `App: <version> (<build>) local.household.noop`.

No backup step. If a build is bad: `noop-install.sh rollback`, then revert the commit on `personal`.
Never uninstall the app (that deletes the on-device data); a code rollback doesn't undo a database
migration, so call out any change that migrates the schema before installing it.

## Upstream release
Rebase `personal` onto the new tag (`git rebase --onto vX.Y.Z <old-tag> personal`); commits upstream
already has drop out. Remove their rows below. Force-push `personal` with `--force-with-lease`.

## Rules
- Commit as `tianyizheng <12518900+tianyizheng@users.noreply.github.com>`, never a work email.
- The build workflow asserts the household identity (`local.household.noop`). If it fails there,
  upstream changed bundle ids — stop and ask; don't edit the assertion to pass.
- The fork's upstream workflows are disabled (incl. the scheduled branch pruner). Keep them disabled.
- Artifacts are public (unsigned, no secrets, 1-day retention). Never add secrets or health data.
- The 7-day signature is refreshed by the server's `noop-sideload.timer`; installing a new build
  just replaces the IPA it re-signs.
- Macs/runners build; linuxbox has no Xcode. Upstream StrandTests host may hang in agent sessions;
  test pure helpers via a SwiftPM harness against `Packages/WhoopStore` + `WhoopProtocol`.

## Open fixes
| Topic | Upstream issue | Fix branch | Upstream PR | On `personal` | Owner |
|---|---|---|---|---|---|
| WHOOP 4.0 labelled 5.0 / MG | #2880 (reverse case) | fix/whoop-model-from-connected-services | #3017 | yes (since 437, confirmed on phone) | Claude |
| WHOOP 4.0 vendor channel silent, history stalls | #2991 (related) | fix/whoop4-silent-command-channel | #3018 | yes (438; not yet seen firing) | Claude |
| Sync spins forever when strap answers PENDING but serves no history | — | fix/backfill-session-stuck-without-history | #3019 | yes (439) | Claude |
| OpenAI Coach Astra request and model picker | #2947 (related) | fix/coach-astra | #3020 | yes (440, installed; live API unverified) | Codex |
| Visible workout detections and tennis confirmation | #2187 #928 | personal only | differs from upstream opt-in | 441 installed, phone UI unverified | Codex |
| Oura Gen 4 identification and connection diagnostics | #772 | fix/oura-ore06 | #3021 | 442 installed, ring data verified, personal-only fallback for unsupported manager | Codex |
| Overnight HRV and sleep edit audit | #2943 #1657 | fix/sleep-coverage | #3023 | 443 installed, on-device confirmation pending, personal retained HRV and manual sleep duration | Codex |

Installed build: **443** (rollback: 442).
