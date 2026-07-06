variable "env_name" {
  description = "Name of the environment"
  type        = string
  
  validation {
    condition     = contains(["staging", "production"], var.env_name)
    error_message = "Environment must be either 'staging' or 'production'."
  }
}

variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "public_subnet_ids" {
  description = "IDs of public subnets for load balancer"
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "IDs of private subnets for containers"
  type        = list(string)
}

variable "lb_security_group_id" {
  description = "Security group ID for the load balancer"
  type        = string
}

variable "ecs_security_group_id" {
  description = "Security group ID for ECS containers"
  type        = string
}

variable "container_image" {
  description = "Docker image to use for the application"
  type        = string
  default     = "nginx:alpine"
}

variable "container_cpu" {
  description = "CPU units for the container"
  type        = number
  default     = 256
  
  validation {
    condition     = contains([256, 512, 1024, 2048, 4096], var.container_cpu)
    error_message = "CPU must be one of: 256, 512, 1024, 2048, 4096."
  }
}

variable "container_memory" {
  description = "Memory for the container (MB)"
  type        = number
  default     = 512
  
  validation {
    condition     = contains([512, 1024, 2048, 3072, 4096, 5120, 6144, 7168, 8192], var.container_memory)
    error_message = "Memory must be a valid Fargate memory value."
  }
}

variable "desired_task_count" {
  description = "Number of tasks to run"
  type        = number
  default     = 2
  
  validation {
    condition     = var.desired_task_count >= 1
    error_message = "Must have at least 1 task."
  }
}

variable "database_endpoint" {
  description = "Database endpoint for connection"
  type        = string
  default     = ""
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "access_logs_bucket" {
  description = "S3 bucket for access logs"
  type        = string
  default     = "hotel-app-access-logs"  # TODO: Update with actual bucket
}