terraform {
  required_version = ">= 1.10.0"
  backend "s3" {}
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.73.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = ">= 5.0.0"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = ">= 0.17.0"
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
  insecure  = local.proxmox_insecure

  ssh {
    agent    = true
    username = var.proxmox_ssh_username

    dynamic "node" {
      for_each = local.proxmox_ssh_nodes
      content {
        name    = node.key
        address = node.value
      }
    }
  }
}

# Fetch Tailscale OAuth client credentials ephemerally from OpenBao (never persisted to state)
ephemeral "vault_kv_secret_v2" "tailscale_oauth" {
  count = var.use_openbao ? 1 : 0
  mount = var.openbao_mount
  name  = var.openbao_tailscale_path
}

provider "tailscale" {
  oauth_client_id = var.use_openbao && length(ephemeral.vault_kv_secret_v2.tailscale_oauth) > 0 ? trimspace(
    try(
      { for k, v in ephemeral.vault_kv_secret_v2.tailscale_oauth[0].data : trimspace(k) => v }[var.openbao_tailscale_oauth_id_field],
      ""
    )
  ) : var.tailscale_oauth_client_id

  oauth_client_secret = var.use_openbao && length(ephemeral.vault_kv_secret_v2.tailscale_oauth) > 0 ? trimspace(
    try(
      { for k, v in ephemeral.vault_kv_secret_v2.tailscale_oauth[0].data : trimspace(k) => v }[var.openbao_tailscale_oauth_secret_field],
      ""
    )
  ) : var.tailscale_oauth_client_secret

  tailnet = var.tailscale_tailnet
}

