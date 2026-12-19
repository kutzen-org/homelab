variable "inventory_path" {
  description = "Path to the declarative homelab inventory YAML file"
  type        = string
  default     = "../inventory/homelab.example.yml"
}

variable "proxmox_endpoint" {
  description = "Proxmox API endpoint URL (optional if set via PROXMOX_VE_ENDPOINT env var)"
  type        = string
  default     = null
}

variable "proxmox_api_token" {
  description = "Proxmox API Token in format USER@REALM!TOKENID=UUID (optional if set via PROXMOX_VE_API_TOKEN env var)"
  type        = string
  default     = null
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Skip TLS certificate verification when connecting to the Proxmox API"
  type        = bool
  default     = false
}

variable "proxmox_ssh_username" {
  description = "SSH username for Proxmox node operations (e.g. snippet uploads)"
  type        = string
  default     = "root"
}

# --- OpenBao Secrets Management ---
variable "use_openbao" {
  description = "Whether to fetch secrets dynamically from OpenBao"
  type        = bool
  default     = true
}

variable "openbao_address" {
  description = "OpenBao instance URL (defaults to VAULT_ADDR env var if null)"
  type        = string
  default     = null
}

variable "openbao_mount" {
  description = "OpenBao KV-v2 engine mount path"
  type        = string
  default     = "kv"
}

variable "openbao_tailscale_path" {
  description = "Path within KV mount to the Tailscale secret object"
  type        = string
  default     = "homelab/tailscale"
}

variable "openbao_tailscale_key_field" {
  description = "Field key inside the secret object containing the reusable Tailscale auth key"
  type        = string
  default     = "auth_key"
}

# Fallback or manual override for Tailscale auth key
variable "tailscale_auth_key" {
  description = "Manual Tailscale pre-auth key override (used if use_openbao is false)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key file to install for the ansible user"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_public_key" {
  description = "Literal SSH public key string (optional override if key file path is not used)"
  type        = string
  default     = ""
}

variable "nodes" {
  description = "Optional override map of Proxmox nodes (defaults to nodes defined in var.inventory_path)"
  type = map(object({
    ip                 = string
    datastore_id       = optional(string, "local-lvm")
    snippets_datastore = optional(string, "local")
    template_vm_id     = optional(number, 9000)
    cores              = optional(number, 8)
    memory_gb          = optional(number, 32)
  }))
  default = null
}

variable "vms" {
  description = "Optional override map of virtual machines (defaults to workloads defined in var.inventory_path)"
  type = map(object({
    node_name          = string
    vm_id              = number
    template_vm_id     = optional(number, null)
    cores              = optional(number, 2)
    memory_mb          = optional(number, 2048)
    datastore_id       = optional(string, null)
    bridge             = optional(string, "vmbr0")
    vlan_id            = optional(number, null)
    ipv4_address       = optional(string, "dhcp")
    ipv4_gateway       = optional(string, null)
    tags               = optional(list(string), ["managed-by-tofu"])
    description        = optional(string, "Managed by OpenTofu")
    tailscale_ssh      = optional(bool, true)
    tailscale_operator = optional(string, "ansible")
    tailscale_tags     = optional(list(string), [])
  }))
  default = null
}
