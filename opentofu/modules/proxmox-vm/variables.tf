variable "node_name" {
  description = "Target Proxmox node name (e.g. node-01, node-02, node-03)"
  type        = string
}

variable "vm_name" {
  description = "Virtual Machine hostname/name"
  type        = string
}

variable "vm_id" {
  description = "Unique Proxmox VM ID (e.g. 100-999)"
  type        = number
}

variable "template_vm_id" {
  description = "VM ID of the source Cloud-Init template to clone"
  type        = number
  default     = 9000
}

variable "cores" {
  description = "Number of CPU cores allocated"
  type        = number
  default     = 2
}

variable "cpu_type" {
  description = "CPU emulation type"
  type        = string
  default     = "host"
}

variable "memory_mb" {
  description = "Dedicated RAM in Megabytes"
  type        = number
  default     = 2048
}

variable "disk_size_gb" {
  description = "Optional root OS disk size in GB (resizes the cloned template disk when set)"
  type        = number
  default     = null
}

variable "disk_interface" {
  description = "Proxmox disk interface for the root OS disk (must match template disk interface)"
  type        = string
  default     = "scsi0"
}

variable "data_disk" {
  description = "Optional secondary Proxmox virtual disk to attach (e.g. bulk media datastore)"
  type = object({
    datastore_id = string
    size_gb      = number
    interface    = optional(string, "scsi1")
    file_format  = optional(string, "qcow2")
  })
  default = null
}

variable "hostpci" {
  description = "Optional list of host PCI devices to pass through to the VM"
  type = list(object({
    device = string
    id     = string
    pcie   = optional(bool, false)
    rombar = optional(bool, true)
    xvga   = optional(bool, false)
  }))
  default = []
}

variable "started" {
  description = "Whether to start the VM after provisioning"
  type        = bool
  default     = true
}

variable "on_boot" {
  description = "Whether to start the VM automatically when the Proxmox node boots"
  type        = bool
  default     = true
}

variable "tags" {
  description = "List of tags to assign in Proxmox UI"
  type        = list(string)
  default     = ["managed-by-tofu"]
}

variable "description" {
  description = "Description/notes for the VM"
  type        = string
  default     = "Managed by OpenTofu"
}

variable "bridge" {
  description = "Proxmox network bridge interface"
  type        = string
  default     = "vmbr0"
}

variable "vlan_id" {
  description = "Optional 802.1Q VLAN tag"
  type        = number
  default     = null
}

variable "nic_firewall" {
  description = "Enable Proxmox VE firewall on the VM primary NIC (firewall=1)"
  type        = bool
  default     = false
}

variable "datastore_id" {
  description = "Storage datastore for VM disks and initialization"
  type        = string
  default     = "local-lvm"
}

variable "snippets_datastore_id" {
  description = "Storage datastore for Cloud-Init snippets"
  type        = string
  default     = "local"
}

variable "ipv4_address" {
  description = "Static IPv4 address with CIDR (e.g. 10.0.20.50/24) or 'dhcp'"
  type        = string
  default     = "dhcp"
}

variable "ipv4_gateway" {
  description = "Default IPv4 gateway (required if static IPv4 is used)"
  type        = string
  default     = null
}

variable "ssh_public_key" {
  description = "SSH public key content authorized for the ansible user"
  type        = string
}

variable "tailscale_auth_key" {
  description = "Tailscale pre-auth key for auto-joining the tailnet (optional)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "tailscale_ssh" {
  description = "Enable Tailscale SSH on the node"
  type        = bool
  default     = true
}

variable "tailscale_operator" {
  description = "User permitted to operate the tailscale daemon without sudo"
  type        = string
  default     = "ansible"
}

variable "tailscale_tags" {
  description = "List of Tailscale ACL tags to advertise (e.g. ['tag:homelab', 'tag:server'])"
  type        = list(string)
  default     = []
}
