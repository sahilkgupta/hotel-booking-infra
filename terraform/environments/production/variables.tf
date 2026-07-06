variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "us-east-1"
}

variable "env_name" {
  description = "Environment name"
  type        = string
  default     = "production"
  
  validation {
    condition     = var.env_name == "production"
    error_message = "This environment must be named 'production'."
  }
}

# Networking variables

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.1.0.0/16"  # Different from staging to avoid conflicts
}

variable "public_subnets" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.1.1.0/24", "10.1.2.0/24"]
}

variable "private_subnets" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.1.10.0/24", "10.1.20.0/24"]
}

# Database variables

variable "db_name" {
  description = "Name of the database"
  type        = string
  default     = "hotelbookings"
}

variable "db_username" {
  description = "Database admin username"
  type        = string
  default     = "dbadmin"
}

# Compute variables

variable "container_image" {
  description = "Docker image for the application"
  type        = string
  default     = "nginx:alpine"
}

# Additional production-only variables

variable "alarm_sns_topic_arn" {
  description = "SNS topic ARN for production alerts"
  type        = string
  default     = ""
}