# Homelab infrastructure

This repository tracks automation and monitoring configuration for a two-node
Proxmox homelab. The inventory includes both Proxmox nodes, docker-01, ipa01, lnx01 and ansible01.

## Repository map

- `ansible/inventory/hosts.yml` lists confirmed hosts. Shared and per-host
  settings belong in `ansible/group_vars/` and `ansible/host_vars/`.
- `ansible/playbooks/` orchestrates reusable roles in `ansible/roles/`.
  Pin each collection in `ansible/requirements.yml`.
- `monitoring/` reserves space for Prometheus rules, Alertmanager configuration
  and Grafana dashboard JSON.
- `docs/decisions/` holds architectural decisions. `HANDOFF.md` records changes,
  validation and operational steps.

## Rocky 9 hardening

The [hardening runbook](ansible/roles/hardening/README.md) covers SSH access,
fail2ban and VM timekeeping. Run from ansible01 in order through lnx01,
ansible01 and ipa01. Keep the Proxmox console available for recovery.

## Proxmox fail2ban

The [fail2ban role](ansible/roles/fail2ban/) manages SSH and web UI jails.
On ansible01 as `keegan`, start in the existing working repository with
Ansible and SSH access configured. Keep that checkout for rollback. Use the
new repository root so Ansible reads its inventory and role paths from
`ansible.cfg`. All fail2ban modules ship with ansible-core.

```sh
previous_repo="$PWD"
git clone --branch codex/import-ansible01 https://github.com/soibun-sol/homelab-infra.git "$HOME/homelab-infra"
cd "$HOME/homelab-infra"
ansible-playbook --check --diff ansible/playbooks/fail2ban.yml
```

Expect only pve1 and pve2, each with `changed=0 failed=0 unreachable=0`.
Stop and investigate any difference. After a clean check, run

```sh
ansible-playbook ansible/playbooks/fail2ban.yml
```

**Rollback** — A clean run needs no rollback. To reapply the previous
managed configuration in the same shell, review the dry run first.

```sh
cd "$previous_repo"
ansible-playbook --check --diff fail2ban.yml
ansible-playbook fail2ban.yml
```

The old playbook restores its intended state. It cannot recover undocumented
manual edits. After merge, omit `--branch codex/import-ansible01` for a fresh clone.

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
both linters and scans fetched Git history on pushes and pull requests.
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
PostgreSQL 18, nginx and a nightly database backup. The role README covers
the external Vault file, manual FreeIPA certificate, rollout and rollback.
