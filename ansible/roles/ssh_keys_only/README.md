# ssh_keys_only

Manage the existing SSH drop-in on Debian and Ubuntu with ansible-core
2.14.18 built-ins. Root key access keeps Proxmox cluster operations and
Ansible working. The role reads authorized_keys through the Proxmox symlink
and never writes it.

## Variables

`ssh_keys_only_root_login` defaults to `"prohibit-password"`. The docker-01
inventory override is `"no"` because Ansible connects as ubuntuserver.

## Example play

```yaml
---
- name: Enforce key login on pve2, pve1, then docker-01
  hosts: pve2,pve1,docker-01
  order: reverse_sorted
  serial: 1
  any_errors_fatal: true
  become: true
  roles:
    - ssh_keys_only
```

## Run

Confirm a fresh key login for each inventory user and keep console access
open. A parseable public key alone cannot prove you hold its private key.
Before applying, save the current file once as root in each Proxmox web
Shell and in docker-01's console (use `sudo -i` there).

```sh
cp -a /etc/ssh/sshd_config.d/01-homelab.conf /root/01-homelab.conf.before-keys
```

From the repository root as keegan on ansible01, check first.

```sh
ansible-playbook --check --diff ansible/playbooks/ssh_keys_only.yml
```

Check mode tests the keys and previews file changes. Investigate any diff
because the existing files should match. Run twice to confirm changed=0.

```sh
ansible-playbook ansible/playbooks/ssh_keys_only.yml
ansible-playbook ansible/playbooks/ssh_keys_only.yml
```

Real runs validate changed candidates before installation and test the full
configuration before any reload. Only changes trigger a reload of ssh.
The role checks both effective settings even on unchanged runs. A failed
check stops the rollout and restores any file changed on that host.
Verify fresh key sessions before closing consoles.

## Rollback

On affected hosts in reverse order, use the Proxmox web Shell or docker-01
console as root. Restore the saved file and reload only if validation passes.

```sh
cp -a /root/01-homelab.conf.before-keys /etc/ssh/sshd_config.d/01-homelab.conf &&
  /usr/sbin/sshd -t && systemctl reload ssh
```
