# Staging environment configuration
# Override defaults here for your specific staging setup

aws_region  = "us-east-1"
env_name    = "staging"

# Networking
vpc_cidr        = "10.0.0.0/16"
public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnets = ["10.0.10.0/24", "10.0.20.0/24"]

# Database
db_name     = "hotelbookings"
db_username = "hoteladmin"

# Application
container_image = "nginx:alpine"

# TODO: Update these when setting up for real use
# backend_config_bucket = "your-terraform-state-bucket"
# access_logs_bucket    = "your-access-logs-bucket"