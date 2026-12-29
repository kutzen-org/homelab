locals {
  cluster_firewall    = try(local.inventory.cluster.firewall, null)
  cluster_node_cidrs  = tolist([for _, n in local.nodes : "${n.ip}/32"])
  cluster_admin_cidrs = tolist([for c in try(local.cluster_firewall.admin_cidrs, []) : tostring(c)])
  cluster_mgmt_cidrs  = distinct(concat(local.cluster_admin_cidrs, local.cluster_node_cidrs))
  cluster_ts_udp_port = try(local.cluster_firewall.tailscale_udp_port, null)

  vm_firewalls = {
    for name, wl in try(local.inventory.workloads, {}) : name => {
      node_name     = tostring(wl.node)
      enabled       = tobool(try(wl.firewall.enabled, true))
      input_policy  = tostring(try(wl.firewall.input_policy, "DROP"))
      output_policy = tostring(try(wl.firewall.output_policy, "ACCEPT"))
      dhcp          = tobool(try(wl.firewall.dhcp, true))
      ipfilter      = tobool(try(wl.firewall.ipfilter, false))
      macfilter     = tobool(try(wl.firewall.macfilter, false))
      rules         = try(wl.firewall.rules, [])
    }
    if try(wl.type, "vm") == "vm" && try(wl.firewall, null) != null
  }

  lxc_firewalls = {
    for name, wl in try(local.inventory.workloads, {}) : name => {
      node_name     = tostring(wl.node)
      enabled       = tobool(try(wl.firewall.enabled, true))
      input_policy  = tostring(try(wl.firewall.input_policy, "DROP"))
      output_policy = tostring(try(wl.firewall.output_policy, "DROP"))
      dhcp          = tobool(try(wl.firewall.dhcp, false))
      ipfilter      = tobool(try(wl.firewall.ipfilter, true))
      macfilter     = tobool(try(wl.firewall.macfilter, true))
      rules         = try(wl.firewall.rules, [])
    }
    if try(wl.type, "vm") == "lxc" && try(wl.firewall, null) != null
  }
}

# Datacenter-level Proxmox VE firewall options.
# NOTE: Enabling this requires baseline cluster allow rules below so pve nodes,
# corosync quorum, SSH, and the Web UI cannot be locked out.
resource "proxmox_virtual_environment_cluster_firewall" "cluster" {
  count = local.cluster_firewall != null ? 1 : 0

  enabled        = tobool(try(local.cluster_firewall.enabled, false))
  ebtables       = true
  input_policy   = tostring(try(local.cluster_firewall.input_policy, "DROP"))
  output_policy  = tostring(try(local.cluster_firewall.output_policy, "ACCEPT"))
  forward_policy = tostring(try(local.cluster_firewall.forward_policy, "ACCEPT"))

  depends_on = [proxmox_virtual_environment_firewall_rules.cluster]
}

