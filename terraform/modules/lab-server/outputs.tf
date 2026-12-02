output "instance_id" {
  value = aws_instance.this.id
}

output "public_ip" {
  value = aws_eip.this.public_ip
}

output "ssh_command" {
  value = "ssh ec2-user@${aws_eip.this.public_ip}"
}

output "security_group_id" {
  description = "ID of the server's security group"
  value       = aws_security_group.this.id
}
