# Database module for the hotel booking system
# Sets up PostgreSQL RDS instance with proper security and monitoring

# Database subnet group - tells RDS which subnets to use
resource "aws_db_subnet_group" "main" {
  name       = "db-subnet-group-${var.env_name}"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name        = "db-subnet-group-${var.env_name}"
    Environment = var.env_name
  }
}

# Database parameter group - custom PostgreSQL settings
resource "aws_db_parameter_group" "main" {
  family = "postgres15"
  name   = "db-params-${var.env_name}"

  # Enable query logging for debugging (careful with this in production)
  parameter {
    name  = "log_statement"
    value = var.env_name == "staging" ? "ddl" : "none"
  }

  # Log slow queries (> 1 second)
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  # Enable performance monitoring extension
  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements"
  }

  tags = {
    Name        = "db-params-${var.env_name}"
    Environment = var.env_name
  }
}

# Generate a secure random password for the database
resource "random_password" "db_password" {
  length  = 32
  special = true
}

# Store database credentials in Secrets Manager (more secure than storing in state)
resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "db-credentials-${var.env_name}"
  description             = "PostgreSQL database credentials"
  
  # Keep deleted secrets longer in production for recovery
  recovery_window_in_days = var.env_name == "production" ? 30 : 0

  tags = {
    Name        = "db-credentials-${var.env_name}"
    Environment = var.env_name
  }
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db_password.result
    engine   = "postgres"
    host     = aws_db_instance.main.endpoint
    port     = aws_db_instance.main.port
    dbname   = var.db_name
  })
}

# The main RDS PostgreSQL instance
resource "aws_db_instance" "main" {
  identifier     = "db-${var.env_name}"
  engine         = "postgres"
  engine_version = "15.4"  # Latest stable as of writing
  
  # Instance size - smaller for staging, larger for production
  instance_class = var.instance_class

  # Storage configuration
  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage  # Allows auto-scaling
  storage_type          = "gp3"  # General purpose SSD v3
  storage_encrypted     = true   # Always encrypt data at rest

  # Database name and credentials
  db_name  = var.db_name
  username = var.db_username
  password = random_password.db_password.result

  # Network configuration
  vpc_security_group_ids = [var.database_security_group_id]
  db_subnet_group_name   = aws_db_subnet_group.main.name
  parameter_group_name   = aws_db_parameter_group.main.name
  publicly_accessible    = false  # Critical! Database should never be public

  # Backup configuration
  backup_retention_period = var.backup_retention_days
  backup_window          = "03:00-04:00"  # Daily backup at 3 AM
  maintenance_window     = "sun:04:00-sun:05:00"  # Weekly maintenance

  # High availability (only in production)
  multi_az               = var.multi_az
  
  # Deletion protection (only in production)
  deletion_protection    = var.deletion_protection
  
  # Skip final snapshot in staging for easier cleanup
  skip_final_snapshot    = var.env_name != "production"
  
  # Final snapshot name for production
  final_snapshot_identifier = var.env_name == "production" ? 
    "${var.env_name}-final-snapshot-${formatdate("YYYY-MM-DD-hhmm", timestamp())}" : null

  # Enhanced monitoring (more detailed in production)
  monitoring_interval = var.monitoring_interval
  monitoring_role_arn = var.monitoring_interval > 0 ? aws_iam_role.rds_monitoring[0].arn : null

  # Performance Insights (only in production)
  performance_insights_enabled = var.performance_insights_enabled
  performance_insights_retention_period = var.performance_insights_enabled ? 
    var.performance_insights_retention : null

  # Auto minor version upgrades (enabled by default)
  auto_minor_version_upgrade = var.auto_minor_version_upgrade

  tags = {
    Name        = "db-${var.env_name}"
    Environment = var.env_name
    Project     = "hotel-bookings"
  }
}

# Enhanced Monitoring IAM role (only if monitoring is enabled)
resource "aws_iam_role" "rds_monitoring" {
  count = var.monitoring_interval > 0 ? 1 : 0
  name  = "rds-monitoring-role-${var.env_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "monitoring.rds.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "rds-monitoring-role-${var.env_name}"
    Environment = var.env_name
  }
}

resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  count      = var.monitoring_interval > 0 ? 1 : 0
  role       = aws_iam_role.rds_monitoring[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# CloudWatch alarms for monitoring database health

# CPU utilization alarm (warn if > 80%)
resource "aws_cloudwatch_metric_alarm" "cpu_utilization" {
  alarm_name          = "${var.env_name}-db-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = "300"  # 5 minutes
  statistic           = "Average"
  threshold           = "80"
  alarm_description   = "Database CPU utilization is high"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.id
  }

  tags = {
    Name        = "${var.env_name}-db-cpu-alarm"
    Environment = var.env_name
  }
}

# Database connections alarm (warn if > max_connections * 0.8)
resource "aws_cloudwatch_metric_alarm" "connections" {
  alarm_name          = "${var.env_name}-db-connections-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = "300"  # 5 minutes
  statistic           = "Average"
  threshold           = "50"  # Adjust based on actual max_connections
  alarm_description   = "Database connection count is high"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.id
  }

  tags = {
    Name        = "${var.env_name}-db-connections-alarm"
    Environment = var.env_name
  }
}

# Free storage space alarm (warn if < 20%)
resource "aws_cloudwatch_metric_alarm" "storage_free" {
  alarm_name          = "${var.env_name}-db-storage-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = "300"  # 5 minutes
  statistic           = "Average"
  threshold           = "10737418240"  # 10 GB in bytes
  alarm_description   = "Database free storage space is low"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.id
  }

  tags = {
    Name        = "${var.env_name}-db-storage-alarm"
    Environment = var.env_name
  }
}