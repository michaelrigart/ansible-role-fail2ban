# Modernize the fail2ban role

**Status:** Implemented in #12
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations"
**Size:** about 280 lines of non-test code, added plus deleted: about 200 in the role (`tasks/`,
`templates/`, `defaults/`, `handlers/`, `meta/`, 170 lines today, most of which change) and about 80
for the workflow, the container and its script.

## Summary

- **Goal.** The role works on Ubuntu 24.04 and Debian 13 with ansible 14.2 / ansible-core 2.21.
- **Done when.** Syntax check and `ansible-lint` pass without deprecation warnings, and a GitHub
  Actions workflow runs both on every PR. It also runs the role for real on both OSes.
- **Your choices.** One `sshd` jail in `ddos` mode replaces `sshd` plus `sshd-ddos`. RedHat and
  Fedora stay, checked once by hand. CI runs the role in containers.
- **New since your answers.** The role writes `filter = <jail name>` into every jail. That makes
  fail2ban ignore `mode`, and breaks five stock jails such as `postfix-sasl`. The role will write
  `filter` only when you set it.

## Mandate

- **Goal.** Bring the role up to date with ansible 14.2 / ansible-core 2.21, correct on Ubuntu 24.04
  and Debian 13, keeping its public variables and behaviour except for the changes listed under
  Behaviour changes.
- **Done when.**
  1. `ansible-playbook -i tests/inventory --syntax-check` exits 0 for `tests/test.yml` and
     `tests/custom.yml`, and prints no `[DEPRECATION WARNING]`.
  2. `ansible-lint` reports 0 failures and 0 warnings.
  3. `tests/converge.sh ubuntu:24.04` and `tests/converge.sh debian:13` exit 0 (what they check is
     under Tests).
  4. The workflow runs 1, 2 and 3 on every pull request and is green on this one.
  5. The role has run once on Rocky Linux 10 and Fedora 45 in throwaway containers, with
     `fail2ban-client -t` exiting 0, and the PR states the result.
  6. The README describes every behaviour change.
- **May touch.** Only this repository, `michaelrigart/ansible-role-fail2ban`, on `feat/modernize`.
- **Increments.** One.
- **Dependencies.** None for the role. For CI only:
  - `ansible` 14.2.0, https://pypi.org/project/ansible/14.2.0/
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/26.11.1/
  - `actions/checkout` v7.0.1, https://github.com/actions/checkout, pinned by commit
  - `actions/setup-python` v7.1.0, https://github.com/actions/setup-python, pinned by commit
  - the `ubuntu:24.04` and `debian:13` images from Docker Hub
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. An `ansible-lint` rule that can only be met by renaming a public variable: skip that rule on
     that line, and keep the name.
  2. Systemd does not start in a container on GitHub's runner: change the container options or the
     way it is started. Both OSes stay in CI. If nothing works, done-when 4 is not met, and I report
     that instead of calling the work finished.
  3. Rocky or Fedora fails: fix a cause inside the role in this run, whatever its size. A cause
     outside the role (a package repository, an image) leaves done-when 5 unmet, and the PR says so.

## What is wrong today

Measured by running the role in systemd containers of both OSes, with ansible-core 2.21.

| Problem | Effect |
|---|---|
| `iteritems()` in both templates | the play fails at "set custom jails" |
| The default `sshd-ddos` jail; its filter no longer ships | the play is green, fail2ban logs an error and skips the jail |
| `filter = <jail name>` always written | `mode` is ignored; `postfix-sasl`, `postfix-rbl`, `qmail-rbl`, `openhab-auth` and `pass2allow-ftp` have no filter file of that name |
| `remove_fail2ban_jails` entries read as `item.key` | the plain names the README describes fail |
| Bare `ansible_*` facts | deprecated; removed in ansible-core 2.24 |
| `tests/test.yml` finds the role by folder name | from a worktree it tests another checkout |
| Old syntax and metadata | 34 `ansible-lint` failures |

`logpath: /var/log/auth.log` does no harm: that file is absent on a minimal install of either OS,
but the `sshd` jail reads the systemd journal and ignores `logpath`.

## Design

The role is updated in place. File layout, variable names and tags stay as they are.

- **Defaults.** `fail2ban_jails` holds one jail:

  ```yaml
  fail2ban_jails:
    sshd:
      enabled: 'true'
      port: 'ssh'
      mode: 'ddos'
      maxretry: '6'
  ```

  In fail2ban, `ddos` mode is the normal sshd rules plus the ones the old `sshd-ddos` filter held.
- **Jail template.** It iterates with `items()` and writes a `filter` line only when the jail sets
  `filter`. Otherwise `jail.conf` applies: its default is the jail's name plus its `mode`, and
  stock jails with another filter keep it.
