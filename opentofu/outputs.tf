output "cluster_nodes" {
  description = "Configured Proxmox cluster nodes"
  value       = keys(local.nodes)
}

output "provisioned_vms" {
  description = "Map of provisioned VMs with ID and assigned node"
  value = {
    for k, v in module.vms : k => {
      id        = v.id
      vm_id     = v.vm_id
      node_name = v.node_name
    }
  }
}
