# Repository settings

The plan executor applies this state with the protected
`php-bin/scripts/configure-github-autorelease` command and verifies it with
`php-bin/scripts/snapshot-github-admin-state`. Snapshots are redacted: only
secret names are retained.

Required repository state:

- Protect `main` with the `protect_main` repository ruleset: require a pull
  request (squash merges only, CODEOWNER review, review-thread resolution),
  require the status checks below on an up-to-date branch, require linear
  history, and block force pushes and branch deletion. Repository
  administrators are bypass actors in `pull_request` mode only: the solo
  owner can merge a pull request past a failing rule but can never push,
  force-push, or delete `main` directly. Classic branch protection (and its
  `enforce_admins` toggle) is retired; the configure script removes it.
- Require the `Plugin contract`, `Plugin contract on ubuntu-latest`, and
  `Plugin contract on ubuntu-24.04-arm` status checks: the plugin test on
  macOS arm64, Linux x86_64, and Linux aarch64. The configure command below
  sets all three, and refuses to drop a check the ruleset already requires.
  Only the Linux jobs run the suite's Linux cases, such as the NixOS refusal,
  so those cases gate a merge, the consumer's unattended ones included, only
  while the ruleset requires the Linux checks.
- Require the base-controlled `Protected controls` status check. It passes
  automatically for unprotected generated paths and for owner-authored pull
  requests (a solo owner cannot approve their own PR, so an owner review
  requirement was unsatisfiable there); any other author touching a path in
  `autorelease/protected-paths.json` requires an exact-head `loadinglucian`
  approval. The sole deterministic exception is a single `readiness/*.json`
  record authored by `github-actions[bot]` on the trusted consumer run's own
  branch, validated against the exact run that wrote it.
- Create the `allow_protected_controls` Actions policy, which the configure
  command below installs. GitHub blocks `pull_request_target` in public
  repositories by default, which stops `Protected controls` with a startup
  failure. The policy covers only `.github/workflows/protected-controls.yml`
  and allows only `pull_request_target` and `workflow_dispatch`. Keep that
  trigger: under `pull_request` a pull request would run its own copy of the
  gate.
- Bind the required checks to the GitHub Actions app, preventing another app
  from satisfying the same context name.
- Enable squash merge, auto-merge, update branch, and automatic head-branch
  deletion; disable merge commits and rebase merge.
- Keep the default workflow token read-only; the merge and readiness job
  explicitly requests write scopes while the compare, synchronization, and
  validation jobs remain `contents: read`.
- Do not allow the workflow token to approve pull requests.
- Because GitHub suppresses ordinary PR events created by `GITHUB_TOKEN`, each
  deterministic PR coordinator explicitly dispatches `ci.yml` and
  `protected-controls.yml` at the exact PR branch through
  `scripts/dispatch-pr-checks`. It waits for every status check the rules on
  `main` require (read from the branch rules API at run time, plus the checks
  the caller names), accepts only newly created successful validator runs for
  that head SHA, and only then publishes the Actions-owned check evidence plus
  PR-visible commit statuses with the exact validator URLs. A required check
  that fails or never runs stops the merge.
- Allow GitHub-owned Actions plus only `jdx/mise-action`, and require every
  Action reference to use a full commit SHA.
- Create the protected `php-autorelease-publish` environment.
- Enable GitHub immutable releases for future repository releases.
- Set `AUTORELEASE_OWNER=loadinglucian`.

CODEOWNERS protects workflows, the consumer, sealing, and merge admission.
Generated snapshots and deterministic readiness records remain outside
CODEOWNERS so their exact-SHA PRs can merge; runtime sealing still rejects
event/readiness paths in a synchronization diff.

```bash
./php-bin/scripts/snapshot-github-admin-state \
  --repo bigpixelrocket/mise-php \
  --output mise-php/docs/admin-state/mise-php-after.json

./php-bin/scripts/configure-github-autorelease \
  --repo bigpixelrocket/mise-php \
  --owner loadinglucian \
  --required-check "Plugin contract" \
  --required-check "Plugin contract on ubuntu-latest" \
  --required-check "Plugin contract on ubuntu-24.04-arm" \
  --environment php-autorelease-publish
```
