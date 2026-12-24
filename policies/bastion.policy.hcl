# Shareable links stay off, as they do in this module unless you turn them on. In an HCP Terraform or
# Terraform Enterprise policy set this checks every azurerm_bastion_host in a plan, whichever module or
# resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_bastion_host" "shareable_link_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.shareable_link_enabled == false
    error_message = "Set shareable_link_enabled to false, so that nobody can reach a virtual machine's sign-in page through a link alone, without an Azure account. Ignore this if you share links on purpose, and give each one an expiry date."
  }
}
