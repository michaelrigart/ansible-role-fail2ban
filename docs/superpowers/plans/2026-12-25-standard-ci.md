# Standard CI for the fail2ban role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans).
> Steps use checkboxes for tracking.

**Status:** Implemented in #14

**Goal:** the fail2ban role runs the standard CI and is ready to publish from a version tag.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, signed in that commit. This is fail2ban's part of step 3. All
role lines run at the same time, by Michael's request of 2026-12-25, so this pull request waits until
aliases `v1.0.0` is published.

**Size:** about 130 lines of non-test code, most of them the copied workflow.

## What is special here

- `tests/converge.sh <image>` already runs on the host and does everything for one image. It becomes
  `tests/run.sh`. There is no `tests/cases.sh`: no script runs inside the container, because Ansible
  applies the playbooks from the host over its Docker connection.
- That connection is in the collection `community.docker`, so `tests/requirements.txt` keeps `ansible`.
- `tests/test.yml` and `tests/custom.yml` are the only YAML files directly in `tests/`, and both are
  playbooks. Nothing moves.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` equal those of aliases byte for byte.
  This role has no allowed difference.
- Pins, exactly: `ansible==14.7.0`, `ansible-core==2.21.7`, `ansible-lint==26.11.1`,
  `cryptography==50.0.2`. No other dependency.
- `tasks`, `handlers`, `templates`, `defaults`, `files` and `vars` do not change.
- The role's tests run on GitHub only, in the CI of the pull request. Locally only checks without a container
  run: `tests/lint.sh`, the shell syntax and the metadata.
- Nothing here pushes a tag.

## Task 1: One entry point for the tests

**Depends on:** nothing

**Files:** rename `tests/converge.sh` to `tests/run.sh`; modify `tests/requirements.txt`, `README.md`

- [x] **Step 1:** Rename with `git mv`. Change only the usage texts to `tests/run.sh <image>`, and name the
  container after its image tag and the process id (`docker create --name "$tag-$$"`).
- [x] **Step 2:** Set the four pins in `tests/requirements.txt`, and `tests/run.sh` in the README.
- [x] **Step 3:** `bash -n tests/run.sh` passes, and `tests/run.sh` without an argument prints the usage line and
  exits non-zero before it calls Docker.
- [x] **Step 4:** Commit: `Start the role's tests with the standard script name`

## Task 2: The standard lint and workflow

**Depends on:** Task 1 (the workflow calls `tests/run.sh`)

**Files:** create `tests/lint.sh`; replace `.ansible-lint` and `.github/workflows/ci.yml`

- [x] **Step 1:** Copy the three files from `feat/standard-ci` of aliases, or from its `main` once merged,
  with the executable bit on `tests/lint.sh`. `git hash-object` gives the same ids as there.
- [x] **Step 2:** `tests/lint.sh` passes with the profile `production`. It fails for a task without a name
  in `tests/test.yml`, and for an unknown play key in `tests/custom.yml`. Restore both.
- [x] **Step 3:** Commit: `Run the standard CI and publish from a version tag`

## Task 3: Metadata, and ready for review

