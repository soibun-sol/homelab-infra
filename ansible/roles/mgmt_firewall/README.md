# mgmt_firewall

Install the captured nftables rules and systemd unit as root, mode 0644.
Both Proxmox nodes use `files/proxmox.nft`. The VM uses `files/docker-01.nft`.
Only the `inet mgmt` table is managed. Port 3100 and loki-firewall are separate.

## Variables and example

No role settings are required. Inventory supplies `ansible_host`, `ansible_user`
and optionally `ansible_port` (default 22). The controller needs a working
noninteractive SSH key and trusted host key for each inventory login.
Import the complete playbook from a file alongside it to retain the
serial order and failure checks.

```yaml
---
- name: Apply management access rules
  ansible.builtin.import_playbook: mgmt_firewall.yml
```

## Run

Keep a console open and run only one rollout at a time. From the repository
root as keegan on ansible01, preview the file changes first.

```sh
ansible-playbook --check --diff ansible/playbooks/mgmt_firewall.yml
```

Check mode previews files only. It never arms recovery or applies rules.
Investigate unexpected differences before proceeding. Apply and repeat
to verify idempotence.

```sh
ansible-playbook ansible/playbooks/mgmt_firewall.yml
ansible-playbook ansible/playbooks/mgmt_firewall.yml
```

Expect changed=0 even on first adoption if files, permissions and service
state match. The order is pve2, pve1, docker-01. Unit changes trigger
daemon-reload. Only a rules change triggers a restart and five-minute
local recovery timer. The role validates the replacement with nft before
installation. Established connections bypass the restrictions, so a new
SSH login with multiplexing disabled must succeed before cancellation.
The role also checks the table and enabled, active service.

## Add an admin address

**Add the new IPv4 address before using it.** From the existing address,
add it to the `admins` set in each applicable source file in a reviewed
change. Keep the current address, ansible01 and the existing peer entries.
Follow the run steps above. Test a new login from the new address before
retiring any old address in a separate change. The automatic test covers
ansible01 only.

## Console rollback

After a failed login, wait five minutes from timer creation. Do not reboot
or rerun during recovery. A reboot loses the transient timer. If the timer
never armed or recovery failed, use the node's local console or Proxmox
Shell for a reachable node, or VM 200's Console for docker-01. Work as root
(`sudo -i` on the VM). Check the timer and recovery log first.

```sh
systemctl status mgmt-undo.timer
journalctl -u mgmt-undo.service -n 30
```

For a host with previous rules, confirm the backup belongs to this change.
Restore it after the timer has finished. If multiple hosts need recovery,
work in reverse rollout order.

```sh
/usr/sbin/nft -c -f /root/mgmt-firewall.nft.prev &&
  install -o root -g root -m 0644 /root/mgmt-firewall.nft.prev /etc/mgmt-firewall.nft &&
  /usr/sbin/nft -f /etc/mgmt-firewall.nft
/usr/sbin/nft list table inet mgmt
```

Only for a first installation with no previous file, disable and stop the
unit. Its ExecStop removes the table. Remove it manually if still present.
This leaves management ports without these restrictions.

```sh
systemctl disable --now mgmt-firewall.service
if /usr/sbin/nft list table inet mgmt >/dev/null 2>&1; then
  /usr/sbin/nft delete table inet mgmt
fi
```

Verify a fresh SSH login and correct the repository before another run.
The timer rolls back rules only. If the unit changed incorrectly, restore
the known-good unit from the previous revision and run `systemctl daemon-reload`.
