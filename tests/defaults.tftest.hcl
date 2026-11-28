# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no features
# block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { Environment = "tst" }
}

# The Developer default: one attribute (the vnet) and you have a bastion.
run "developer_default" {
  command = apply

  variables {
    bastion_hosts = {
      "bas-dev" = {
        virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-001"
      }
    }
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-dev"].sku == "Developer"
    error_message = "The SKU should default to Developer."
  }

  assert {
    condition     = length(azurerm_bastion_host.this["bas-dev"].ip_configuration) == 0
    error_message = "A Developer bastion should carry no ip_configuration."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-dev"].copy_paste_enabled == true
    error_message = "copy_paste should default on."
  }
}

# A Standard host with features, scale units, zones, and the public IP passed as an input.
run "standard_full" {
  command = apply

  variables {
    bastion_hosts = {
      "bas-std" = {
        sku = "Standard"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        scale_units        = 4
        zones              = ["1", "2"]
        file_copy_enabled  = true
        tunneling_enabled  = true
        ip_connect_enabled = true
      }
    }
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-std"].scale_units == 4
    error_message = "scale_units should pass through on Standard."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-std"].file_copy_enabled == true && azurerm_bastion_host.this["bas-std"].tunneling_enabled == true
    error_message = "Standard features should pass through."
  }
}

# Premium without a public IP is the private-only shape and is allowed.
run "premium_private_only" {
  command = apply

  variables {
    bastion_hosts = {
      "bas-prem" = {
        sku = "Premium"
        ip_configuration = {
          subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
        }
        session_recording_enabled = true
      }
    }
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-prem"].session_recording_enabled == true
    error_message = "session_recording should pass through on Premium."
  }
}

# A Developer host without a vnet fails the plan.
run "rejects_developer_without_vnet" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-bad" = {}
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# A Basic host without a public IP fails the plan (only Premium supports private-only).
run "rejects_basic_without_public_ip" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-basic" = {
        sku = "Basic"
        ip_configuration = {
          subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
        }
      }
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# Standard-tier features on a Basic host fail the plan.
run "rejects_features_on_basic" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-basic" = {
        sku = "Basic"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        tunneling_enabled = true
      }
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# session recording outside Premium fails the plan.
run "rejects_session_recording_on_standard" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-std" = {
        sku = "Standard"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        session_recording_enabled = true
      }
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# virtual_network_id on a paid SKU trips the advisory check.
run "flags_vnet_on_paid_sku" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-std" = {
        sku                = "Standard"
        virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Network/virtualNetworks/vnet-t"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
      }
    }
  }

  expect_failures = [check.vnet_id_only_matters_for_developer]
}

# azurerm 5.15.0 only rejects a feature turned on below its SKU, and only more than 2 scale units
# below Standard; Azure takes zones on Basic. A Basic host with all three passes.
run "allows_false_features_scale_units_two_and_zones_on_basic" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-basic" = {
        sku = "Basic"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        scale_units               = 2
        zones                     = ["1", "2", "3"]
        file_copy_enabled         = false
        ip_connect_enabled        = false
        kerberos_enabled          = false
        shareable_link_enabled    = false
        tunneling_enabled         = false
        session_recording_enabled = false
      }
    }
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-basic"].tunneling_enabled == false && azurerm_bastion_host.this["bas-basic"].session_recording_enabled == false
    error_message = "Features set to false should pass through on Basic."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-basic"].scale_units == 2
    error_message = "scale_units = 2 should pass through on Basic."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-basic"].zones == toset(["1", "2", "3"])
    error_message = "zones should pass through on Basic."
  }
}

# More than 2 scale units below Standard fails the plan, as azurerm does at apply.
run "rejects_scale_units_above_two_on_basic" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-basic" = {
        sku = "Basic"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        scale_units = 3
      }
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# The shared Developer pool has no zones.
run "rejects_zones_on_developer" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-dev" = {
        virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-001"
        zones              = ["1"]
      }
    }
  }

  expect_failures = [azurerm_bastion_host.this]
}

# The timeouts block is new in 5.x: what the caller sets reaches the resource, the rest stay null.
run "timeouts_reach_bastion" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-dev" = {
        virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-001"
        timeouts           = { create = "45m", update = "40m" }
      }
      "bas-std" = {
        sku = "Standard"
        ip_configuration = {
          subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-t/subnets/AzureBastionSubnet"
          public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/publicIPAddresses/pip-bas"
        }
        timeouts = { read = "10m", delete = "50m" }
      }
    }
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-dev"].timeouts.create == "45m" && azurerm_bastion_host.this["bas-dev"].timeouts.update == "40m"
    error_message = "A host's create and update timeouts should reach the resource."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-dev"].timeouts.read == null && azurerm_bastion_host.this["bas-dev"].timeouts.delete == null
    error_message = "Timeouts the caller leaves out should stay unset, so the provider's defaults apply."
  }

  assert {
    condition     = azurerm_bastion_host.this["bas-std"].timeouts.read == "10m" && azurerm_bastion_host.this["bas-std"].timeouts.delete == "50m"
    error_message = "A host's read and delete timeouts should reach the resource."
  }
}

run "timeouts_unset_by_default" {
  command = plan

  variables {
    bastion_hosts = {
      "bas-dev" = {
        virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-001"
      }
    }
  }

  assert {
    condition = alltrue([
      azurerm_bastion_host.this["bas-dev"].timeouts.create == null,
      azurerm_bastion_host.this["bas-dev"].timeouts.read == null,
      azurerm_bastion_host.this["bas-dev"].timeouts.update == null,
      azurerm_bastion_host.this["bas-dev"].timeouts.delete == null,
    ])
    error_message = "No timeout should be set unless the caller sets one."
  }
}
