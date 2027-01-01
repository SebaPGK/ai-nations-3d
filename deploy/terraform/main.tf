terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# Static external IP (STANDARD network tier for minimal/free-tier egress cost)
resource "google_compute_address" "web_ip" {
  name         = "${var.instance_name}-ip"
  region       = var.region
  network_tier = "STANDARD"
}

# Allow only HTTP (80) and HTTPS (443) to Caddy; keep Postgres (5432) and FastAPI (8000) private
resource "google_compute_firewall" "allow_http_https" {
  name    = "${var.instance_name}-allow-web"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["ai-nations-web"]
}

# GCP Always-Free eligible e2-micro VM (us-central1 / us-west1 / us-east1 + 30 GB pd-standard)
resource "google_compute_instance" "ai_nations" {
  name         = var.instance_name
  machine_type = var.machine_type
  zone         = var.zone
  tags         = ["ai-nations-web"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = var.boot_disk_size_gb
      type  = "pd-standard"
    }
  }

  network_interface {
    network = "default"

    access_config {
      nat_ip       = google_compute_address.web_ip.address
      network_tier = "STANDARD"
    }
  }

  metadata = {
    enable-oslogin = "TRUE"
  }

  metadata_startup_script = file("${path.module}/startup.sh")

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  allow_stopping_for_update = true
}
