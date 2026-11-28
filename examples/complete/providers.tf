provider "azurerm" {
  features {}

  storage_use_azuread = true
  use_oidc            = true

  # azurerm 5 registers no resource providers by default. Bastion hosts, virtual networks and public
  # IPs need Microsoft.Network; the resource group needs none.
  resource_providers_to_register = [
    "Microsoft.Network",
  ]
}
