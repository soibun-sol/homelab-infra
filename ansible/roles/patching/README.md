# Patching

Use [patch.yml](../../playbooks/patch.yml) from the repository root on
ansible01 as keegan. Its inventory connection is local. Running elsewhere
could update the wrong machine. The role uses built-ins from core 2.14.18.

Each play selects one host and sets `any_errors_fatal`. Inventory order
cannot change the sequence. With different sudo passwords, follow the
[per-host runbook](../../../HANDOFF.md#ordered-patching). A failed invocation
cannot prevent someone from launching another one. Stop on any error.

## Variables and example

- `patching_reboot_allowed` defaults to false. The playbook enables it for
  lnx01 and ipa01. A separate hostname guard excludes every other target
  even with an extra variable override.
- `patching_vmids` maps guest names to PBS metric labels. See
  [defaults](defaults/main.yml). Physical nodes skip the backup query.

```yaml
- name: Patch lnx01
  hosts: lnx01
  become: true
  any_errors_fatal: true
  vars:
    patching_reboot_allowed: true
  roles:
    - patching
```

## Maintenance checks

Root needs 2 GiB free and a separate boot filesystem needs 200 MiB.
The controller asks Alertmanager for active, unsilenced, uninhibited
alerts and blocks on critical severity. Prometheus calculates the age of
the newest guest backup using its own clock. Missing, future or 26-hour-old
and older backups block updates. Both APIs must be reachable on docker-01.

Rocky installs dnf-utils and updates all packages. Ubuntu and Proxmox use
APT dist-upgrade, which can remove packages to resolve dependencies.
Review the transaction before applying. Rocky uses `needs-restarting -r`
including on ansible01, where a hint is advisory for the container.
It has no independent kernel. Ubuntu checks /var/run/reboot-required.
Proxmox compares the running release with the highest version-sorted
vmlinuz-*-pve image in /boot. Arrange any manual restarts separately.
docker-01 needs console access for disk unlock.

The role waits for FreeIPA services on ipa01 and checks exact running
container names on docker-01. Every host must accept a local TCP connection
on 127.0.0.1 port 9100 and have no newly failed systemd units.

Check mode runs live probes against current state and simulates package
changes using existing metadata. Missing DNF cache can prevent a preview.
If needs-restarting is absent and dnf-utils installation is only simulated,
the reboot hint is unknown. Check mode cannot predict post-update health.
A real run reports any remaining reboot requirement after automatic restarts.
With unchanged repositories and no pending eligible restart, repeat runs
should report zero changes.

## Last successful patch run

After health checks pass and before the summary, the role reads Unix
seconds from the target and writes `homelab_last_patch_timestamp_seconds`
to `/var/lib/prometheus/node-exporter/patching.prom` (root:root, mode
`0644`). The directory must already exist or the real run fails.

The gauge records when the host last passed patching, even if no packages
needed updates. Refreshing it adds nothing to the changed count. Check
mode and earlier failures leave the previous timestamp untouched.