**Depends on:** Task 2 (`tests/lint.sh` and the copied files)

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`, and use
  `michaelrigart.fail2ban` in the README's example.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `fail2ban`, namespace
  `michaelrigart`, no error. `MichaelRigart.` is nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** `tests/lint.sh` passes.
- [x] **Step 4:** Commit: `Publish under the michaelrigart namespace`
- [x] **Step 5:** Right before the final review and the pre-merge review, compare the three copied files with
  aliases again. If they changed there, copy them again first.

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval

- [x] **Step 1:** Push the branch and open the pull request, with the table below, a link to the spec, and
  the hold until aliases `v1.0.0` is published and the copied files still match.
- [x] **Step 2:** `lint`, both `role` jobs and `ci` are green, each `role` job ends with `PASSED on <image>`, and
  `publish` is skipped.
- [x] **Step 3:** Push one commit in which `tests/custom.yml` expects `maxretry` `4` instead of `3`. Both `role`
  jobs fail at `Check the running jails`, and `ci` is red, not skipped. Then put the branch back on the
  reviewed head with `--force-with-lease`, and wait for green.

Step 2 is read from the results: `tests/run.sh` prints `PASSED` as its last command and stops at any failure
before it. For Step 3, [the broken run](https://github.com/michaelrigart/ansible-role-fail2ban/actions/runs/51711580258)
reported the failing task as an annotation through a temporary line in `tests/run.sh`: both `role` jobs failed at
`Check the running jails`, on `client.results[1].stdout == '4'`, and `ci` was red.

## Task 5: Keep the lint rules that the shared profile leaves out

**Depends on:** Tasks 1 and 2

**Files:** modify `tests/run.sh`

Added after Task 4 by [decision 2 of the spec](https://github.com/michaelrigart/ansible-role-aliases/blob/d231b8c5c2cf5eb5d8bee4ee9a81eef409972185/docs/superpowers/specs/2026-12-25-standard-ci-design.md#decisions-made-without-you):
the profile `production` switches off the rules `args`, `complexity`, `event-query`, `loop-var-prefix` and
`run-once`, which the old CI ran.

- [x] **Step 1:** For `debian:13`, `tests/run.sh` first runs the old command,
  `ansible-lint --strict --offline --config-file /dev/null`. A finding fails the run before Docker is called.
- [x] **Step 2:** With an unknown option for `ansible.builtin.file` in `tasks/configuration.yml`, `tests/lint.sh`
  passes and `tests/run.sh debian:13` fails. Restore it. A stand-in for `docker` keeps this without a container.
- [x] **Step 3:** Commit: `Keep the lint rules that the shared profile leaves out`
- [ ] **Step 4:** A new review of the head, then `lint`, both `role` jobs and `ci` are green on the pull request.

## Old and new

`tests/test.yml` and `tests/custom.yml` do not change. `tests/run.sh` is `tests/converge.sh` with a new name, a
name for its container and the lint run of Task 5, so each check below that runs in one of them stays as it is.

| Today | Where it runs now |
|---|---|
| Runner `ubuntu-24.04`, Python 3.13, read-only token | the same; the `ci` job needs no Python |
| On pull requests and pushes to `main` | the same, and on version tags |
| `ansible` 14.2.0, `ansible-lint` 26.11.1 | `ansible` 14.7.0 with `ansible-core` 2.21.7, the same `ansible-lint` |
| Syntax check of `tests/test.yml` and `tests/custom.yml` | `tests/lint.sh`, every playbook in `tests/` |
| No deprecation warning in the syntax check | `tests/lint.sh`, and now in the output of `ansible-lint` too |
| `ansible-lint --strict`, offline | the same through `.ansible-lint`, plus the profile `production` |
| The lint rules `args`, `complexity`, `event-query`, `loop-var-prefix` and `run-once` | `tests/run.sh debian:13`, with the old command |
| `tests/converge.sh` on `ubuntu:24.04` and `debian:13`, one failure stops no other | `tests/run.sh` on both, the same |
| systemd in the container reaches `running` or `degraded` | `tests/run.sh` |
| No deprecation warning while the role is applied | `tests/run.sh` |
| Each playbook applies, and its second run changes nothing | `tests/run.sh` |
| The defaults: `fail2ban-client -t` passes, and the running `sshd` jail has the `ddos` rules | `tests/test.yml` |
| Other settings: `fail2ban-client -t` passes, and `postfix-sasl` runs | `tests/custom.yml` |
| `custom-app` runs with `maxretry` 3, and it and `other-app` use the uploaded filter | `tests/custom.yml` |
| A listed action is uploaded and keeps mode `0600`; an unlisted one is not uploaded | `tests/custom.yml` |
| The jails `sshd` and `legacy` are removed, and a name that was never there is accepted | `tests/custom.yml` |
| An empty list of jails is accepted, and a single name removes `postfix-sasl` | `tests/run.sh` |
| A version that does not exist fails, and the output shows it was requested | `tests/run.sh` |
| State `absent` with an empty version: the play passes and `fail2ban-client` is gone | `tests/run.sh` |
