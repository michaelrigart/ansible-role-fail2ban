# Modernize the fail2ban role: implementation plan

**Status:** Implemented in #12. Do not run it again.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan
> task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The role works on Ubuntu 24.04 and Debian 13 with ansible-core 2.21, and CI proves it.

**Architecture:** The role keeps its files and variables and is corrected in place. A script starts a
systemd container per OS, applies two test playbooks twice over Ansible's Docker connection, and is
what CI and developers both run.

**Tech stack:** Ansible, Jinja2, Bash, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-design.md`

## Global constraints

- `ansible` 14.2.0 (ansible-core 2.21), `ansible-lint` 26.11.1; no dependency for the role itself.
- `actions/checkout` v7.0.1 = `3d3c42e5aac5ba805825da76410c181273ba90b1`; `actions/setup-python`
  v7.1.0 = `6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`; pinned by commit, version in a comment.
- No public variable, tag or file of the role is renamed. The handler still answers to
  `restart_fail2ban`.
- The two upload tasks set no `mode` and carry `# noqa: risky-file-permissions` with the reason.
- Every behaviour change in the spec's list is in the README.

## Review focus

Inputs the spec implies, each pinned in Task 1:

1. A package version (`fail2ban_pkg_version: '=1.1.0-8'`): exactly that version is requested, and an
   empty one leaves the state variable in charge.
2. Real YAML values in a jail (`enabled: true`, `maxretry: 3`): fail2ban accepts them.
3. A jail with its own `filter` key: uses that filter and not its name.
4. A playbook that notifies `restart_fail2ban`: the handler is found.
5. A jail in `remove_fail2ban_jails` that is not on the host: no failure, no change.

---

### Task 1: Correct role behaviour, proven in containers

**Depends on:** nothing

**Files:**
- Create: `tests/converge.sh`, `tests/container/Dockerfile`, `tests/requirements.txt`,
  `tests/custom.yml`, `tests/files/filters/custom-app.conf`, `tests/files/actions/listed.conf`,
  `tests/files/actions/unlisted.conf`
- Modify: `tests/test.yml`, `defaults/main.yml`, `handlers/main.yml`, `tasks/*.yml`, `templates/*.j2`

**Interfaces:**
- Produces: `tests/converge.sh <image>`, exit 0 when every check passes; needs `docker` and the
  packages in `tests/requirements.txt`. `tests/test.yml` and `tests/custom.yml` are valid for
  `ansible-playbook --syntax-check` with `tests/inventory`.

- [ ] **Step 1: The container and the script.** `tests/container/Dockerfile` takes `ARG BASE`,
  installs `systemd systemd-sysv dbus python3 python3-apt` and starts `/lib/systemd/systemd`.
  `tests/converge.sh` uses `set -euo pipefail`, removes its container on exit, and:
  - builds the image, runs it with `--detach --privileged --cgroupns=private`, waits for systemd,
    and runs `apt-get update` in it;
  - has one function `converge <playbook> [args]` that runs
    `ansible-playbook -i "<container>," -u root -e ansible_connection=community.docker.docker`,
    fails when the play fails, and fails when the output has `[DEPRECATION WARNING]`;
  - calls it twice for `test.yml`, then twice for `custom.yml`; the second call of each must report
    `changed=0`;
  - then makes two package checks with `custom.yml --tags package`. With
    `fail2ban_pkg_version: '=0.0-none'` the play must fail and name `0.0-none` in its error, which a
    role that ignores the version does not do. With the empty version and `fail2ban_pkg_state: absent`
    fail2ban must be gone afterwards, which it is not when a second task installs it again.
- [ ] **Step 2: The defaults test.** `tests/test.yml` applies `role: "{{ playbook_dir | dirname }}"`
  with `become: true`, then:

  ```yaml
  post_tasks:
    - name: Check the configuration
      ansible.builtin.command: fail2ban-client -t
      changed_when: false
    - name: Read the rules of the running sshd jail
      ansible.builtin.command: fail2ban-client get sshd failregex
      register: sshd_rules
      changed_when: false
      retries: 5
      delay: 1
      until: sshd_rules.rc == 0
    - name: Check that the ddos rules are loaded
      ansible.builtin.assert:
        that: "'identification string' in sshd_rules.stdout"
  ```
