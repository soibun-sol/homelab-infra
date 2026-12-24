# Alloy

Forward up to 12 hours of systemd journal history and new entries to Loki.
The stream uses `job="journal"`, the inventory name as `host`, the systemd
unit as `unit`, and the priority keyword as `level`. Mapping session scopes
to `session.scope` keeps individual session IDs out of the label index.

## Variables and prerequisites

`alloy_loki_url` defaults to `http://192.168.30.50:3100/loki/api/v1/push`.
The docker-01 inventory override uses `http://127.0.0.1:3100/loki/api/v1/push`.
Keep the push suffix so the preflight can replace it with `/ready`.

The role assumes Grafana's standard packages and journal group permissions.
It uses a signed APT source on Ubuntu, Debian and Proxmox, and a signed RPM
repository on Rocky 9. The APT key ships with the role. Patching owns upgrades.
The [package environment](https://grafana.com/docs/alloy/latest/configure/linux/)
is `/etc/default/alloy` on Debian systems and `/etc/sysconfig/alloy` on Rocky.
Only `CUSTOM_ARGS` is set to `--disable-reporting`. This keeps the default
loopback listener and leaves `OTEL_CUSTOM_ARGS` intact.

## Example play

```yaml
---
- name: Forward the local Docker host journal
  hosts: docker-01
  become: true
  roles:
    - alloy
```

Use the [rollout runbook](../../../HANDOFF.md#alloy-rollout) from ansible01.
Even in check mode each host must get HTTP 200 from Loki before any changes.
On a fresh host check mode previews installation without installing the key
or requiring package metadata, the service account or the binary. A real
run validates the candidate before replacement, applies pending restarts,
then checks systemd and Alloy readiness. Readiness alone cannot prove
delivery. Verify the host labels in Loki after deployment.
