output "instance_id" {
  value = aws_instance.node.id
}

output "public_ip" {
  value = aws_instance.node.public_ip
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "ssm_session_command" {
  description = "Shell on the node (needs the AWS CLI + Session Manager plugin)"
  value       = "aws ssm start-session --target ${aws_instance.node.id}"
}

output "ssm_port_forward_command" {
  description = "Forward Traefik (port 80) to localhost:8080, then browse http://<env>.devopspro.localhost:8080"
  value       = "aws ssm start-session --target ${aws_instance.node.id} --document-name AWS-StartPortForwardingSession --parameters portNumber=80,localPortNumber=8080"
}
