variable "location" {
  description = "Azure region for all MediCore resources"
  type        = string
  default     = "eastasia"
}

variable "resource_group_name" {
  description = "Single Resource Group name for MediCore deployment"
  type        = string
  default     = "medicore-cd-rg"
}

variable "vm_size" {
  description = "Azure VM size eligible for Azure Free Services (750 h/month)"
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "admin_username" {
  description = "Admin SSH username for the Azure VM"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "OpenSSH public key injected into the Azure VM"
  type        = string
}

variable "admin_cidrs" {
  description = "CIDR blocks allowed to access SSH (port 22) on the VM"
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0
    error_message = "admin_cidrs must contain at least one CIDR block (e.g. [\"1.2.3.4/32\"])."
  }
}

variable "app_port" {
  description = "Public HTTP port exposed by the MediCore frontend"
  type        = number
  default     = 8082
}
