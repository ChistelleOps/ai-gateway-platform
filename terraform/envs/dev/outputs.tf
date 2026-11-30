output "lab_ssh" {
  value = module.lab_server.ssh_command
}

output "lab_instance_id" {
  value = module.lab_server.instance_id
}
output "k3s_ssh" {
  value = module.k3s_server.ssh_command
}

output "k3s_instance_id" {
  value = module.k3s_server.instance_id
}
