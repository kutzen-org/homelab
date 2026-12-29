output "id" {
  description = "Proxmox container resource ID"
  value       = proxmox_virtual_environment_container.lxc.id
}

output "vm_id" {
  description = "Proxmox CTID"
  value       = proxmox_virtual_environment_container.lxc.vm_id
}

output "node_name" {
  description = "Proxmox node hosting this container"
  value       = proxmox_virtual_environment_container.lxc.node_name
}

output "lxc_name" {
  description = "Container hostname"
  value       = var.lxc_name
}