locals {
  inventory = yamldecode(file(var.inventory_path))

  proxmox_insecure = var.proxmox_insecure != null ? var.proxmox_insecure : tobool(try(local.inventory.cluster.proxmox_insecure, false))
  proxmox_ssh_nodes = length(var.proxmox_ssh_nodes) > 0 ? var.proxmox_ssh_nodes : {
    for name, node in try(local.inventory.nodes, {}) : name => tostring(node.ssh_address)
    if try(node.ssh_address, null) != null && try(tostring(node.ssh_address), "") != ""
  }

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

  empty_hostpci = slice(tolist([{
    device = ""
    id     = ""
    pcie   = false
    rombar = true
    xvga   = false
  }]), 0, 0)

  inventory_vms = {
    for name, wl in try(local.inventory.workloads, {}) : name => {
      node_name      = tostring(wl.node)
      vm_id          = tonumber(wl.vmid)
      template_vm_id = try(wl.template_vmid, null) != null ? tonumber(wl.template_vmid) : tonumber(null)
      cores          = tonumber(try(wl.cores, 2))
      memory_mb      = tonumber(try(wl.memory_mb, 2048))
      disk_size_gb   = try(wl.disk_size_gb, null) != null ? tonumber(wl.disk_size_gb) : tonumber(null)
      disk_interface = tostring(try(wl.disk_interface, "scsi0"))
      data_disk = try(wl.data_disk, null) != null ? {
        datastore_id = tostring(wl.data_disk.datastore_id)
        size_gb      = tonumber(wl.data_disk.size_gb)
        interface    = tostring(try(wl.data_disk.interface, "scsi1"))
        file_format  = tostring(try(wl.data_disk.file_format, "qcow2"))
        } : {
        datastore_id = tostring(null)
        size_gb      = tonumber(null)
        interface    = tostring(null)
        file_format  = tostring(null)
      }
      hostpci = length(try(wl.hostpci, null) != null ? wl.hostpci : []) > 0 ? tolist([
        for pci in wl.hostpci : {
          device = tostring(pci.device)
          id     = tostring(pci.id)
          pcie   = tobool(try(pci.pcie, false))
          rombar = tobool(try(pci.rombar, true))
          xvga   = tobool(try(pci.xvga, false))
        }
      ]) : local.empty_hostpci
      datastore_id       = try(wl.datastore_id, null) != null ? tostring(wl.datastore_id) : tostring(null)
      bridge             = tostring(try(wl.bridge, "vmbr0"))
      vlan_id            = try(wl.vlan_id, null) != null ? tonumber(wl.vlan_id) : tonumber(null)
      nic_firewall       = tobool(try(wl.firewall.nic_firewall, false))
      ipv4_address       = tostring(try(wl.ip, "dhcp"))
      ipv4_gateway       = try(wl.gateway, null) != null ? tostring(wl.gateway) : tostring(null)
      tags               = compact([for t in try(wl.tags, ["managed-by-tofu"]) : tostring(t)])
      description        = tostring(try(wl.description, "Managed by OpenTofu"))
      on_boot            = tobool(try(wl.on_boot, true))
      tailscale_enabled  = tobool(try(wl.tailscale.enabled, true))
      tailscale_ssh      = tobool(try(wl.tailscale.ssh, true))
      tailscale_operator = tostring(try(wl.tailscale.operator, "ansible"))
      tailscale_tags     = compact([for t in try(wl.tailscale.tags, []) : tostring(t)])
    }
    if try(wl.type, "vm") == "vm"
  }

  inventory_lxcs = {
    for name, wl in try(local.inventory.workloads, {}) : name => {
      node_name                   = tostring(wl.node)
      vm_id                       = tonumber(wl.vmid)
      cores                       = tonumber(try(wl.cores, 2))
      memory_mb                   = tonumber(try(wl.memory_mb, 1024))
      swap_mb                     = tonumber(try(wl.swap_mb, 512))
      disk_size_gb                = tonumber(try(wl.disk_size_gb, 10))
      datastore_id                = try(wl.datastore_id, null) != null ? tostring(wl.datastore_id) : tostring(null)
      bridge                      = tostring(try(wl.bridge, "vmbr0"))
      vlan_id                     = try(wl.vlan_id, null) != null ? tonumber(wl.vlan_id) : tonumber(null)
      nic_firewall                = tobool(try(wl.firewall.nic_firewall, true))
      ipv4_address                = tostring(wl.ip)
      ipv4_gateway                = try(wl.gateway, null) != null ? tostring(wl.gateway) : tostring(null)
      dns_servers                 = compact([for s in try(wl.dns_servers, []) : tostring(s)])
      dns_domain                  = try(wl.dns_domain, null) != null ? tostring(wl.dns_domain) : tostring(null)
      template_file_id            = tostring(wl.template_file_id)
      template_url                = try(wl.template_url, null) != null ? tostring(wl.template_url) : tostring(null)
      template_checksum           = try(wl.template_checksum, null) != null ? tostring(wl.template_checksum) : tostring(null)
      template_checksum_algorithm = try(wl.template_checksum_algorithm, null) != null ? tostring(wl.template_checksum_algorithm) : tostring(null)
      os_type                     = tostring(try(wl.os_type, "debian"))
      unprivileged                = tobool(try(wl.unprivileged, true))
      nesting                     = tobool(try(wl.nesting, false))
      keyctl                      = tobool(try(wl.keyctl, false))
      tags                        = compact([for t in try(wl.tags, ["managed-by-tofu"]) : tostring(t)])
      description                 = tostring(try(wl.description, "Managed by OpenTofu"))
      on_boot                     = tobool(try(wl.on_boot, true))
    }
    if try(wl.type, "vm") == "lxc"
  }

  nodes = var.nodes != null ? var.nodes : local.inventory_nodes
  vms   = var.vms != null ? var.vms : tomap(local.inventory_vms)
  lxcs  = var.lxcs != null ? var.lxcs : tomap(local.inventory_lxcs)

  lxc_template_downloads = {
    for pair in distinct([
      for _, lxc in local.lxcs : {
        key                = "${lxc.node_name}/${lxc.template_file_id}"
        node_name          = lxc.node_name
        template_file_id   = lxc.template_file_id
        url                = lxc.template_url
        checksum           = lxc.template_checksum
        checksum_algorithm = lxc.template_checksum_algorithm
      }
      if lxc.template_url != null
    ]) : pair.key => pair
  }

  ssh_public_key = var.ssh_public_key != "" ? trimspace(var.ssh_public_key) : (fileexists(pathexpand(var.ssh_public_key_path)) ? trimspace(file(pathexpand(var.ssh_public_key_path))) : "")
}

