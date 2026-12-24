<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Bastion

Bastion hosts that default to the free Developer SKU (one attribute and you can connect), scaling to
Basic, Standard, and Premium when you need them.

[![CI](https://github.com/libre-devops/terraform-azurerm-bastion/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-bastion/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-bastion?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-bastion/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-bastion)](./LICENSE)

---

## Overview

Bastion hosts keyed by name. The default SKU is **Developer**: the lightweight shared-pool offering
that just attaches to a virtual network (set `virtual_network_id` and you are done), needs no
AzureBastionSubnet, no public IP, no scale units, and costs nothing, which makes the module the
fastest way to get secure VM access going.

Scaling up is per host: `sku = "Basic" | "Standard" | "Premium"` with an `ip_configuration` (the
dedicated AzureBastionSubnet at /26 or larger, plus a `public_ip_address_id` that comes from the
`public-ip` module: this module never creates public IPs, it only accepts them as inputs). Basic adds
zones; Standard adds more than 2 `scale_units` and the feature toggles (file copy, IP connect,
Kerberos, shareable links, tunneling); Premium adds session recording and may omit the public IP for
a private-only bastion. Turning on a feature the SKU lacks fails the plan with a specific message
rather than at the API; setting one to `false` is allowed on any SKU, as azurerm allows it.

Every argument and block of `azurerm_bastion_host` can be set through an input; nothing is left out.

**Timeouts:** each host takes an optional `timeouts` object (`create`, `read`, `update`, `delete`,
for example `"45m"`). Every key is optional with no default, so the provider's own default applies
unless you set one.

## Usage

```hcl
module "bastion" {
  source  = "libre-devops/bastion/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  bastion_hosts = {
    # The Developer default: one attribute.
    "bas-ldo-uks-prd-001" = {
      virtual_network_id = module.network.vnet_id
    }

    # Scaled up when needed.
    "bas-ldo-hub-uks-prd-001" = {
      sku = "Standard"
      ip_configuration = {
        subnet_id            = module.network.subnet_ids["AzureBastionSubnet"]
        public_ip_address_id = module.public_ip.public_ip_ids["pip-bas-ldo-uks-prd-001"]
      }
      tunneling_enabled = true
      timeouts          = { create = "45m" }
    }
  }
}
```

## Upgrading from 4.x

This release needs azurerm `>= 5.0.0, < 6.0.0`. azurerm 5 removed and renamed nothing on
`azurerm_bastion_host`, so no input changes: a 4.x call works unchanged. The calling stack's provider
block should register what it needs, since azurerm 5 registers no resource providers by default:

```hcl
provider "azurerm" {
  features {}

  resource_providers_to_register = [
    "Microsoft.Network",
  ]
}
```

What is new or looser:

- Each host takes an optional `timeouts` object, unset by default.
- The SKU checks now match azurerm 5.15.0 and Azure, which 4.x was stricter than: the feature
  toggles may be set to `false` on any SKU, `scale_units = 2` is allowed on Basic, and `zones` are
  allowed on Basic. 4.x failed the plan on each of these.

## Examples

- [`examples/minimal`](./examples/minimal) - a Developer bastion attached to a vnet: the one-attribute
  path.
- [`examples/complete`](./examples/complete) - a Developer host alongside a Standard host with scale
  units, zones, the feature toggles, timeouts, and the public IP passed in from the public-ip module
  (one bastion per vnet, so each gets its own). Premium session recording is exercised in the mocked
  tests; a Premium host adds nothing to the example but cost.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `shareable_link_off` | `azurerm_bastion_host` | Set `shareable_link_enabled` to false, so that nobody can reach a virtual machine's sign-in page through a link alone, without an Azure account. Ignore this if you share links on purpose, and give each one an expiry date. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror the action,
including the storage firewall dance; `just e2e` applies an example then always destroys it,
defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in a table
here so the reason is auditable.

There are currently **no exceptions**: the module and its examples scan clean. A bastion exists to
REMOVE public management-port exposure, so there is nothing to waive.

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here recording the reason. Both the file and
the table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_bastion_host.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/bastion_host) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bastion_hosts"></a> [bastion\_hosts](#input\_bastion\_hosts) | The bastion hosts to create, keyed by name. The default SKU is DEVELOPER: the lightweight (free)<br/>shared-pool offering that just attaches to a virtual network (set virtual\_network\_id), needs no<br/>AzureBastionSubnet, no public IP, and no scale units, so getting going is one attribute. Scale up per<br/>host by setting sku:<br/><br/>- Basic: needs ip\_configuration { subnet\_id (an AzureBastionSubnet, /26 or larger), and a<br/>  public\_ip\_address\_id from the public-ip module (this module never creates public IPs) }.<br/>- Standard: Basic plus scale\_units above 2 (up to 50) and the optional features file\_copy\_enabled,<br/>  ip\_connect\_enabled, kerberos\_enabled, shareable\_link\_enabled, tunneling\_enabled.<br/>- Premium: Standard plus session\_recording\_enabled, and public\_ip\_address\_id may be omitted for a<br/>  private-only bastion.<br/><br/>copy\_paste\_enabled works on every SKU (default true). zones is supported on Basic, Standard and<br/>Premium. A feature set to false is allowed on any SKU; turning one on below its SKU, or more than 2<br/>scale units below Standard, fails the plan with a specific message rather than at the API.<br/><br/>timeouts takes optional create, read, update and delete durations (for example "45m"); each key left<br/>unset uses the provider's default. | <pre>map(object({<br/>    sku                = optional(string, "Developer")<br/>    virtual_network_id = optional(string)<br/><br/>    ip_configuration = optional(object({<br/>      name                 = optional(string, "bastion-ipconfig")<br/>      subnet_id            = string<br/>      public_ip_address_id = optional(string)<br/>    }))<br/><br/>    scale_units = optional(number)<br/>    zones       = optional(list(string))<br/><br/>    copy_paste_enabled        = optional(bool, true)<br/>    file_copy_enabled         = optional(bool)<br/>    ip_connect_enabled        = optional(bool)<br/>    kerberos_enabled          = optional(bool)<br/>    shareable_link_enabled    = optional(bool)<br/>    tunneling_enabled         = optional(bool)<br/>    session_recording_enabled = optional(bool)<br/><br/>    tags = optional(map(string))<br/><br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      read   = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the bastion hosts. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the bastion hosts in. The name is parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to every bastion host (merged with any per-host tags). | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_bastion_hosts"></a> [bastion\_hosts](#output\_bastion\_hosts) | The bastion hosts, keyed by name. Full resource objects (all attributes). |
| <a name="output_dns_names"></a> [dns\_names](#output\_dns\_names) | Map of bastion name to the bastion DNS name. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of bastion name to resource id. |
| <a name="output_ids_zipmap"></a> [ids\_zipmap](#output\_ids\_zipmap) | Map of bastion name to { name, id }, for easy composition with other modules. |
| <a name="output_names"></a> [names](#output\_names) | Map of bastion name to name (convenience passthrough). |
| <a name="output_private_only"></a> [private\_only](#output\_private\_only) | Map of bastion name to whether the host is private-only (Premium without a public IP). |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | The resource group the bastion hosts live in, parsed from resource\_group\_id. |
<!-- END_TF_DOCS -->
