variable "state_encryption_passphrase" {
  description = "Passphrase for OpenTofu native AES-GCM state and plan encryption (pass via TF_VAR_state_encryption_passphrase)"
  type        = string
  sensitive   = true
}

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
  description = "Skip TLS certificate verification when connecting to the Proxmox API (defaults to cluster.proxmox_insecure in var.inventory_path, or false)"
  type        = bool
  default     = null
}

variable "proxmox_ssh_username" {
  description = "SSH username for Proxmox node operations (e.g. snippet uploads)"
  type        = string
  default     = "root"
}

variable "proxmox_ssh_nodes" {
  description = "Optional map of Proxmox node name to SSH address overrides (defaults to nodes.<name>.ssh_address in var.inventory_path)"
  type        = map(string)
  default     = {}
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

variable "openbao_tailscale_oauth_id_field" {
  description = "Field key inside the OpenBao secret object containing the Tailscale OAuth client ID"
  type        = string
  default     = "oauth_client_id"
}

variable "openbao_tailscale_oauth_secret_field" {
  description = "Field key inside the OpenBao secret object containing the Tailscale OAuth client secret"
  type        = string
  default     = "oauth_client_secret"
}

# --- Tailscale OAuth & Per-VM Auth Keys ---
variable "tailscale_oauth_client_id" {
  description = "Tailscale OAuth client ID (used if use_openbao is false; or set TAILSCALE_OAUTH_CLIENT_ID env var)"
  type        = string
  default     = null
  sensitive   = true
}

variable "tailscale_oauth_client_secret" {
  description = "Tailscale OAuth client secret (used if use_openbao is false; or set TAILSCALE_OAUTH_CLIENT_SECRET env var)"
  type        = string
  default     = null
  sensitive   = true
}

variable "tailscale_tailnet" {
  description = "Tailscale tailnet name ('-' uses the tailnet associated with the OAuth credentials)"
  type        = string
  default     = "-"
}

variable "tailscale_enable_auth_keys" {
  description = "Whether to mint per-VM single-use Tailscale auth keys for Cloud-Init enrollment"
  type        = bool
  default     = true
}

variable "tailscale_auth_key_expiry" {
  description = "Lifetime in seconds for per-VM single-use Tailscale auth keys"
  type        = number
  default     = 3600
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
    node_name      = string
    vm_id          = number
    template_vm_id = optional(number, null)
    cores          = optional(number, 2)
    memory_mb      = optional(number, 2048)
    disk_size_gb   = optional(number, null)
    disk_interface = optional(string, "scsi0")
    data_disk = optional(object({
      datastore_id = string
      size_gb      = number
      interface    = optional(string, "scsi1")
      file_format  = optional(string, "qcow2")
    }), null)
    hostpci = optional(list(object({
      device = string
      id     = string
      pcie   = optional(bool, false)
      rombar = optional(bool, true)
      xvga   = optional(bool, false)
    })), [])
    datastore_id       = optional(string, null)
    bridge             = optional(string, "vmbr0")
    vlan_id            = optional(number, null)
    nic_firewall       = optional(bool, false)
    ipv4_address       = optional(string, "dhcp")
    ipv4_gateway       = optional(string, null)
    tags               = optional(list(string), ["managed-by-tofu"])
    description        = optional(string, "Managed by OpenTofu")
    on_boot            = optional(bool, true)
    tailscale_enabled  = optional(bool, true)
    tailscale_ssh      = optional(bool, true)
    tailscale_operator = optional(string, "ansible")
    tailscale_tags     = optional(list(string), [])
  }))
  default = null
}

variable "lxcs" {
  description = "Optional override map of LXC containers (defaults to type='lxc' workloads defined in var.inventory_path)"
  type = map(object({
    node_name                   = string
    vm_id                       = number
    cores                       = optional(number, 2)
    memory_mb                   = optional(number, 1024)
    swap_mb                     = optional(number, 512)
    disk_size_gb                = optional(number, 10)
    datastore_id                = optional(string, null)
    bridge                      = optional(string, "vmbr0")
    vlan_id                     = optional(number, null)
    nic_firewall                = optional(bool, true)
    ipv4_address                = string
    ipv4_gateway                = optional(string, null)
    dns_servers                 = optional(list(string), [])
    dns_domain                  = optional(string, null)
    template_file_id            = string
    template_url                = optional(string, null)
    template_checksum           = optional(string, null)
    template_checksum_algorithm = optional(string, null)
    os_type                     = optional(string, "debian")
    unprivileged                = optional(bool, true)
    nesting                     = optional(bool, false)
    keyctl                      = optional(bool, false)
    tags                        = optional(list(string), ["managed-by-tofu"])
    description                 = optional(string, "Managed by OpenTofu")
    on_boot                     = optional(bool, true)
  }))
  default = null
}
