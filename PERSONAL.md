# Personal NOOP fork — workflow (read before working on NOOP)

Shared by every agent (Claude Code, Codex) working on NOOP for this household. One repo:
`tianyizheng/noop`, a fork of `ryanbr/noop`. Shared clone: `linuxbox:~/src/noop`
(remotes `origin` = ryanbr/noop, `fork` = tianyizheng/noop).

## Branches
- `main` — mirror of upstream `main`. Never commit here.
- `fix/<topic>` — one fix, branched from upstream `main`, one PR to `ryanbr/noop`.
- `personal` — what the phone runs: an upstream release tag + fixes not yet released upstream,
  plus this file and `.github/workflows/personal-ios.yml`. Pushing it builds the IPA.

## New issue
1. Search upstream issues/PRs first; it may already be fixed or in review.
2. Claim it in the table below (commit to `personal`) or open a draft PR, so agents don't collide.
3. Fix on `fix/<topic>` from `origin/main`; open the upstream PR (template, honest hardware note).
4. `git cherry-pick` the commit onto `personal`, push, download the `noop-ios-<build>` artifact.
5. Install as an in-place UPDATE over the existing app. Never uninstall (loses the on-device DB).
   Take a NOOP backup first.

## Upstream release
Rebase `personal` onto the new tag (`git rebase --onto vX.Y.Z <old-tag> personal`); commits upstream
already has drop out. Remove their rows below. Force-push `personal` with `--force-with-lease`.

## Rules
- Commit as `tianyizheng <12518900+tianyizheng@users.noreply.github.com>`, never a work email.
- The build workflow asserts the household identity (`local.household.noop`). If it fails there,
  upstream changed bundle ids — stop and ask; don't edit the assertion to pass.
- The fork's upstream workflows are disabled (incl. the scheduled branch pruner). Keep them disabled.
- Artifacts are public (unsigned, no secrets, 1-day retention). Never add secrets or health data.
- Macs/runners build; linuxbox has no Xcode. Upstream StrandTests host may hang in agent sessions;
  test pure helpers via a SwiftPM harness against `Packages/WhoopStore` + `WhoopProtocol`.

## Open fixes
| Topic | Upstream issue | Fix branch | Upstream PR | On `personal` | Owner |
|---|---|---|---|---|---|
| WHOOP 4.0 labelled 5.0 / MG | #2880 (reverse case) | fix/whoop-model-from-connected-services | #3017 | yes | Claude |
