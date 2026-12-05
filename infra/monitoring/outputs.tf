output "connection_string" {
  description = "Value for APPLICATIONINSIGHTS_CONNECTION_STRING in .env."
  value       = azurerm_application_insights.app.connection_string
  sensitive   = true
}
