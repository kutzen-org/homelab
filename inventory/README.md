# Homelab Declarative Inventory

A declarative YAML inventory is the canonical source of truth for:
1. **Cluster Topology**: Physical Proxmox nodes (`node-01`, `node-02`, `node-03`), hardware specs, management IPs, and storage pools.
2. **Network Segmentation**: Subnets, gateways, and 802.1Q VLAN IDs across management, service, and overlay (Tailscale) networks.
3. **VM/LXC Workloads**: Allocation of VMIDs, node pin / placement, CPU/RAM budgets, optional `data_disk` volumes, declarative Proxmox VE firewall rules, and assigned service roles.

This public repository ships [`inventory/homelab.example.yml`](./homelab.example.yml) with sanitized placeholder values. Keep your live cluster inventory (`homelab.yml`) in a separate private configuration repository.

## Schema Validation
Inventories are strictly governed by [`inventory/schema.json`](./schema.json).

```bash
# Validate the bundled example inventory (default)
python3 inventory/validate.py

# Validate a private inventory file
python3 inventory/validate.py ../homelab-config/homelab.yml
```

## Integration Flow
- **OpenTofu**: Reads `var.inventory_path` (default: `../inventory/homelab.example.yml`) to provision VMs, LXCs, Cloud-Init configurations, and Proxmox VE firewall rules. When running `tofu -chdir=opentofu`, override with `TF_VAR_inventory_path=../../homelab-config/homelab.yml`.
- **Ansible**: Dynamic inventory (`ansible/inventories/homelab.py`) reads `HOMELAB_INVENTORY` (default: `../inventory/homelab.example.yml`) to target playbooks dynamically.
