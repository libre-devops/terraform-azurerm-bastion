locals {
  rg      = provider::azurerm::parse_resource_id(var.resource_group_id)
  rg_name = local.rg.resource_group_name

  # Which per-SKU capabilities each host may use; preconditions assert against these so a mismatch
  # fails the plan with a real message instead of an API error.
  standard_plus = { for k, b in var.bastion_hosts : k => contains(["Standard", "Premium"], b.sku) }
}

# Bastion hosts. Developer (the default) attaches straight to a virtual network: no
# AzureBastionSubnet, no public IP, no scale units, free. The paid SKUs take an ip_configuration
# whose public_ip_address_id comes from the public-ip module (this module never creates public IPs).
# Every argument and block of azurerm_bastion_host is exposed. Timeouts are null unless the caller
# sets them, so the provider's own defaults apply.
resource "azurerm_bastion_host" "this" {
  for_each = var.bastion_hosts

  resource_group_name = local.rg_name
  location            = var.location
  tags                = merge(var.tags, coalesce(each.value.tags, {}))
  name                = each.key

  sku                = each.value.sku
  virtual_network_id = each.value.sku == "Developer" ? each.value.virtual_network_id : null
  scale_units        = each.value.scale_units
  zones              = each.value.zones

  copy_paste_enabled        = each.value.copy_paste_enabled
  file_copy_enabled         = each.value.file_copy_enabled
  ip_connect_enabled        = each.value.ip_connect_enabled
  kerberos_enabled          = each.value.kerberos_enabled
  shareable_link_enabled    = each.value.shareable_link_enabled
  tunneling_enabled         = each.value.tunneling_enabled
  session_recording_enabled = each.value.session_recording_enabled

  dynamic "ip_configuration" {
    for_each = each.value.sku != "Developer" && each.value.ip_configuration != null ? [each.value.ip_configuration] : []
    content {
      name                 = ip_configuration.value.name
      subnet_id            = ip_configuration.value.subnet_id
      public_ip_address_id = ip_configuration.value.public_ip_address_id
    }
  }

  timeouts {
    create = each.value.timeouts.create
    read   = each.value.timeouts.read
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }

  lifecycle {
    precondition {
      condition     = each.value.sku != "Developer" || each.value.virtual_network_id != null
      error_message = "Bastion \"${each.key}\": the Developer SKU attaches to a virtual network; set virtual_network_id."
    }
    precondition {
      condition     = each.value.sku == "Developer" || each.value.ip_configuration != null
      error_message = "Bastion \"${each.key}\": the ${each.value.sku} SKU needs ip_configuration (an AzureBastionSubnet of /26 or larger, plus a public_ip_address_id from the public-ip module${each.value.sku == "Premium" ? ", or omit the public IP for a private-only bastion" : ""})."
    }
    precondition {
      condition     = contains(["Premium", "Developer"], each.value.sku) || try(each.value.ip_configuration.public_ip_address_id, null) != null
      error_message = "Bastion \"${each.key}\": public_ip_address_id is required for the ${each.value.sku} SKU (only Premium supports private-only)."
    }
    # As azurerm 5.15.0 checks: Basic and Developer always run 2 scale units, so only more needs
    # Standard or Premium.
    precondition {
      condition     = coalesce(each.value.scale_units, 2) <= 2 || local.standard_plus[each.key]
      error_message = "Bastion \"${each.key}\": scale_units above 2 needs the Standard or Premium SKU (Basic and Developer always run 2)."
    }
    # As azurerm 5.15.0 checks: only turning a feature on needs Standard or Premium; false is allowed
    # on every SKU.
    precondition {
      condition = local.standard_plus[each.key] || !anytrue([
        coalesce(each.value.file_copy_enabled, false),
        coalesce(each.value.ip_connect_enabled, false),
        coalesce(each.value.kerberos_enabled, false),
        coalesce(each.value.shareable_link_enabled, false),
        coalesce(each.value.tunneling_enabled, false),
      ])
      error_message = "Bastion \"${each.key}\": file_copy, ip_connect, kerberos, shareable_link, and tunneling need the Standard or Premium SKU to be enabled."
    }
    precondition {
      condition     = !coalesce(each.value.session_recording_enabled, false) || each.value.sku == "Premium"
      error_message = "Bastion \"${each.key}\": session_recording_enabled needs the Premium SKU to be enabled."
    }
    # Azure supports zones on Basic, Standard and Premium, not on the shared Developer pool.
    precondition {
      condition     = length(coalesce(each.value.zones, [])) == 0 || each.value.sku != "Developer"
      error_message = "Bastion \"${each.key}\": zones need the Basic, Standard, or Premium SKU (the Developer SKU has none)."
    }
  }
}
