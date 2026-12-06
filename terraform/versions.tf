terraform {
  required_version = ">= 1.11"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
<<<<<<< HEAD
      version = "~> 5.16"
=======
      version = "~> 4.80"
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.8"
    }
  }
}
