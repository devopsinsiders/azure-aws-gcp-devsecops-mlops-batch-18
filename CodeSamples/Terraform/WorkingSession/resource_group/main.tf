resource "azurerm_resource_group" "rg1" {
  for_each   = var.rgs
  name       = each.value.rg_name     # rg-terraform1
  location   = each.value.rg_location # eastus
  managed_by = each.value.managed_by  # ashishsir
}
