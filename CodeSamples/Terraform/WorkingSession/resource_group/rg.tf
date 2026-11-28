terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.14.0"
    }
  }
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state"
    storage_account_name = "distorage14832"
    container_name       = "tfstate"
    key                  = "terraform.tfstate"    
  }  
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "rg1" {
  name     = "rg-gta10"
  location = "centralindia"
}

resource "azurerm_resource_group" "rg2" {
  name     = "rg-gta11"
  location = "centralindia"
}