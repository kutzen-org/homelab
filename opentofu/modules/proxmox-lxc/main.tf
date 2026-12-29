terraform {
  required_version = ">= 1.10.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.73.0"
    }
  }
}

resource "proxmox_virtual_environment_container" "lxc" {
  node_name     = var.node_name
  vm_id         = var.vm_id
  description   = var.description
  tags          = var.tags
  unprivileged  = var.unprivileged
  start_on_boot = var.on_boot
  started       = var.started

  cpu {
    cores = var.cores
  }

  memory {
    dedicated = var.memory_mb
    swap      = var.swap_mb
  }

  disk {
    datastore_id = var.datastore_id
    size         = var.disk_size_gb
  }

  operating_system {
    template_file_id = var.template_file_id
    type             = var.os_type
  }

  dynamic "features" {
    for_each = (var.nesting || var.keyctl) ? [1] : []
    content {
      nesting = var.nesting
      keyctl  = var.keyctl
    }
  }

  network_interface {
    name     = "eth0"
    bridge   = var.bridge
    vlan_id  = var.vlan_id
    firewall = var.nic_firewall
    enabled  = true
  }

  initialization {
    hostname = var.lxc_name

    dynamic "dns" {
      for_each = (length(var.dns_servers) > 0 || var.dns_domain != null) ? [1] : []
      content {
        servers = length(var.dns_servers) > 0 ? var.dns_servers : null
        domain  = var.dns_domain
      }
    }

    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = var.ipv4_gateway
      }
    }

    user_account {
      keys = [var.ssh_public_key]
    }
  }

  lifecycle {
    precondition {
      condition     = trimspace(var.ssh_public_key) != ""
      error_message = "ssh_public_key must not be empty; set var.ssh_public_key or ensure var.ssh_public_key_path exists."
    }
  }
}
