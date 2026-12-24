terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }

  # First run: scripts/bootstrap.sh uses a local state, then moves it into this backend.
  backend "azurerm" {}
}

provider "azurerm" {
  subscription_id     = var.subscription_id
  storage_use_azuread = true

  resource_providers_to_register = ["Microsoft.Storage", "Microsoft.ManagedIdentity"]

  features {
    storage {
      data_plane_available = false
    }
  }
}