resource "proxmox_virtual_environment_firewall_rules" "cluster" {
  count = local.cluster_firewall != null ? 1 : 0

  # Corosync cluster quorum between Proxmox nodes
  dynamic "rule" {
    for_each = local.cluster_node_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "udp"
      source  = rule.value
      dport   = "5405:5412"
      comment = "Cluster corosync quorum"
      enabled = true
    }
  }

  # Proxmox Web UI / API (8006/tcp) from admin CIDRs and cluster nodes
  dynamic "rule" {
    for_each = local.cluster_mgmt_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "tcp"
      source  = rule.value
      dport   = "8006"
      comment = "Proxmox Web UI and API"
      enabled = true
    }
  }

  # SSH (22/tcp) from admin CIDRs and cluster nodes
  dynamic "rule" {
    for_each = local.cluster_mgmt_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "tcp"
      source  = rule.value
      dport   = "22"
      comment = "Proxmox node SSH"
      enabled = true
    }
  }

  # Live VM/CT migration between cluster nodes
  dynamic "rule" {
    for_each = local.cluster_node_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "tcp"
      source  = rule.value
      dport   = "60000:60050"
      comment = "Cluster live migration"
      enabled = true
    }
  }

  # VNC console proxy between cluster nodes
  dynamic "rule" {
    for_each = local.cluster_node_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "tcp"
      source  = rule.value
      dport   = "5900:5999"
      comment = "Cluster VNC console"
      enabled = true
    }
  }

  # SPICE proxy between cluster nodes
  dynamic "rule" {
    for_each = local.cluster_node_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "tcp"
      source  = rule.value
      dport   = "3128"
      comment = "Cluster SPICE proxy"
      enabled = true
    }
  }

  # Tailscale direct WireGuard UDP transport
  dynamic "rule" {
    for_each = local.cluster_ts_udp_port != null ? [local.cluster_ts_udp_port] : []
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "udp"
      source  = "0.0.0.0/0"
      dport   = tostring(rule.value)
      comment = "Tailscale direct WireGuard"
      enabled = true
    }
  }

  # ICMP diagnostics from admin CIDRs and cluster nodes
  dynamic "rule" {
    for_each = local.cluster_mgmt_cidrs
    content {
      type    = "in"
      action  = "ACCEPT"
      proto   = "icmp"
      source  = rule.value
      comment = "Cluster and admin ICMP"
      enabled = true
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "vm" {
  for_each = local.vm_firewalls

  node_name     = each.value.node_name
  vm_id         = module.vms[each.key].vm_id
  enabled       = each.value.enabled
  input_policy  = each.value.input_policy
  output_policy = each.value.output_policy
  dhcp          = each.value.dhcp
  ipfilter      = each.value.ipfilter
  macfilter     = each.value.macfilter
  ndp           = false
  radv          = false
  log_level_in  = "warning"
  log_level_out = "warning"

  depends_on = [proxmox_virtual_environment_firewall_rules.vm]
}

resource "proxmox_virtual_environment_firewall_rules" "vm" {
  for_each = {
    for k, v in local.vm_firewalls : k => v
    if length(v.rules) > 0
  }

  node_name = each.value.node_name
  vm_id     = module.vms[each.key].vm_id

  dynamic "rule" {
    for_each = each.value.rules
    content {
      type    = tostring(rule.value.type)
      action  = tostring(rule.value.action)
      proto   = try(rule.value.proto, null) != null ? tostring(rule.value.proto) : null
      source  = try(rule.value.source, null) != null ? tostring(rule.value.source) : null
      dest    = try(rule.value.dest, null) != null ? tostring(rule.value.dest) : null
      sport   = try(rule.value.sport, null) != null ? tostring(rule.value.sport) : null
      dport   = try(rule.value.dport, null) != null ? tostring(rule.value.dport) : null
      comment = try(rule.value.comment, null) != null ? tostring(rule.value.comment) : null
      enabled = tobool(try(rule.value.enabled, true))
      log     = try(rule.value.log, null) != null ? tostring(rule.value.log) : null
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "lxc" {
  for_each = local.lxc_firewalls

  node_name     = each.value.node_name
  container_id  = module.lxcs[each.key].vm_id
  enabled       = each.value.enabled
  input_policy  = each.value.input_policy
  output_policy = each.value.output_policy
  dhcp          = each.value.dhcp
  ipfilter      = each.value.ipfilter
  macfilter     = each.value.macfilter
  ndp           = false
  radv          = false
  log_level_in  = "warning"
  log_level_out = "warning"

  depends_on = [proxmox_virtual_environment_firewall_rules.lxc]
}

resource "proxmox_virtual_environment_firewall_rules" "lxc" {
  for_each = {
    for k, v in local.lxc_firewalls : k => v
    if length(v.rules) > 0
  }

  node_name    = each.value.node_name
  container_id = module.lxcs[each.key].vm_id

  dynamic "rule" {
    for_each = each.value.rules
    content {
      type    = tostring(rule.value.type)
      action  = tostring(rule.value.action)
      proto   = try(rule.value.proto, null) != null ? tostring(rule.value.proto) : null
      source  = try(rule.value.source, null) != null ? tostring(rule.value.source) : null
      dest    = try(rule.value.dest, null) != null ? tostring(rule.value.dest) : null
      sport   = try(rule.value.sport, null) != null ? tostring(rule.value.sport) : null
      dport   = try(rule.value.dport, null) != null ? tostring(rule.value.dport) : null
      comment = try(rule.value.comment, null) != null ? tostring(rule.value.comment) : null
      enabled = tobool(try(rule.value.enabled, true))
      log     = try(rule.value.log, null) != null ? tostring(rule.value.log) : null
    }
  }
}