- **`jail.local` template.** Only the `[DEFAULT]` section is left. The branch for Ubuntu 12.04 goes,
  and so do the `precise` conditions in the tasks.
- **`remove_fail2ban_jails`.** An entry is a plain name, as documented, or `{key: name}`, the only
  form that worked until now.
- **Package.** An empty `fail2ban_pkg_version` behaves like an unset one, as the README says. The
  EPEL task stays for RedHat systems other than Fedora; `yum` is now only an alias for `dnf`, so it
  uses the generic package module.
- **Handler.** It keeps its name, `restart_fail2ban`, and the lint rule on names is skipped on that
  line. Changed after sign-off: see Decisions made without you.
- **Syntax.** Full module names, `loop` instead of `with_*`, `ansible_facts[...]`, real booleans and
  quoted modes.
- **Permissions of uploaded filters and actions** stay as they are now: the role sets no mode, so a
  file someone restricted on the host (an action can hold a token) stays restricted. The lint rule
  that asks for a mode is skipped on those two tasks, with the reason in the task file.
- **Metadata.** `galaxy_tags` replaces `categories`; `role_name: fail2ban` keeps the Galaxy name
  and makes lint independent of the folder name; `min_ansible_version` is `"2.21"`, the version CI
  tests; platforms are Ubuntu noble, Debian trixie, EL 10 and Fedora.

## Behaviour changes

Each is in the README.

1. The default jails are one `sshd` jail in `ddos` mode. Connections that open SSH and drop count
   towards a ban, which includes monitoring probes: six within ten minutes ban the address for ten
   minutes. `mode: normal` turns that off.
2. A jail without `filter` uses fail2ban's own default for it. Compared for every stock jail on both
   OSes: the five broken ones above now work, `freeswitch` goes from mode `extra` to fail2ban's own
   `normal` (`mode: extra` restores it), and all others load the same rules.
3. Hosts set up with the old defaults keep `/etc/fail2ban/jail.d/sshd-ddos.conf`. fail2ban skips it
   with an error in its log. `remove_fail2ban_jails: [sshd-ddos]` removes it.
4. Ubuntu 12.04 and Ansible older than 2.21 are no longer supported.

## Tests

- **`tests/test.yml`** applies the role with its defaults. It finds the role from its own location,
  so it always tests the checkout it is in. It then checks that `fail2ban-client -t` exits 0 (it
  exits 255 for a missing filter), that the `sshd` jail is running, and that the jail has loaded
  the `ddos` rules.
- **`tests/custom.yml`** applies the role with other settings and checks the result:
  - a custom filter, and a jail that uses it
  - two action files, of which only the one listed in `fail2ban_actions` is copied
  - the stock jail `postfix-sasl` without a `filter`
  - removal of one jail by plain name and one by `{key: name}`
  - an uploaded action restricted to `0600` on the host, which keeps that mode when its content
    changes
  - an empty `fail2ban_pkg_version`
- **`tests/converge.sh <image>`** builds a systemd container from the image, runs each playbook
  twice against it, and fails when a playbook fails, prints `[DEPRECATION WARNING]`, or changes
  anything on its second run. CI and a developer run the same script.
- Each check is shown to fail once with its fix reverted.

**Workflow.** `.github/workflows/ci.yml` runs on pull requests and on pushes to `master`, with
read-only permissions. One job runs the syntax check and `ansible-lint`; a second runs
`tests/converge.sh` for each of the two images. Versions come from `tests/requirements.txt`.

## Rejected alternatives

- **Rewriting the role** around a new variable layout: breaks every existing user for no gain.
- **`filter: sshd[mode=ddos]` in the defaults**, keeping the forced `filter` line: `mode` would
  still be ignored for users who follow fail2ban's documentation, and the five stock jails would
  stay broken.
- **Molecule:** a further dependency for what one short script does.
- **Removing `sshd-ddos.conf` automatically:** it could delete a jail someone defined on purpose.

## Risks

- **The container needs `--privileged`** for systemd. It runs only on a throwaway runner or a
  developer's machine, and the workflow has no secrets.
- **RedHat and Fedora can break unnoticed later,** because CI does not cover them. The README says
  which systems CI tests.

## Decisions made without you

1. **The handler keeps its name.** The signed design renamed it for the linter and let it listen to
   `restart_fail2ban`. The final review showed what that breaks: a playbook that defines its own
   `restart_fail2ban`, for example to reload instead of restart, replaces the role's handler today,
   and after the rename both would run. No OS forces that change.
   - Options: rename and describe the change in the README, or keep the name and skip the lint rule
     `name[casing]` on that line.
   - Taken: keep the name. Nothing changes for users, and the handler needs no `listen`.
   - To reverse: name the handler `Restart fail2ban`, add `listen: restart_fail2ban`, and add the
     change to the README.
