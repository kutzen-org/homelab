variable "node_name" {
  description = "Target Proxmox node name"
  type        = string
}

variable "lxc_name" {
  description = "LXC container hostname"
  type        = string
}

variable "vm_id" {
  description = "Unique Proxmox CTID"
  type        = number
}

variable "template_file_id" {
  description = "Proxmox template volume ID (e.g. local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst)"
  type        = string
}

variable "os_type" {
  description = "Proxmox container OS type"
  type        = string
  default     = "debian"
}

variable "unprivileged" {
  description = "Run container as an unprivileged LXC"
  type        = bool
  default     = true
}

variable "nesting" {
  description = "Enable LXC nesting feature (required by systemd sandboxing options in some Debian templates)"
  type        = bool
  default     = false
}

variable "keyctl" {
  description = "Enable LXC keyctl feature"
  type        = bool
  default     = false
}

variable "cores" {
  description = "Number of CPU cores allocated"
  type        = number
  default     = 2
}

variable "memory_mb" {
  description = "Dedicated RAM in MiB"
  type        = number
  default     = 1024
}

variable "swap_mb" {
  description = "Swap size in MiB"
  type        = number
  default     = 512
}

variable "disk_size_gb" {
  description = "Root filesystem size in GiB"
  type        = number
  default     = 10
}

variable "datastore_id" {
  description = "Storage datastore for the container rootfs"
  type        = string
  default     = "local-lvm"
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
  description = "Enable Proxmox VE firewall on the container primary NIC (firewall=1)"
  type        = bool
  default     = true
}

variable "ipv4_address" {
  description = "Static IPv4 address with CIDR (e.g. 10.0.20.151/24) or 'dhcp'"
  type        = string
}

variable "ipv4_gateway" {
  description = "Default IPv4 gateway (required if static IPv4 is used)"
  type        = string
  default     = null
}

variable "dns_servers" {
  description = "Explicit DNS server IP addresses for the container"
  type        = list(string)
  default     = []
}

variable "dns_domain" {
  description = "Optional DNS search domain"
  type        = string
  default     = null
}

variable "started" {
  description = "Whether to start the container after provisioning"
  type        = bool
  default     = true
}

variable "on_boot" {
  description = "Whether to start the container automatically when the Proxmox node boots"
  type        = bool
  default     = true
}

variable "tags" {
  description = "List of tags to assign in Proxmox UI"
  type        = list(string)
  default     = ["managed-by-tofu"]
}

variable "description" {
  description = "Description/notes for the container"
  type        = string
  default     = "Managed by OpenTofu"
}

variable "ssh_public_key" {
  description = "SSH public key content authorized for initial bootstrap (root password stays disabled)"
  type        = string
}
