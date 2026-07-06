# Compute module for the hotel booking app
# Handles load balancer, ECS cluster, and container services

# Application Load Balancer - distributes traffic to our containers
resource "aws_lb" "app_lb" {
  name               = "alb-${var.env_name}"
  internal           = false  # Internet-facing
  load_balancer_type = "application"
  security_groups    = [var.lb_security_group_id]
  subnets            = var.public_subnet_ids

  # Only enable deletion protection in production
  enable_deletion_protection = var.env_name == "production"

  # Enable access logs for monitoring
  access_logs {
    bucket  = var.access_logs_bucket
    enabled = var.env_name == "production"
    prefix  = "alb"
  }

  tags = {
    Name        = "alb-${var.env_name}"
    Environment = var.env_name
  }
}

# Target group for the load balancer (routes to containers on port 80)
resource "aws_lb_target_group" "app_tg" {
  name        = "tg-${var.env_name}"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"  # For Fargate containers

  # Health check configuration - checks /health endpoint
  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200"
    path                = "/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    unhealthy_threshold = 2
  }

  # Stickiness for session-based apps (if we add login later)
  stickiness {
    type            = "lb_cookie"
    cookie_duration = 86400
    enabled         = false  # Disabled for now
  }

  tags = {
    Name        = "tg-${var.env_name}"
    Environment = var.env_name
  }
}

# Listen on port 80 and forward to target group
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app_lb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn
  }
}

# ECS Cluster - where our containers will run
resource "aws_ecs_cluster" "main" {
  name = "cluster-${var.env_name}"

  # Enable container insights for better monitoring
  setting {
    name  = "containerInsights"
    value = var.env_name == "production" ? "enabled" : "disabled"
  }

  tags = {
    Name        = "cluster-${var.env_name}"
    Environment = var.env_name
  }
}

# IAM role for ECS tasks to execute (pull images, write logs, etc.)
resource "aws_iam_role" "ecs_execution_role" {
  name = "ecs-execution-role-${var.env_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

# Attach the standard ECS execution policy
resource "aws_iam_role_policy_attachment" "ecs_execution_policy" {
  role       = aws_iam_role.ecs_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# IAM role for the tasks themselves (if they need AWS API access)
resource "aws_iam_role" "ecs_task_role" {
  name = "ecs-task-role-${var.env_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

# CloudWatch log group for container logs
resource "aws_cloudwatch_log_group" "ecs_logs" {
  name              = "/ecs/${var.env_name}-app"
  
  # Keep logs longer in production for debugging
  retention_in_days = var.env_name == "production" ? 30 : 7

  tags = {
    Name        = "${var.env_name}-ecs-logs"
    Environment = var.env_name
  }
}

# ECS Task Definition - defines what containers to run
resource "aws_ecs_task_definition" "app" {
  family                   = "app-${var.env_name}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.container_cpu
  memory                   = var.container_memory
  execution_role_arn       = aws_iam_role.ecs_execution_role.arn
  task_role_arn           = aws_iam_role.ecs_task_role.arn

  # Container definition - using nginx as a placeholder for now
  container_definitions = jsonencode([
    {
      name  = "app"
      image = var.container_image
      portMappings = [
        {
          containerPort = 80
          protocol      = "tcp"
        }
      ]
      
      # Environment variables
      environment = [
        {
          name  = "ENVIRONMENT"
          value = var.env_name
        },
        {
          name  = "DATABASE_HOST"
          value = var.database_endpoint
        }
      ]
      
      # Log configuration
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs_logs.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "app"
        }
      }
      
      # Health check
      healthCheck = {
        command = [
          "CMD-SHELL",
          "curl -f http://localhost/health || exit 1"
        ]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 60
      }
    }
  ])

  tags = {
    Name        = "task-definition-${var.env_name}"
    Environment = var.env_name
  }
}

# ECS Service - manages the running containers
resource "aws_ecs_service" "app" {
  name            = "service-${var.env_name}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.desired_task_count
  launch_type     = "FARGATE"

  # Network configuration
  network_configuration {
    security_groups  = [var.ecs_security_group_id]
    subnets          = var.private_subnet_ids
    assign_public_ip = false  # Keep containers private
  }

  # Load balancer configuration
  load_balancer {
    target_group_arn = aws_lb_target_group.app_tg.arn
    container_name   = "app"
    container_port   = 80
  }

  # Deployment settings
  deployment_controller {
    type = "ECS"
  }

  # Health check grace period
  health_check_grace_period_seconds = 60

  # Make sure the load balancer is ready before starting service
  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy_attachment.ecs_execution_policy
  ]

  tags = {
    Name        = "service-${var.env_name}"
    Environment = var.env_name
  }
}