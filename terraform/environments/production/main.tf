# Production environment for hotel booking system
# This is the live environment that serves real users

terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.1"
    }
  }
  
  # Backend configuration - using S3 for state storage
  backend "s3" {
    bucket         = "hotel-terraform-state"  # TODO: Update with actual bucket
    key            = "production/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-state-locks"
  }
}

provider "aws" {
  region = var.aws_region

  # Default tags for all resources
  default_tags {
    tags = {
      Environment = "production"
      Project     = "hotel-bookings"
      ManagedBy   = "terraform"
      CostCenter  = "engineering"
      Critical    = "yes"
    }
  }
}

# Networking module - production needs robust networking
module "networking" {
  source = "../../modules/networking"

  env_name        = var.env_name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets
}

# Database module - production PostgreSQL with high availability
module "database" {
  source = "../../modules/database"

  env_name                   = var.env_name
  private_subnet_ids         = module.networking.private_subnet_ids
  database_security_group_id = module.networking.database_sg_id
  
  # Production database settings (robust, highly available)
  instance_class                   = "db.t3.large"
  allocated_storage                = 100
  max_allocated_storage           = 1000
  backup_retention_days           = 30  # Keep backups for a month
  multi_az                         = true   # High availability
  deletion_protection              = true   # Prevent accidental deletion
  monitoring_interval              = 60     # Detailed monitoring
  performance_insights_enabled     = true   # Performance monitoring
  performance_insights_retention   = 7
}

# Compute module - production needs more capacity and redundancy
module "compute" {
  source = "../../modules/compute"

  env_name               = var.env_name
  vpc_id                 = module.networking.vpc_id
  public_subnet_ids      = module.networking.public_subnet_ids
  private_subnet_ids     = module.networking.private_subnet_ids
  lb_security_group_id   = module.networking.load_balancer_sg_id
  ecs_security_group_id  = module.networking.ecs_sg_id
  database_endpoint      = module.database.database_endpoint
  
  # Production compute settings
  container_image         = "nginx:alpine"  # TODO: Update with actual app image
  container_cpu           = 1024
  container_memory        = 2048
  desired_task_count      = 3  # Multiple instances for redundancy
  region                  = var.aws_region
  access_logs_bucket      = "hotel-app-access-logs-production"  # TODO: Create this
}