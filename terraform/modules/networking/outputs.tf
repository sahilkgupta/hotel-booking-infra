output "vpc_id" {
  description = "ID of the VPC created"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private[*].id
}

output "load_balancer_sg_id" {
  description = "ID of the load balancer security group"
  value       = aws_security_group.load_balancer.id
}

output "ecs_sg_id" {
  description = "ID of the ECS containers security group"
  value       = aws_security_group.ecs_containers.id
}

output "database_sg_id" {
  description = "ID of the database security group"
  value       = aws_security_group.database.id
}