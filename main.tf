data "azurerm_client_config" "current" {}

data "azuread_application_published_app_ids" "well_known" {}

data "azuread_service_principal" "msgraph" {
  client_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
}

locals {
  target_tenant_id = var.target_tenant_id != "" ? var.target_tenant_id : data.azurerm_client_config.current.tenant_id
}

resource "random_string" "suffix" {
  length  = 6
  lower   = true
  upper   = false
  numeric = true
  special = false
}

# Microsoft Entra: the multitenant application the workload impersonates.

resource "azuread_application_registration" "app" {
  display_name     = "app-${var.prefix}"
  sign_in_audience = "AzureADMultipleOrgs"
}

resource "azuread_service_principal" "app" {
  client_id = azuread_application_registration.app.client_id
}

resource "azuread_application_api_access" "graph" {
  application_id = azuread_application_registration.app.id
  api_client_id  = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
  role_ids       = [data.azuread_service_principal.msgraph.app_role_ids["User.Read.All"]]
}

# Grants admin consent for the application permission in the home tenant.
resource "azuread_app_role_assignment" "graph_home" {
  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids["User.Read.All"]
  principal_object_id = azuread_service_principal.app.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}

# Azure: the managed identity and the App Service that hosts it.

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.prefix}-${random_string.suffix.result}"
  location = var.location
}

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.prefix}-${random_string.suffix.result}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
}

resource "azuread_application_federated_identity_credential" "uami" {
  application_id = azuread_application_registration.app.id
  display_name   = "app-service-uami"
  description    = "Trust the App Service user-assigned managed identity"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://login.microsoftonline.com/${data.azurerm_client_config.current.tenant_id}/v2.0"
  subject        = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_service_plan" "this" {
  name                = "asp-${var.prefix}-${random_string.suffix.result}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  os_type             = "Linux"
  sku_name            = "B1"
}

resource "azurerm_linux_web_app" "this" {
  name                = "web-${var.prefix}-${random_string.suffix.result}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  service_plan_id     = azurerm_service_plan.this.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    application_stack {
      python_version = "3.12"
    }
    app_command_line = "python3 -m http.server 8000"
  }

  app_settings = {
    IDENTITY_CLIENT_ID = azurerm_user_assigned_identity.app.client_id
    APP_CLIENT_ID      = azuread_application_registration.app.client_id
    TARGET_TENANT_ID   = local.target_tenant_id
  }
}