resource "tailscale_tailnet_key" "vm" {
  for_each = var.tailscale_enable_auth_keys ? {
    for k, v in local.vms : k => v
    if try(v.tailscale_enabled, true)
  } : {}

  description   = "homelab-${each.key}"
  reusable      = false
  ephemeral     = false
  preauthorized = true
  expiry        = var.tailscale_auth_key_expiry
  tags          = length(each.value.tailscale_tags) > 0 ? each.value.tailscale_tags : ["tag:homelab"]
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
  disk_size_gb          = each.value.disk_size_gb
  disk_interface        = each.value.disk_interface != null ? each.value.disk_interface : "scsi0"
  data_disk             = try(each.value.data_disk.datastore_id, null) != null ? each.value.data_disk : null
  hostpci               = each.value.hostpci != null ? each.value.hostpci : []
  datastore_id          = each.value.datastore_id != null ? each.value.datastore_id : lookup(local.nodes[each.value.node_name], "datastore_id", "local-lvm")
  snippets_datastore_id = lookup(local.nodes[each.value.node_name], "snippets_datastore", "local")
  bridge                = each.value.bridge != null ? each.value.bridge : "vmbr0"
  vlan_id               = each.value.vlan_id
  nic_firewall          = each.value.nic_firewall != null ? each.value.nic_firewall : false
  ipv4_address          = each.value.ipv4_address != null ? each.value.ipv4_address : "dhcp"
  ipv4_gateway          = each.value.ipv4_gateway
  tags                  = each.value.tags != null ? each.value.tags : ["managed-by-tofu"]
  description           = each.value.description != null ? each.value.description : "Managed by OpenTofu"
  on_boot               = each.value.on_boot != null ? each.value.on_boot : true

  ssh_public_key     = local.ssh_public_key
  tailscale_auth_key = try(tailscale_tailnet_key.vm[each.key].key, "")
  tailscale_ssh      = each.value.tailscale_ssh != null ? each.value.tailscale_ssh : true
  tailscale_operator = each.value.tailscale_operator != null ? each.value.tailscale_operator : "ansible"
  tailscale_tags     = each.value.tailscale_tags != null ? each.value.tailscale_tags : []
}

resource "proxmox_download_file" "lxc_template" {
  for_each = local.lxc_template_downloads

  content_type       = "vztmpl"
  datastore_id       = split(":", each.value.template_file_id)[0]
  file_name          = basename(split(":", each.value.template_file_id)[1])
  node_name          = each.value.node_name
  url                = each.value.url
  checksum           = each.value.checksum
  checksum_algorithm = each.value.checksum_algorithm
}

module "lxcs" {
  for_each = local.lxcs
  source   = "./modules/proxmox-lxc"

  lxc_name         = each.key
  node_name        = each.value.node_name
  vm_id            = each.value.vm_id
  cores            = each.value.cores != null ? each.value.cores : 2
  memory_mb        = each.value.memory_mb != null ? each.value.memory_mb : 1024
  swap_mb          = each.value.swap_mb != null ? each.value.swap_mb : 512
  disk_size_gb     = each.value.disk_size_gb != null ? each.value.disk_size_gb : 10
  datastore_id     = each.value.datastore_id != null ? each.value.datastore_id : lookup(local.nodes[each.value.node_name], "datastore_id", "local-lvm")
  bridge           = each.value.bridge != null ? each.value.bridge : "vmbr0"
  vlan_id          = each.value.vlan_id
  nic_firewall     = each.value.nic_firewall != null ? each.value.nic_firewall : true
  ipv4_address     = each.value.ipv4_address
  ipv4_gateway     = each.value.ipv4_gateway
  dns_servers      = each.value.dns_servers != null ? each.value.dns_servers : []
  dns_domain       = each.value.dns_domain
  template_file_id = each.value.template_url != null ? proxmox_download_file.lxc_template["${each.value.node_name}/${each.value.template_file_id}"].id : each.value.template_file_id
  os_type          = each.value.os_type != null ? each.value.os_type : "debian"
  unprivileged     = each.value.unprivileged != null ? each.value.unprivileged : true
  nesting          = each.value.nesting != null ? each.value.nesting : false
  keyctl           = each.value.keyctl != null ? each.value.keyctl : false
  tags             = each.value.tags != null ? each.value.tags : ["managed-by-tofu"]
  description      = each.value.description != null ? each.value.description : "Managed by OpenTofu"
  on_boot          = each.value.on_boot != null ? each.value.on_boot : true
  ssh_public_key   = local.ssh_public_key
}
