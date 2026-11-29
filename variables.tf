variable "azs" { type = list(string) }

variable "gcp_project" {
  type        = string
  description = "GCP project id to create the network and instance in"
}

variable "admin_password" {
  type        = string
  description = "Password for the Azure VM admin user. Pass it with TF_VAR_admin_password, do not commit it."
  sensitive   = true
}
