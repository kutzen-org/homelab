#!/usr/bin/env python3
"""
Validates a homelab inventory YAML file against inventory/schema.json.
Can be executed directly or with Pixi python:
  python3 inventory/validate.py
  python3 inventory/validate.py ../homelab-config/homelab.yml
"""
import argparse
import sys
from pathlib import Path
import yaml
import jsonschema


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
        print(f"Inventory validation successful: {inventory_path} strictly conforms to schema.json.")
        return 0
    except jsonschema.ValidationError as err:
        print(f"Schema Validation Error at path {list(err.path)}: {err.message}", file=sys.stderr)
        return 2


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
