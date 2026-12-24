Ansible Fail2Ban Role
=====================

An ansible role for installing and configuring fail2ban. This role enables you to customize your local jail as well
as configuring custom filters and actions.

For more information on Fail2Ban, [visit the Fail2Ban website](http://www.fail2ban.org/wiki/index.php/Main_Page)

Requirements
------------

* ansible-core 2.21 or later
* Ubuntu 24.04 or Debian 13. CI applies the role to both on every pull request.
* Rocky Linux 10 and Fedora 45 were checked by hand and are not part of CI. Fedora 45 needs ansible-core 2.22, because
  its Python 3.15 is too new for ansible-core 2.21.

Role Variables
--------------

```yaml
fail2ban_path: path where Fail2Ban is installed on the remote host(s)
fail2ban_filter_path: path where Fail2Ban stores all filters on the remote host(s)
fail2ban_action_path: path where Fail2Ban stores all actions on the remote host(s)
fail2ban_jail_path: path where Fail2Ban stores all custom jails on the remote host(s)
fail2ban_upload_filters_path: local path for the Fail2Ban filter files that should be uploaded
fail2ban_upload_actions_path: local path for the Fail2Ban action files that should be uploaded
fail2ban_pkg_state: indicates the package state; Allowed setting: present, latest
fail2ban_pkg_version: specify the specific package version you wish to install. When specifying a version, the state will be forced to present. When omitting the variable or leaving it empty it will install the package as specified by the state variable. Example value: '=1.1.0-8'
fail2ban_service_state: indicates the service state; Allowed setting: started, stopped
fail2ban_service_enabled: indicates if service needs to be enabled on boot; Allowed settings: true, false
fail2ban_config: is a dict that can hold all settings for your jail.local file
fail2ban_jails: is a dict that can hold all jail configuration that goes in your jail.d directory (one jail per file). The dict key will be used as section name. Set the filter key only when the jail uses another filter than fail2ban's default for it, which is usually the filter with the name of the jail. The mode key selects a filter mode, for filters that have modes. All *.conf files under files/filters are copied to the remote host(s) as custom filters
remove_fail2ban_jails: list with the names of custom fail2ban jails defined in the jail.d folder that should be removed
fail2ban_actions: holds a list with all custom actions that need to be copied to the remote host(s). Your custom actions should be stored under files/actions
```

View the default vars - defaults/main.yml - for a more detailed example.

Upgrading
---------

This version changes the following for existing setups:

* The default jails are now one `sshd` jail in `ddos` mode. It replaces the `sshd` and `sshd-ddos` jails, because
  fail2ban no longer ships the `sshd-ddos` filter. Connections that open SSH and drop count towards a ban, and that
  includes monitoring probes: six within ten minutes ban the address for ten minutes. Set `mode: normal` to turn
  that off.
* Hosts that were set up with the old defaults still have `/etc/fail2ban/jail.d/sshd-ddos.conf`, which fail2ban skips
  with an error in its log. Remove it with:

  ```yaml
  remove_fail2ban_jails:
    - sshd-ddos
  ```

* A jail without a `filter` key now uses fail2ban's own default for that jail. This makes `mode` work, and repairs the
  `openhab-auth`, `pass2allow-ftp`, `postfix-rbl`, `postfix-sasl` and `qmail-rbl` jails. The `freeswitch` jail goes from
  mode `extra` to `normal`; set `mode: extra` to keep the old behaviour.
* Ubuntu 12.04 and Ansible older than 2.21 are no longer supported.

Example Playbook
-------------------------

```yaml
- hosts: servers
  roles:
     - { role: MichaelRigart.fail2ban, become: true }
```

Testing
-------

`tests/converge.sh` applies the role in a systemd container and checks the result. It needs Docker and the packages in
`tests/requirements.txt`:

```shell
pip install --requirement tests/requirements.txt
tests/converge.sh ubuntu:24.04
tests/converge.sh debian:13
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
