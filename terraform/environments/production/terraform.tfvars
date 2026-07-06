# Production environment configuration
# Production needs more robust settings than staging

aws_region  = "us-east-1"
env_name    = "production"

# Networking - different CIDR than staging
vpc_cidr        = "10.1.0.0/16"
public_subnets  = ["10.1.1.0/24", "10.1.2.0/24"]
private_subnets = ["10.1.10.0/24", "10.1.20.0/24"]

# Database - production needs stronger settings
db_name     = "hotelbookings_production"
db_username = "hoteladmin_prod"

# Application
container_image = "yourcompany/hotel-booking-app:latest"  # TODO: Update with actual image

# Production alerts
# alarm_sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:production-alerts"

# TODO: Update these when setting up for real use
# backend_config_bucket = "your-terraform-state-bucket-production"
# access_logs_bucket    = "your-access-logs-bucket-production"