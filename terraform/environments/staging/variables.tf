variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "us-east-1"
}

variable "env_name" {
  description = "Environment name"
  type        = string
  default     = "staging"
  
  validation {
    condition     = var.env_name == "staging"
    error_message = "This environment must be named 'staging'."
  }
}

# Networking variables

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnets" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnets" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.20.0/24"]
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

# Note: More specific variables can be added here if needed
# The defaults above are reasonable for a staging environment