# Staging environment for hotel booking system
# This is where we test changes before going to production

terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"  # Using the latest major version
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.1"
    }
  }
  
  # Backend configuration - using S3 for state storage
  backend "s3" {
    bucket         = "hotel-terraform-state"  # TODO: Update with actual bucket
    key            = "staging/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-state-locks"  # TODO: Update with actual table
  }
}

provider "aws" {
  region = var.aws_region

  # Default tags for all resources
  default_tags {
    tags = {
      Environment = "staging"
      Project     = "hotel-bookings"
      ManagedBy   = "terraform"
      CostCenter  = "engineering"
    }
  }
}

# Networking module - sets up VPC, subnets, security groups
module "networking" {
  source = "../../modules/networking"

  env_name        = var.env_name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets
}

# Database module - PostgreSQL RDS instance
module "database" {
  source = "../../modules/database"

  env_name                   = var.env_name
  private_subnet_ids         = module.networking.private_subnet_ids
  database_security_group_id = module.networking.database_sg_id
  
  # Staging database settings (smaller, cheaper)
  instance_class                   = "db.t3.micro"
  allocated_storage                = 20
  max_allocated_storage           = 100
  backup_retention_days           = 7
  multi_az                         = false  # Save costs in staging
  deletion_protection              = false  # Allow easy cleanup
  monitoring_interval              = 0      # Disable detailed monitoring
  performance_insights_enabled     = false  # Save costs
  performance_insights_retention   = 7
}

# Compute module - load balancer, ECS, containers
module "compute" {
  source = "../../modules/compute"

  env_name               = var.env_name
  vpc_id                 = module.networking.vpc_id
  public_subnet_ids      = module.networking.public_subnet_ids
  private_subnet_ids     = module.networking.private_subnet_ids
  lb_security_group_id   = module.networking.load_balancer_sg_id
  ecs_security_group_id  = module.networking.ecs_sg_id
  database_endpoint      = module.database.database_endpoint
  
  # Staging compute settings
  container_image         = "nginx:alpine"  # Placeholder for now
  container_cpu           = 256
  container_memory        = 512
  desired_task_count      = 1  # Just one instance for staging
  region                  = var.aws_region
  access_logs_bucket      = "hotel-app-access-logs-staging"  # TODO: Create this
}