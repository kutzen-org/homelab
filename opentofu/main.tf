terraform {
  required_version = ">= 1.8.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.73.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = ">= 3.25.0"
    }
  }
}

# OpenBao provider (API-compatible with Vault)
provider "vault" {
  address = var.openbao_address
  # Authentication token picked up via VAULT_TOKEN / BAO_TOKEN environment variable
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure

  ssh {
    agent    = true
    username = var.proxmox_ssh_username
  }
}

# Fetch single Tailscale pre-auth key from OpenBao
data "vault_kv_secret_v2" "tailscale" {
  count = var.use_openbao ? 1 : 0
  mount = var.openbao_mount
  name  = var.openbao_tailscale_path
}

locals {
  inventory = yamldecode(file(var.inventory_path))

  inventory_nodes = {
    for name, node in try(local.inventory.nodes, {}) : name => {
      ip                 = tostring(node.ip)
      datastore_id       = tostring(try(node.datastores.vm_disks, "local-lvm"))
      snippets_datastore = tostring(try(node.datastores.snippets, "local"))
      template_vm_id     = tonumber(try(node.template_vm_id, 9000))
      cores              = tonumber(try(node.cores, 8))
      memory_gb          = tonumber(try(node.memory_gb, 32))
    }
  }

  inventory_vms = {
    for name, wl in try(local.inventory.workloads, {}) : name => {
      node_name          = tostring(wl.node)
      vm_id              = tonumber(wl.vmid)
      template_vm_id     = try(wl.template_vmid, null) != null ? tonumber(wl.template_vmid) : null
      cores              = tonumber(try(wl.cores, 2))
      memory_mb          = tonumber(try(wl.memory_mb, 2048))
      datastore_id       = try(wl.datastore_id, null) != null ? tostring(wl.datastore_id) : null
      bridge             = tostring(try(wl.bridge, "vmbr0"))
      vlan_id            = try(wl.vlan_id, null) != null ? tonumber(wl.vlan_id) : null
      ipv4_address       = tostring(try(wl.ip, "dhcp"))
      ipv4_gateway       = try(wl.gateway, null) != null ? tostring(wl.gateway) : null
      tags               = [for t in try(wl.tags, ["managed-by-tofu"]) : tostring(t)]
      description        = tostring(try(wl.description, "Managed by OpenTofu"))
      tailscale_ssh      = tobool(try(wl.tailscale.ssh, true))
      tailscale_operator = tostring(try(wl.tailscale.operator, "ansible"))
      tailscale_tags     = [for t in try(wl.tailscale.tags, []) : tostring(t)]
    }
    if try(wl.type, "vm") == "vm"
  }

  nodes = var.nodes != null ? var.nodes : local.inventory_nodes
  vms   = var.vms != null ? var.vms : local.inventory_vms

  ssh_public_key = var.ssh_public_key != "" ? trimspace(var.ssh_public_key) : (fileexists(pathexpand(var.ssh_public_key_path)) ? trimspace(file(pathexpand(var.ssh_public_key_path))) : "")

  # Resolve Tailscale single auth key: OpenBao secret -> fallback to var.tailscale_auth_key
  tailscale_secret_data = var.use_openbao && length(data.vault_kv_secret_v2.tailscale) > 0 ? {
    for k, v in data.vault_kv_secret_v2.tailscale[0].data : trimspace(k) => v
  } : {}
  tailscale_auth_key = var.use_openbao && length(local.tailscale_secret_data) > 0 ? try(
    local.tailscale_secret_data[var.openbao_tailscale_key_field],
    local.tailscale_secret_data["auth_key"],
    values(local.tailscale_secret_data)[0],
    ""
  ) : var.tailscale_auth_key
}

module "vms" {
  for_each = local.vms
  source   = "./modules/proxmox-vm"

  vm_name               = each.key
  node_name             = each.value.node_name
  vm_id                 = each.value.vm_id
  template_vm_id        = each.value.template_vm_id != null ? each.value.template_vm_id : lookup(local.nodes[each.value.node_name], "template_vm_id", 9000)
  cores                 = each.value.cores != null ? each.value.cores : 2
  memory_mb             = each.value.memory_mb != null ? each.value.memory_mb : 2048
  datastore_id          = each.value.datastore_id != null ? each.value.datastore_id : lookup(local.nodes[each.value.node_name], "datastore_id", "local-lvm")
  snippets_datastore_id = lookup(local.nodes[each.value.node_name], "snippets_datastore", "local")
  bridge                = each.value.bridge != null ? each.value.bridge : "vmbr0"
  vlan_id               = each.value.vlan_id
  ipv4_address          = each.value.ipv4_address != null ? each.value.ipv4_address : "dhcp"
  ipv4_gateway          = each.value.ipv4_gateway
  tags                  = each.value.tags != null ? each.value.tags : ["managed-by-tofu"]
  description           = each.value.description != null ? each.value.description : "Managed by OpenTofu"

  ssh_public_key     = local.ssh_public_key
  tailscale_auth_key = local.tailscale_auth_key
  tailscale_ssh      = each.value.tailscale_ssh != null ? each.value.tailscale_ssh : true
  tailscale_operator = each.value.tailscale_operator != null ? each.value.tailscale_operator : "ansible"
  tailscale_tags     = each.value.tailscale_tags != null ? each.value.tailscale_tags : []
}
