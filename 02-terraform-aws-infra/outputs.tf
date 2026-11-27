output "app_public_ip" {
  value = aws_instance.app.public_ip
}

output "db_endpoint" {
  value = aws_db_instance.this.address
}

output "db_secret_arn" {
  description = "Secrets Manager entry holding the database password."
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}

output "ssh_command" {
  value = "ssh ubuntu@${aws_instance.app.public_ip}"
}
