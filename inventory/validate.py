#!/usr/bin/env python3
"""
Validates a homelab inventory YAML file against inventory/schema.json.
Can be executed directly or with Pixi python:
  python3 inventory/validate.py
  python3 inventory/validate.py ../homelab-config/homelab.yml
"""
import argparse
import ipaddress
import sys
from pathlib import Path

import jsonschema
import yaml


def validate_inventory(inventory_arg=None):
    repo_root = Path(__file__).resolve().parent.parent
    schema_path = repo_root / "inventory" / "schema.json"

    if inventory_arg:
        inventory_path = Path(inventory_arg).expanduser()
    else:
        inventory_path = repo_root / "inventory" / "homelab.example.yml"

    if not schema_path.is_file():
        print(f"Error: Schema file not found at {schema_path}", file=sys.stderr)
        return 1

    if not inventory_path.is_file():
        print(f"Error: Inventory file not found at {inventory_path}", file=sys.stderr)
        return 1

    with open(schema_path, "r", encoding="utf-8") as f:
        schema = yaml.safe_load(f)

    with open(inventory_path, "r", encoding="utf-8") as f:
        data = yaml.safe_load(f)

    try:
        jsonschema.validate(instance=data, schema=schema)
    except jsonschema.ValidationError as err:
        print(f"Schema Validation Error at path {list(err.path)}: {err.message}", file=sys.stderr)
        return 2

    # Semantic validation checks
    nodes = data.get("nodes", {})
    templates = data.get("templates", {})
    workloads = data.get("workloads", {})
    roles_dir = repo_root / "ansible" / "roles"
    errors = []

    template_map = {}
    for tpl_name, tpl in templates.items():
        if "vmid" in tpl:
            template_map[tpl["vmid"]] = (tpl_name, tpl.get("node"))

    # Validate cluster-level firewall CIDRs
    cluster_fw = data.get("cluster", {}).get("firewall") or {}
    for cidr in cluster_fw.get("admin_cidrs", []):
        try:
            ipaddress.ip_network(cidr, strict=False)
        except ValueError:
            errors.append(
                f"cluster.firewall.admin_cidrs contains invalid CIDR '{cidr}'"
            )

    seen_vmids = {}
    for wl_name, wl in workloads.items():
        wl_node = wl.get("node")
        if wl_node not in nodes:
            errors.append(
                f"Workload '{wl_name}' references unknown node '{wl_node}' "
                f"(valid nodes: {', '.join(sorted(nodes))})"
            )

        vmid = wl.get("vmid")
        if vmid in seen_vmids:
            errors.append(
                f"Duplicate VMID {vmid} shared by workloads '{seen_vmids[vmid]}' and '{wl_name}'"
            )
        else:
            seen_vmids[vmid] = wl_name

        if wl.get("type") == "lxc":
            tpl_file = wl.get("template_file_id")
            if not tpl_file or not str(tpl_file).strip():
                errors.append(
                    f"LXC workload '{wl_name}' must specify a non-empty 'template_file_id'"
                )
            if wl.get("template_checksum") and not wl.get("template_checksum_algorithm"):
                errors.append(
                    f"LXC workload '{wl_name}' specifies 'template_checksum' without 'template_checksum_algorithm'"
                )

        tpl_vmid = wl.get("template_vmid")
        if tpl_vmid is not None and template_map:
            if tpl_vmid not in template_map:
                errors.append(
                    f"Workload '{wl_name}' references unknown template_vmid {tpl_vmid}"
                )
            else:
                tpl_name, tpl_node = template_map[tpl_vmid]
                if tpl_node is not None and tpl_node != wl_node:
                    errors.append(
                        f"Workload '{wl_name}' on node '{wl_node}' references template "
                        f"'{tpl_name}' (vmid {tpl_vmid}) on node '{tpl_node}'"
                    )

        if roles_dir.is_dir():
            for role in wl.get("roles", []):
                if not (roles_dir / role).is_dir():
                    errors.append(
                        f"Workload '{wl_name}' references missing Ansible role '{role}' "
                        f"(expected directory: ansible/roles/{role})"
                    )

        wl_ip = wl.get("ip")
        if wl_ip is not None and wl_ip != "dhcp":
            try:
                ipaddress.ip_interface(wl_ip)
            except ValueError:
                errors.append(
                    f"Workload '{wl_name}' has invalid static IP/CIDR '{wl_ip}'"
                )
            if not wl.get("gateway"):
                errors.append(
                    f"Workload '{wl_name}' specifies static IP '{wl_ip}' without a gateway"
                )

        wl_fw = wl.get("firewall") or {}
        for idx, rule in enumerate(wl_fw.get("rules", [])):
            for field in ("source", "dest"):
                val = rule.get(field)
                if val:
                    try:
                        ipaddress.ip_network(val, strict=False)
                    except ValueError:
                        errors.append(
                            f"Workload '{wl_name}' firewall.rules[{idx}].{field} "
                            f"has invalid IP/CIDR '{val}'"
                        )

    if errors:
        for msg in errors:
            print(f"Semantic Validation Error: {msg}", file=sys.stderr)
        return 2

    print(f"Inventory validation successful: {inventory_path} strictly conforms to schema.json.")
    return 0


def main():
    parser = argparse.ArgumentParser(
        description="Validate a declarative homelab inventory YAML file against inventory/schema.json."
    )
    parser.add_argument(
        "inventory_path",
        nargs="?",
        default=None,
        help="Path to the inventory YAML file (defaults to inventory/homelab.example.yml).",
    )
    args = parser.parse_args()
    return validate_inventory(args.inventory_path)


if __name__ == "__main__":
    sys.exit(main())
