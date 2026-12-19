# homelab

Reusable declarative infrastructure engine for a 3-node Proxmox VE cluster powered by **OpenTofu**, **Ansible**, **Podman**, **Tailscale**, and **OpenBao**.

Live cluster inventory, operational state, and secrets live separately in a private configuration repository (e.g., `../homelab-config`).

## Repository Layout

- `inventory/` — JSON Schema (`schema.json`), validator (`validate.py`), and sanitized `homelab.example.yml`.
- `opentofu/` — Reusable Proxmox VM Cloud-Init module and root configuration driven by `var.inventory_path`.
- `ansible/` — Dynamic inventory (`inventories/homelab.py`), playbooks, and rootless-ready Podman service roles (`common`, `podman`, `arr_stack`, `immich`, `caddy`, `syncthing`, `observability`, `agentic_coding`).
- `pixi.toml` / `pixi.lock` — Reproducible CLI toolchain (`opentofu`, `ansible`, `ansible-lint`, `ruff`, `pyyaml`, `jsonschema`).

## Quick Start

### 1. Validate Inventory

```bash
# Validate the example inventory
pixi run python inventory/validate.py

# Validate a private cluster inventory
pixi run python inventory/validate.py ../homelab-config/homelab.yml
```

### 2. Provision Infrastructure (OpenTofu)

```bash
export TF_VAR_inventory_path="../homelab-config/homelab.yml"
export PROXMOX_VE_ENDPOINT="https://pve.example.internal:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!automation=<TOKEN_UUID>"
export VAULT_ADDR="https://vault.example.internal"
export VAULT_TOKEN="<OPENBAO_TOKEN>"

tofu -chdir=opentofu init
tofu -chdir=opentofu plan
tofu -chdir=opentofu apply
```

### 3. Configure Workloads (Ansible)

```bash
cd ansible
export HOMELAB_INVENTORY="../../homelab-config/homelab.yml"

ansible workloads -m ping
ansible-playbook playbooks/site.yml
```
