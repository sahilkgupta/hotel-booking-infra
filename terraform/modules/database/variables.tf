variable "env_name" {
  description = "Name of the environment"
  type        = string
  
  validation {
    condition     = contains(["staging", "production"], var.env_name)
    error_message = "Environment must be either 'staging' or 'production'."
  }
}

variable "private_subnet_ids" {
  description = "IDs of private subnets for the database"
  type        = list(string)
}

variable "database_security_group_id" {
  description = "Security group ID for database access"
  type        = string
}

# Database configuration

variable "instance_class" {
  description = "RDS instance type"
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  description = "Initial storage size in GB"
  type        = number
  default     = 20
  
  validation {
    condition     = var.allocated_storage >= 20
    error_message = "Minimum storage is 20 GB."
  }
}

variable "max_allocated_storage" {
  description = "Maximum storage size for auto-scaling"
  type        = number
  default     = 100
}

variable "db_name" {
  description = "Name of the database"
  type        = string
  default     = "hotelbookings"
}

variable "db_username" {
  description = "Database admin username"
  type        = string
  default     = "dbadmin"
  
  validation {
    condition     = var.db_username != "admin" && var.db_username != "root"
    error_message = "Should not use default admin usernames."
  }
}

# Backup and maintenance

variable "backup_retention_days" {
  description = "Number of days to keep backups"
  type        = number
  default     = 7
  
  validation {
    condition     = var.backup_retention_days >= 0 && var.backup_retention_days <= 35
    error_message = "Backup retention must be between 0 and 35 days."
  }
}

variable "multi_az" {
  description = "Enable Multi-AZ deployment"
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Enable deletion protection"
  type        = bool
  default     = false
}

# Monitoring and performance

variable "monitoring_interval" {
  description = "Enhanced monitoring interval in seconds"
  type        = number
  default     = 0
  
  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], var.monitoring_interval)
    error_message = "Monitoring interval must be 0, 1, 5, 10, 15, 30, or 60."
  }
}

variable "performance_insights_enabled" {
  description = "Enable Performance Insights"
  type        = bool
  default     = false
}

variable "performance_insights_retention" {
  description = "Performance Insights retention in days"
  type        = number
  default     = 7
  
  validation {
    condition     = contains([7, 731], var.performance_insights_retention)
    error_message = "Performance Insights retention must be 7 or 731 days."
  }
}

variable "auto_minor_version_upgrade" {
  description = "Enable auto minor version upgrades"
  type        = bool
  default     = true
}

# Alerts

variable "sns_topic_arn" {
  description = "SNS topic ARN for alarms"
  type        = string
  default     = ""
}