policytest {
  targets = ["bastion.policy.hcl"]
}

# What the module builds when only the required inputs are given. The module leaves the argument out, and
# the provider fills in false.
resource "azurerm_bastion_host" "module_defaults" {
  attrs = {
    shareable_link_enabled = false
  }
}

resource "azurerm_bastion_host" "shareable_link_on" {
  expect_failure = true
  attrs = {
    shareable_link_enabled = true
  }
}
