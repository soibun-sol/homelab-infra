# fail2ban

Installs fail2ban and python3-systemd on Proxmox, manages the web UI filter
and jail.local, and enables and starts the service. Changes to either file
trigger a restart. The SSH jail inherits five retries and the Proxmox jail
allows three. Both use a ten-minute window and a two-hour ban.
With passwords off, normal mode does not count failed attempts on real accounts such as root.

## Variables

Set `f2b_peer` per host to the other Proxmox node's IP address. It has no
default. The jail ignores that address, loopback and 192.168.10.20.

## Example play

```yaml
---
- name: Configure fail2ban on Proxmox nodes
  hosts: proxmox
  roles:
    - fail2ban
```

Use the [repository instructions](../../../README.md#proxmox-fail2ban) for
check mode, apply and rollback. The inventory uses root on both nodes.
