variable "env_name" {
  description = "Name of the environment (staging, production, etc.)"
  type        = string
  
  # Validation to prevent typos
  validation {
    condition     = contains(["staging", "production"], var.env_name)
    error_message = "Environment name must be either 'staging' or 'production'."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC (e.g., 10.0.0.0/16)"
  type        = string
  
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "Must be a valid CIDR block."
  }
}

variable "public_subnets" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  
  # Need at least 2 public subnets for high availability
  validation {
    condition     = length(var.public_subnets) >= 2
    error_message = "Need at least 2 public subnets for high availability."
  }
}

variable "private_subnets" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  
  # Need at least 2 private subnets for high availability
  validation {
    condition     = length(var.private_subnets) >= 2
    error_message = "Need at least 2 private subnets for high availability."
  }
}

# Get available AZs for the current region
data "aws_availability_zones" "available" {
  state = "available"
}