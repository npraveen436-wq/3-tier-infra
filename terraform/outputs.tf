output "application_url" {
  description = "Public HTTPS URL of the application"
  value       = "https://${local.fqdn}"
}

output "external_alb_dns" {
  value = aws_lb.web_external.dns_name
}

output "internal_alb_dns" {
  value = aws_lb.app_internal.dns_name
}

output "rds_endpoint" {
  value     = aws_db_instance.mysql.address
  sensitive = true
}

output "code_bucket" {
  value = aws_s3_bucket.code.bucket
}

output "acm_certificate_arn" {
  value = aws_acm_certificate.cert.arn
}

output "bastion_public_ip" {
  description = "SSH here: ssh -i bastion.pem ec2-user@<this-ip>"
  value       = aws_instance.bastion.public_ip
}

output "bastion_key_ssm_param" {
  description = "Retrieve the private key from this SSM SecureString parameter"
  value       = aws_ssm_parameter.bastion_key.name
}
