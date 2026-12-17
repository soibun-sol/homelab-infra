# Homelab infrastructure

This repository tracks automation and monitoring configuration for a two-node
Proxmox homelab. The initial scaffold runs static checks only. The inventory
contains no hosts, and there are no deployment playbooks yet.

## Repository map

- `ansible/inventory/hosts.yml` will list confirmed hosts. Shared and per-host
  settings belong in `ansible/group_vars/` and `ansible/host_vars/`.
- `ansible/playbooks/` orchestrates reusable roles in `ansible/roles/`.
  Pin each collection in `ansible/requirements.yml`.
- `monitoring/` reserves space for Prometheus rules, Alertmanager configuration
  and Grafana dashboard JSON.
- `docs/decisions/` holds architectural decisions. `HANDOFF.md` records changes,
  validation and operational steps.

## Local checks

From the repository root with Python 3.13 and Gitleaks 8.30.1 installed, run

```sh
python3.13 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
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
separately because VLAN 20 carries security cameras. Rebooting docker-01
requires a person to unlock the disk at the Proxmox console.
