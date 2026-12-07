variable "subscription_id" {
  description = "Azure subscription ID (az account show --query id -o tsv)."
  type        = string
}

variable "alert_email" {
  description = "Address that receives the alerts."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "francecentral"
}

# The VM is created by infra/terraform. These names let monitoring find it
# (read only: this folder never creates or changes the VM itself).
variable "vm_resource_group" {
  description = "Resource group of the VM (created by infra/terraform)."
  type        = string
  default     = "rg-coffee-arabica"
}

variable "vm_name" {
  description = "Name of the VM (created by infra/terraform)."
  type        = string
  default     = "vm-coffee-arabica"
}

variable "vm_public_ip_name" {
  description = "Name of the VM's public IP (created by infra/terraform)."
  type        = string
  default     = "pip-coffee-arabica"
}
