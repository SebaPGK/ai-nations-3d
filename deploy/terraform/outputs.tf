output "instance_ip" {
  description = "Static public IPv4 address of the AI Nations 3D VM."
  value       = google_compute_address.web_ip.address
}

output "http_url" {
  description = "Direct HTTP URL (works immediately with default SITE_ADDRESS=:80)."
  value       = "http://${google_compute_address.web_ip.address}"
}

output "free_https_site_address" {
  description = "Optional zero-cost nip.io hostname you can put in .env as SITE_ADDRESS for automatic Let's Encrypt HTTPS + WSS."
  value       = "${google_compute_address.web_ip.address}.nip.io"
}

output "ssh_command" {
  description = "gcloud SSH command to connect to the VM."
  value       = "gcloud compute ssh ${google_compute_instance.ai_nations.name} --zone=${var.zone} --project=${var.project_id}"
}
