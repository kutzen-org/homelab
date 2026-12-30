terraform {
  required_version = ">= 1.8.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.73.0"
    }
  }
}

resource "proxmox_virtual_environment_file" "user_data" {
  node_name    = var.node_name
  datastore_id = var.snippets_datastore_id
  content_type = "snippets"

  source_raw {
    file_name = "${var.vm_name}-user-data.yaml"

    data = templatefile(
      "${path.module}/templates/debian-user-data.yaml.tftpl",
      {
        hostname           = var.vm_name
        ssh_public_key     = var.ssh_public_key
        tailscale_auth_key = var.tailscale_auth_key
        tailscale_ssh      = var.tailscale_ssh
        tailscale_operator = var.tailscale_operator
        tailscale_tags     = var.tailscale_tags
      }
    )
  }

  lifecycle {
    ignore_changes = [source_raw]

    precondition {
      condition     = trimspace(var.ssh_public_key) != ""
      error_message = "ssh_public_key must not be empty; set var.ssh_public_key or ensure var.ssh_public_key_path exists."
    }
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  name                = var.vm_name
  description         = var.description
  node_name           = var.node_name
  vm_id               = var.vm_id
  started             = var.started
  on_boot             = var.on_boot
  stop_on_destroy     = true
  reboot_after_update = false
  tags                = var.tags

  clone {
    vm_id        = var.template_vm_id
    full         = true
    datastore_id = var.datastore_id
  }

  cpu {
    cores = var.cores
    type  = var.cpu_type
  }

  memory {
    dedicated = var.memory_mb
  }

  dynamic "disk" {
    for_each = var.disk_size_gb != null ? [1] : []
    content {
      datastore_id = var.datastore_id
      interface    = var.disk_interface
      size         = var.disk_size_gb
      discard      = "on"
      iothread     = false
    }
  }

  dynamic "disk" {
    for_each = var.data_disk != null ? [var.data_disk] : []
    content {
      datastore_id = disk.value.datastore_id
      interface    = coalesce(disk.value.interface, "scsi1")
      size         = disk.value.size_gb
      file_format  = coalesce(disk.value.file_format, "qcow2")
      discard      = "on"
      iothread     = false
    }
  }

  dynamic "hostpci" {
    for_each = var.hostpci
    content {
      device = hostpci.value.device
      id     = hostpci.value.id
      pcie   = hostpci.value.pcie
      rombar = hostpci.value.rombar
      xvga   = hostpci.value.xvga
    }
  }

  agent {
    enabled = true
  }

  network_device {
    bridge   = var.bridge
    vlan_id  = var.vlan_id
    firewall = var.nic_firewall
  }

  initialization {
    datastore_id = var.datastore_id

    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = var.ipv4_gateway
      }
    }

    user_data_file_id = proxmox_virtual_environment_file.user_data.id
  }

  lifecycle {
    ignore_changes = [
      clone,
      hostpci,
      operating_system,
      serial_device,
      vga,
      disk[0].iothread,
      initialization[0].interface,
      initialization[0].upgrade,
    ]
  }
}
