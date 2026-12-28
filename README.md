# Homelab infrastructure

This repository tracks automation and monitoring configuration for a two-node
Proxmox homelab. The inventory includes both Proxmox nodes, docker-01, ipa01, lnx01 and ansible01.

## Repository map

- `ansible/inventory/hosts.yml` lists confirmed hosts. Shared and per-host
  settings belong in `ansible/group_vars/` and `ansible/host_vars/`.
- `ansible/playbooks/` orchestrates reusable roles in `ansible/roles/`.
  Pin each collection in `ansible/requirements.yml`.
- `monitoring/prometheus/rules/` holds the 26 alerts deployed to docker-01.
  See the [Prometheus runbook](ansible/roles/prometheus_rules/README.md)
  for validation, deployment and rollback.
- `docs/decisions/` holds architectural decisions. `HANDOFF.md` records changes,
  validation and operational steps.

## Rocky 9 hardening

The [hardening runbook](ansible/roles/hardening/README.md) covers SSH access,
fail2ban and VM timekeeping. Run from ansible01 in order through lnx01,
ansible01 and ipa01. Keep the Proxmox console available for recovery.

## Debian and Ubuntu SSH

Follow the [SSH key runbook](ansible/roles/ssh_keys_only/README.md) for
console backups, check mode, apply and recovery. The rollout stops on the
first failure and runs one host at a time through pve2, pve1 and docker-01.

## Management firewall

The [management firewall runbook](ansible/roles/mgmt_firewall/README.md)
covers pve2, pve1 and docker-01, fresh SSH verification and console recovery.
**Add a new admin address before switching to it.** Loki keeps its separate firewall.

## Proxmox fail2ban

The [fail2ban role](ansible/roles/fail2ban/) enables aggressive SSH matching
on both nodes. The web UI jail stays unchanged. Before applying, save the
current jail file as root in each Proxmox web Shell.

```sh
cp -a /etc/fail2ban/jail.local /root/jail.local.before-aggressive
```

From the repository root as keegan on ansible01, check first.

```sh
ansible-playbook --check --diff ansible/playbooks/fail2ban.yml
```

Expect only the SSH mode addition if the rest already matches. Review the
diff before applying. A changed jail file triggers a fail2ban restart.

```sh
ansible-playbook ansible/playbooks/fail2ban.yml
```

For rollback, restore the saved file as root in each affected web Shell.

```sh
cp -a /root/jail.local.before-aggressive /etc/fail2ban/jail.local &&
  fail2ban-client -t && systemctl restart fail2ban
```

## Rocky Linux 9 monitoring

The [Node Exporter role and runbook](ansible/roles/node_exporter/) cover
lnx01, ansible01 and ipa01. Run from ansible01 because its inventory entry
uses a local connection. The Debian exporters remain separately managed.

## Ordered patching

Each successful real run publishes `homelab_last_patch_timestamp_seconds`
through Node Exporter, even when packages are already current.

[Patch Linux hosts](ansible/roles/patching/README.md) from ansible01 only.
Six separate plays stop on failure and keep the Proxmox nodes last. Use
the [per-host commands and recovery steps](HANDOFF.md#ordered-patching)
for separate sudo prompts. Only lnx01 and ipa01 can reboot automatically.

## Local checks

From the repository root with Python 3.13 and Gitleaks 8.30.1 installed, run

```sh
python3.13 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
ansible-galaxy collection install -r ansible/requirements.yml
yamllint .
ansible-lint --offline ansible/
gitleaks git --redact --log-opts="--all"
gitleaks git --pre-commit --staged --redact
```

The last check scans staged changes before committing. GitHub Actions runs
both linters, scans Git history and checks the rules and Grafana backup test
with promtool v3.17.0 on pushes and pull requests.
These checks require no lab credentials or network access to the lab.

Keep credentials in a password manager or encrypted with Ansible Vault.
Never stage plaintext secrets. Review changes to the household network
separately because VLAN 20 carries security cameras. docker-01
unlocks its own disk at boot, but only while ipa01 is up.

## Journal forwarding

[Grafana Alloy](ansible/roles/alloy/README.md) sends systemd journals to
Loki on docker-01. While Loki listens only on loopback, use the docker-01
limit in the [rollout and rollback instructions](HANDOFF.md#alloy-rollout).
The full run stops at lnx01 until Loki is reachable.

## RSS reader

[Miniflux 2.3.6](ansible/roles/miniflux/README.md) runs on lnx01 with
PostgreSQL 18, nginx and a nightly database backup. The role installs, enables
and starts firewalld before allowing HTTPS. The role README covers
the external Vault file, manual FreeIPA certificate, rollout and rollback.
