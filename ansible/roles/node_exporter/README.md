# Node Exporter

Install the Rocky Linux 9 EPEL package and enable its systemd service.
The package layout was checked on lnx01 with version 1.13.1. The role
uses the available RPM and leaves `/etc/default/prometheus-node-exporter`
unchanged.

| Variable | Default | Purpose |
| --- | --- | --- |
| `node_exporter_package` | `node-exporter` | EPEL RPM |
| `node_exporter_unit` | `prometheus-node-exporter` | systemd unit |
| `node_exporter_port` | `9100` | TCP firewall port, must match the listener |
| `node_exporter_allowed_source` | `192.168.30.50` | Prometheus IPv4 address |
| `node_exporter_state` | `present` | Use `absent` to roll back a fresh install |

Running firewalld gets a permanent and immediate IPv4 /32 rich rule in
the default zone. Existing permissions remain intact. With firewalld
absent or stopped, the role skips the rule and the listener may be
reachable by other clients. Changing the source or port leaves old rules
in place.

## Example play

```yaml
---
- name: Manage Rocky Linux exporters
  hosts: lnx01,ansible01,ipa01
  become: true
  roles:
    - node_exporter
```

### Run from ansible01

As `keegan` in the repository root, replace the incompatible user collection
(2.2.2) and verify the version before running any playbook.

```sh
ansible-galaxy collection install -r ansible/requirements.yml --force
ansible-galaxy collection list ansible.posix
```

Confirm 1.6.1 is first in the collection search path for core 2.14.18.
A system copy may also appear. This changes the user collection for other
playbooks too. If reverting that change separately, restore the previous
user version with `ansible-galaxy collection install ansible.posix:2.2.2 --force`
only after any host rollback.

Work through lnx01, ansible01 and ipa01 individually. Finish verification
on each before moving on. Record whether EPEL, the package, the service
and the rule already exist. Check that the default zone covers the lab
interface and no broader rule permits port 9100. Without running firewalld,
verify access controls separately before starting the exporter.

```sh
host=lnx01  # Next use host=ansible01, then host=ipa01
ansible-playbook --check --diff ansible/playbooks/node_exporter.yml --limit "$host" -K
```

Review before applying. A simulated EPEL install skips package resolution,
and a missing unit skips service management in check mode. Run once to
apply, then repeat to verify `changed=0 failed=0 unreachable=0`.

```sh
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K
```

### Rollback

For a fresh installation only, keep the same single host selected. Review
the first command before running the second. This removes the matching
rule when firewalld is running, stops and disables the unit, and removes
the RPM. If the package or rule predates this rollout, preserve it and
restore only the changes identified in the dry run. EPEL remains available
for other packages. If firewalld has stopped since deployment, the permanent
rule will need review when it returns.

```sh
ansible-playbook --check --diff ansible/playbooks/node_exporter.yml --limit "$host" -K -e node_exporter_state=absent
ansible-playbook ansible/playbooks/node_exporter.yml --limit "$host" -K -e node_exporter_state=absent
```
