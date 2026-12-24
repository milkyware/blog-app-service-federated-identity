output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "app_service_name" {
  value = azurerm_linux_web_app.this.name
}

output "application_client_id" {
  value = azuread_application_registration.app.client_id
}

output "managed_identity_client_id" {
  value = azurerm_user_assigned_identity.app.client_id
}

output "home_tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}

output "target_tenant_id" {
  value = local.target_tenant_id
}

output "admin_consent_url" {
  description = "URL a target tenant administrator opens to register the service principal and grant consent."
  value       = var.target_tenant_id != "" ? "https://login.microsoftonline.com/${var.target_tenant_id}/adminconsent?client_id=${azuread_application_registration.app.client_id}" : null
}