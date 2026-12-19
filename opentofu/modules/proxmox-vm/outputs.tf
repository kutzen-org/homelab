output "id" {
  description = "Proxmox VM resource identifier"
  value       = proxmox_virtual_environment_vm.vm.id
}

output "vm_id" {
  description = "Proxmox VM ID"
  value       = proxmox_virtual_environment_vm.vm.vm_id
}

output "name" {
  description = "VM name"
  value       = proxmox_virtual_environment_vm.vm.name
}

output "node_name" {
  description = "Proxmox node hosting the VM"
  value       = proxmox_virtual_environment_vm.vm.node_name
}
