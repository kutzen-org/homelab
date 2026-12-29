#!/usr/bin/env python3
"""
Dynamic Ansible Inventory Script for Homelab.
Reads the declarative YAML inventory from HOMELAB_INVENTORY
(default: ../inventory/homelab.example.yml) and outputs inventory JSON.
"""
import argparse
import ipaddress
import json
import os
import subprocess
import sys
from pathlib import Path

try:
    import yaml
except ImportError:
    # If invoked from an environment lacking PyYAML (e.g. conda base), re-exec with system Python
    for py in ["/usr/bin/python3", "/usr/local/bin/python3"]:
        if os.path.exists(py) and sys.executable != py:
            res = subprocess.run(
                [py, __file__] + sys.argv[1:], check=False, capture_output=False
            )
            sys.exit(res.returncode)
    sys.stderr.write("Error: PyYAML is required. Please install via: pip install pyyaml or sudo apt install python3-yaml\n")
    sys.exit(1)


def find_homelab_yaml():
    env_path = os.environ.get("HOMELAB_INVENTORY", "../inventory/homelab.example.yml")
    candidate = Path(env_path).expanduser()
    if candidate.is_file():
        return candidate.resolve()
    # Fallback relative to ansible/ directory when invoked from repo root
    ansible_dir = Path(__file__).resolve().parent.parent
    rel_candidate = (ansible_dir / candidate).resolve()
    if rel_candidate.is_file():
        return rel_candidate
    return None


def build_inventory():
    yml_path = find_homelab_yaml()
    if not yml_path:
        env_path = os.environ.get("HOMELAB_INVENTORY", "../inventory/homelab.example.yml")
        sys.stderr.write(f"Error: Inventory file not found: {env_path}\n")
        sys.exit(1)

    with open(yml_path, "r", encoding="utf-8") as f:
        data = yaml.safe_load(f) or {}

    cluster = data.get("cluster", {})
    inventory = {
        "_meta": {"hostvars": {}},
        "all": {
            "hosts": [],
            "children": ["nodes", "workloads"],
            "vars": {
                "homelab_cluster_name": cluster.get("name", "homelab"),
                "homelab_domain": cluster.get("domain", "homelab.internal"),
                "homelab_tailnet": cluster.get("tailnet", ""),
                "homelab_openbao_endpoint": cluster.get("secrets_manager", {}).get("endpoint", ""),
            },
        },
        "nodes": {"hosts": []},
        "workloads": {"hosts": []},
    }

    # Proxmox Physical Nodes
    nodes = data.get("nodes", {})
    for node_name, node_info in nodes.items():
        inventory["nodes"]["hosts"].append(node_name)
        inventory["_meta"]["hostvars"][node_name] = {
            "ansible_host": node_info.get("ssh_address") or node_info.get("ip"),
            "ansible_user": "root",
            "node_roles": node_info.get("roles", []),
            "management_interface": node_info.get("management_interface", "vmbr0")
        }
        for role in node_info.get("roles", []):
            group_name = f"node_role_{role}"
            inventory.setdefault(group_name, {"hosts": []})
            if node_name not in inventory[group_name]["hosts"]:
                inventory[group_name]["hosts"].append(node_name)

    # Virtual Machines / Workloads
    workloads = data.get("workloads", {})
    for name, item in workloads.items():
        inventory["workloads"]["hosts"].append(name)
        ip = item.get("ip")
        # Tailscale MagicDNS host name or static IP (strip CIDR prefix if present)
        if not ip or ip == "dhcp":
            ansible_host = name
        else:
            ansible_host = str(ipaddress.ip_interface(ip).ip)

        hostvars = {
            "ansible_host": ansible_host,
            "ansible_user": "ansible",
            "proxmox_node": item.get("node"),
            "vmid": item.get("vmid"),
            "workload_type": item.get("type", "vm"),
            "cores": item.get("cores"),
            "memory_mb": item.get("memory_mb"),
            "workload_tags": item.get("tags", []),
            "tailscale": item.get("tailscale", {})
        }
        if item.get("data_disk"):
            hostvars["data_disk"] = item["data_disk"]
        extra_vars = item.get("vars")
        if isinstance(extra_vars, dict):
            for k, v in extra_vars.items():
                if k not in ("ansible_host", "vmid", "proxmox_node"):
                    hostvars[k] = v
        inventory["_meta"]["hostvars"][name] = hostvars

        # Group by role
        roles = item.get("roles", [])
        for role in roles:
            inventory.setdefault(role, {"hosts": []})
            if name not in inventory[role]["hosts"]:
                inventory[role]["hosts"].append(name)

        # Group by node placement
        node = item.get("node")
        if node:
            node_group = f"placed_on_{node.replace('-', '_')}"
            inventory.setdefault(node_group, {"hosts": []})
            if name not in inventory[node_group]["hosts"]:
                inventory[node_group]["hosts"].append(name)

    return inventory


def main():
    parser = argparse.ArgumentParser(description="Homelab Dynamic Inventory")
    parser.add_argument("--list", action="store_true", help="List active inventory")
    parser.add_argument("--host", help="Get host specific variables")
    args = parser.parse_args()

    inv = build_inventory()

    if args.host:
        hostvars = inv.get("_meta", {}).get("hostvars", {}).get(args.host, {})
        print(json.dumps(hostvars, indent=2))
    else:
        print(json.dumps(inv, indent=2))


if __name__ == "__main__":
    main()
