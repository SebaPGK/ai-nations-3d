variable "project_id" {
  description = "GCP Project ID where AI Nations 3D will be provisioned."
  type        = string
}

variable "region" {
  description = "GCP region (us-central1, us-west1, and us-east1 qualify for Always-Free e2-micro)."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP compute zone inside var.region."
  type        = string
  default     = "us-central1-a"
}

variable "instance_name" {
  description = "Compute Engine VM name."
  type        = string
  default     = "ai-nations-3d"
}

variable "machine_type" {
  description = "GCE machine type (e2-micro is Always-Free eligible)."
  type        = string
  default     = "e2-micro"
}

variable "boot_disk_size_gb" {
  description = "Standard persistent disk size in GB (up to 30 GB is Always-Free eligible)."
  type        = number
  default     = 30
}