- [ ] **Step 3: See it fail.** Run `tests/converge.sh debian:13`. Expected: failure at "set custom
  jails" on `iteritems`.
- [ ] **Step 4: Fix the templates.** `jail.conf.j2` writes the section and every key of the jail with
  `items()`, `filter` included only because it is a key. `jail.local.j2` keeps only `[DEFAULT]`.
  Run again. Expected: failure at "Check the configuration", `Unable to read the filter 'sshd-ddos'`.
- [ ] **Step 5: Fix the defaults** to the spec's single `sshd` jail. Run again. Expected: failure on
  `[DEPRECATION WARNING]` from the bare facts.
- [ ] **Step 6: Update tasks and handler** as the spec's Design says. `tasks/package.yml` installs
  fail2ban in one task: name `fail2ban{{ fail2ban_pkg_version or '' }}`, state `present` when a
  version is set and `fail2ban_pkg_state` otherwise. The `precise` conditions go. Loops use
  `dict2items` and `query('ansible.builtin.fileglob', …)`. Expected: `test.yml` passes twice.
- [ ] **Step 7: The settings test.** `tests/custom.yml` runs after `test.yml`. One `pre_tasks` shell
  task, guarded by `creates`, plants a disabled jail `legacy.conf` and an old `listed.conf` with mode
  `0600`, and notifies `restart_fail2ban`. The role runs with:

  ```yaml
  fail2ban_pkg_version: ''
  fail2ban_upload_filters_path: "{{ playbook_dir }}/files/filters"
  fail2ban_upload_actions_path: "{{ playbook_dir }}/files/actions"
  fail2ban_actions: [listed.conf]
  fail2ban_jails:
    custom-app: {enabled: true, backend: systemd, port: http, maxretry: 3}
    other-app: {enabled: 'true', backend: systemd, port: http, filter: custom-app}
    postfix-sasl: {enabled: 'true'}
  remove_fail2ban_jails: [sshd, never-there, {key: legacy}]
  ```

  Afterwards it asserts: `fail2ban-client -t` exits 0; `custom-app` has `maxretry` 3; `custom-app` and
  `other-app` both load the rule from `custom-app.conf`; `postfix-sasl` is in the status list;
  `listed.conf` has the new content and mode `0600`; `unlisted.conf`, `jail.d/sshd.conf` and
  `jail.d/legacy.conf` do not exist.
- [ ] **Step 8: See it fail, then pass.** Before `remove_fail2ban_jails` accepts plain names:
  expected failure `object of type 'str' has no attribute 'key'`. Then use
  `item.key | default(item)` in that task. Expected: `tests/converge.sh debian:13` and
  `tests/converge.sh ubuntu:24.04` exit 0.
- [ ] **Step 9: Revert checks.** Run `test.yml` of the finished role once in a new container and save it
  with `docker commit`. For each row, start a new container from that snapshot, in which fail2ban runs
  and nothing of `custom.yml` has been planted or removed yet, break that one thing in a scratch copy of
  the role, and see exactly the named check fail. As a control, the unbroken role passes every playbook
  and check from the same snapshot. The two `converge.sh` rows run the whole script on their copy.

  | Broken on purpose | Run | Must fail at |
  |---|---|---|
  | `mode: ddos` dropped from the defaults | `test.yml` | the `ddos` rules assertion |
  | `sshd-ddos` jail back in the defaults | `test.yml` | `fail2ban-client -t` |
  | `filter = <jail name>` forced again | `custom.yml` | `fail2ban-client -t`, for `postfix-sasl` |
  | the jail's own `filter` key not written | `custom.yml` | `fail2ban-client -t`, for `other-app` |
  | custom filters not uploaded | `custom.yml` | `fail2ban-client -t`, for `custom-app` |
  | `maxretry` not written | `custom.yml` | the `maxretry` assertion |
  | the `fail2ban_actions` condition removed | `custom.yml` | the `unlisted.conf` assertion |
  | `mode: '0644'` on the action upload | `custom.yml` | the `listed.conf` mode assertion |
  | only `{key: name}` accepted for removal | `custom.yml` | the removal task, on a plain name |
  | only plain names accepted for removal | `custom.yml` | the `legacy.conf` assertion |
  | `listen: restart_fail2ban` removed | `custom.yml` | the planting task's notify |
  | the version left out of the package name | package check 1 | the play passes, so the script fails |
  | the two original package tasks restored | package check 2 | fail2ban is still installed |
  | a bare `ansible_os_family` | `converge.sh` | the deprecation check |
  | `changed_when: true` on a role task | `converge.sh` | the `changed=0` check |

