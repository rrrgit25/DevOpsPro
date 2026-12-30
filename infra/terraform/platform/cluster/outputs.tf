output "instance_id" {
  value = module.k3s.instance_id
}

output "public_ip" {
  value = module.k3s.public_ip
}

output "ssm_session_command" {
  value = module.k3s.ssm_session_command
}

output "ssm_port_forward_command" {
  value = module.k3s.ssm_port_forward_command
}
