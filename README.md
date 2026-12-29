# homelab

[![CI](https://github.com/kutzen-org/homelab/actions/workflows/ci.yml/badge.svg)](https://github.com/kutzen-org/homelab/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![OpenTofu](https://img.shields.io/badge/OpenTofu-%3E%3D1.10-purple.svg)](https://opentofu.org/)
[![Ansible](https://img.shields.io/badge/Ansible-2.21%2B-red.svg)](https://www.ansible.com/)
[![Ruff](https://img.shields.io/badge/lint-ruff-261230.svg)](https://docs.astral.sh/ruff/)

Reusable declarative infrastructure engine for a 3-node Proxmox VE cluster powered by **OpenTofu**, **Ansible**, **Podman**, **Tailscale**, and **OpenBao**.

Live cluster inventory, operational state, and secrets live separately in a private configuration repository (e.g., `../homelab-config`).

## Architecture

```mermaid
flowchart LR
  Config["Private Config Repo\n(homelab.yml / tfvars / backend.hcl)"]
  OpenBao["OpenBao\n(Secrets)"]
  Tofu["OpenTofu\n(Proxmox VMs, LXCs & Firewall)"]
  Ansible["Ansible\n(Dynamic Inventory + Roles)"]

  Config --> Tofu
  OpenBao --> Tofu
  Config --> Ansible

  subgraph Cluster["3-Node Proxmox VE Cluster (Tailscale Mesh)"]
    Node1["node-01\ningress-01 (Caddy)\nmoonfin-proxy (Edge LXC)\nagent-01 / dev-01"]
    Node2["node-02\nmedia-01 (*arr + Gluetun)\nphotos-01 (Immich)"]
    Node3["node-03\nsync-01 (Syncthing)"]
  end

  Tofu --> Cluster
  Ansible --> Cluster
```

## Service Catalog

| Role | Services | Default Ports | Host (example) |
| --- | --- | --- | --- |
| `common` | Base packages, `fail2ban` (systemd backend), `unattended-upgrades` | — | all workloads |
| `podman` | Podman engine, Docker-compatible socket symlink, user lingering | — | container hosts |
| `caddy` | Caddy reverse proxy (`tls internal` for `.internal`/`.lan`, Cloudflare DNS-01 wildcard TLS via `CLOUDFLARE_API_TOKEN` + `ACME_EMAIL`, or HTTP-01 ACME) | `80`, `443` | `ingress-01` |
| `moonfin_proxy` | Isolated unprivileged LXC edge reverse proxy (native Caddy + Cloudflare DNS-01 TLS, `nftables` egress hardening, optional WireGuard + PROXY protocol v2) | `443`, `51820/udp` | `moonfin-proxy` |
| `arr_stack` | Jellyfin, Radarr, Sonarr, Prowlarr, Seerr, Bazarr, Cleanuparr, Dispatcharr, Jellyball, Recyclarr (+ Web UI), Maintainerr, Tracearr, BookOrbit (+ pgvector), FlareSolverr, Notifiarr, Lidarr, Kima, Gluetun (ProtonVPN), qBittorrent | `8096`, `7878`, `8989`, `9696`, `5055`, `6767`, `11011`, `9191`, `8000`, `7982`, `6246`, `3001`, `8787`, `8191`, `5454`, `8686`, `3030`, `8080`, `6881` | `media-01` |
| `immich` | Immich server, machine learning, Valkey, Postgres (VectorChord) | `2283` | `photos-01` |
| `syncthing` | Syncthing continuous file sync | `8384`, `22000`, `21027` | `sync-01` |
| `agentic_coding` | Build tools, `uv`, `pixi`, Antigravity CLI, `tmux` | — | `agent-01` |

## Repository Layout

- `inventory/` — JSON Schema (`schema.json`), validator (`validate.py`), and sanitized `homelab.example.yml`.
- `opentofu/` — Root configuration driven by `var.inventory_path`, including `modules/proxmox-vm/` (VM Cloud-Init), `modules/proxmox-lxc/` (unprivileged LXC), `firewall.tf` (declarative Proxmox VE firewall), and `encryption.tf` (native AES-GCM state encryption).
- `ansible/` — Dynamic inventory (`inventories/homelab.py`), playbooks, and service roles (`common`, `podman`, `arr_stack`, `immich`, `caddy`, `moonfin_proxy`, `syncthing`, `agentic_coding`).
- `pixi.toml` / `pixi.lock` — Reproducible CLI toolchain (`opentofu`, `ansible`, `ansible-lint`, `ruff`, `pyyaml`, `jsonschema`).

## Quick Start

### 1. Validate Inventory

```bash
# Validate the example inventory
pixi run validate

# Validate a private cluster inventory
pixi run python inventory/validate.py ../homelab-config/homelab.yml
```

### 2. Provision Infrastructure (OpenTofu)

State is stored in **Cloudflare R2** (`backend "s3"` with native `use_lockfile = true`) and encrypted client-side with **OpenTofu native AES-GCM encryption** (`opentofu/encryption.tf`). Tailscale OAuth client credentials are read via an `ephemeral` OpenBao resource and used to mint single-use, 1-hour `tailscale_tailnet_key` auth keys per VM.

```bash
export TF_VAR_inventory_path="../../homelab-config/homelab.yml"
export TF_VAR_state_encryption_passphrase="<32+ char passphrase>"
export AWS_ACCESS_KEY_ID="<r2-access-key-id>"
export AWS_SECRET_ACCESS_KEY="<r2-secret-access-key>"
export PROXMOX_VE_ENDPOINT="https://pve.example.internal:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!automation=<TOKEN_UUID>"
export VAULT_ADDR="https://vault.example.internal"
export VAULT_TOKEN="$(bao print token)" # or <OPENBAO_TOKEN>
# Or, when use_openbao = false:
# export TAILSCALE_OAUTH_CLIENT_ID="<tskey-client-...>"
# export TAILSCALE_OAUTH_CLIENT_SECRET="<tskey-client-secret>"

pixi run tofu -chdir=opentofu init -backend-config=../../homelab-config/backend.hcl
# First-time migration from local state:
# pixi run tofu -chdir=opentofu init -backend-config=../../homelab-config/backend.hcl -migrate-state

pixi run tofu -chdir=opentofu plan -var-file=../../homelab-config/terraform.tfvars
pixi run tofu -chdir=opentofu apply -var-file=../../homelab-config/terraform.tfvars
```

### 3. Configure Workloads (Ansible)

```bash
cd ansible
export HOMELAB_INVENTORY="../../homelab-config/homelab.yml"

pixi run ansible workloads -m ping
pixi run ansible-playbook playbooks/site.yml
```