- [ ] **Step 10: Commit** as "Make the role work on Ubuntu 24.04 and Debian 13".

### Task 2: Lint, metadata, README and workflow

**Depends on:** Task 1 (`tests/converge.sh`, both playbooks)

**Files:**
- Modify: `meta/main.yml`, `README.md`, and any file `ansible-lint` still reports
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: See lint fail.** `ansible-lint --strict`. Expected: failures in `meta/main.yml` at
  least.
- [ ] **Step 2: Metadata** as the spec's Design says: `role_name: fail2ban`, `galaxy_tags`,
  `min_ansible_version: "2.21"`, platforms noble, trixie, EL 10 and Fedora all. Expected:
  `ansible-lint --strict` exits 0 with 0 failures and 0 warnings.
- [ ] **Step 3: README.** Requirements (ansible-core 2.21; which systems CI tests, and that RedHat and
  Fedora are checked by hand), corrected variable descriptions (`fail2ban_jails`: `filter` only when
  it differs, `mode` works; `remove_fail2ban_jails`: names), the four behaviour changes, and how to
  run the tests.
- [ ] **Step 4: Workflow.** On `pull_request` and pushes to `master`, `permissions: contents: read`,
  Python 3.13, packages from `tests/requirements.txt`. Job `lint`: the syntax check of both playbooks,
  failing on `[DEPRECATION WARNING]`, then `ansible-lint --strict`. Job `converge`: a matrix over
  `ubuntu:24.04` and `debian:13` with `fail-fast: false`, running `tests/converge.sh`.
- [ ] **Step 5: Verify and commit.** Run the workflow's lint commands as written, and `ansible-lint
  --strict` over the workflow file. Commit as "Bring metadata and README up to date" and "Run lint
  and the role in CI".

### Task 3: Check Rocky Linux 10 and Fedora 45 by hand

**Depends on:** Task 1

**Files:** none, unless a cause inside the role shows up.

- [ ] **Step 1:** In a scratch copy of the repository, change the Dockerfile and the `apt-get update`
  line to their `dnf` counterparts, and run `tests/converge.sh rockylinux/rockylinux:10` and
  `tests/converge.sh fedora:45`. Expected: both exit 0. The version check needs the RedHat spelling in
  that copy (`-0.0-none`).
- [ ] **Step 2:** Fix a cause inside the role in the role, with both Debian-family runs repeated.
  Record the result for the PR.

### Task 4: The workflow is green on the pull request

**Depends on:** Tasks 2 and 3, the final review and the pre-merge review

**Files:** none, unless a job fails.

- [ ] **Step 1:** Push `feat/modernize` by name and open the pull request against `master`.
- [ ] **Step 2:** Poll `gh pr checks` until every job has finished. Expected: `lint`,
  `converge (ubuntu:24.04)` and `converge (debian:13)` all pass, on the pull request's head commit.
- [ ] **Step 3:** On a failure, read the job's log and fix the cause on the branch, with a fresh
  pre-merge review. When systemd does not start on the runner, change the container options or the way
  it is started; both OSes stay in the matrix. When nothing works, done-when 4 is reported as not met.
