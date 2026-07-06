# Networking module for the hotel booking infrastructure
# Handles VPC, subnets, gateways, and security groups

# The VPC for our environment
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Tags help with cost tracking and organization
  tags = {
    Name        = "vpc-${var.env_name}"
    Environment = var.env_name
    Project     = "hotel-bookings"
    ManagedBy   = "terraform"
  }
}

# Internet Gateway - needed for public subnets to talk to the internet
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "igw-${var.env_name}"
    Environment = var.env_name
  }
}

# Public subnets - these will host the load balancer
resource "aws_subnet" "public" {
  count = length(var.public_subnets)

  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnets[count.index]
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true  # Important for load balancer

  tags = {
    Name        = "${var.env_name}-public-subnet-${count.index + 1}"
    Environment = var.env_name
    Type        = "public"
  }
}

# Private subnets - these will host our containers and database
resource "aws_subnet" "private" {
  count = length(var.private_subnets)

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnets[count.index]
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name        = "${var.env_name}-private-subnet-${count.index + 1}"
    Environment = var.env_name
    Type        = "private"
  }
}

# NAT Gateway so private subnets can reach the internet (for updates, etc.)
resource "aws_eip" "nat_eip" {
  count = length(var.public_subnets)

  domain = "vpc"
  depends_on = [aws_internet_gateway.igw]

  tags = {
    Name        = "${var.env_name}-nat-eip-${count.index + 1}"
    Environment = var.env_name
  }
}

resource "aws_nat_gateway" "nat" {
  count = length(var.public_subnets)

  allocation_id = aws_eip.nat_eip[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  depends_on    = [aws_internet_gateway.igw]

  tags = {
    Name        = "${var.env_name}-nat-gw-${count.index + 1}"
    Environment = var.env_name
  }
}

# Route table for public subnets (routes to internet gateway)
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name        = "${var.env_name}-public-rt"
    Environment = var.env_name
  }
}

# Route tables for private subnets (routes to NAT gateway)
resource "aws_route_table" "private_rt" {
  count = length(var.private_subnets)

  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[count.index].id
  }

  tags = {
    Name        = "${var.env_name}-private-rt-${count.index + 1}"
    Environment = var.env_name
  }
}

# Associate public subnets with public route table
resource "aws_route_table_association" "public" {
  count = length(var.public_subnets)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public_rt.id
}

# Associate private subnets with private route tables
resource "aws_route_table_association" "private" {
  count = length(var.private_subnets)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private_rt[count.index].id
}

# Security groups - these control traffic flow

# Load balancer security group (allows HTTP/HTTPS from anywhere)
resource "aws_security_group" "load_balancer" {
  name        = "${var.env_name}-lb-sg"
  description = "Controls traffic to the application load balancer"
  vpc_id      = aws_vpc.main.id

  # Allow HTTP from anywhere
  ingress {
    description = "HTTP traffic"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow HTTPS from anywhere
  ingress {
    description = "HTTPS traffic"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow all outbound traffic (needed for load balancer health checks, etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.env_name}-lb-sg"
    Environment = var.env_name
  }
}

# ECS container security group (only allows traffic from load balancer)
resource "aws_security_group" "ecs_containers" {
  name        = "${var.env_name}-ecs-sg"
  description = "Controls traffic to ECS containers"
  vpc_id      = aws_vpc.main.id

  # Only allow HTTP from the load balancer
  ingress {
    description     = "HTTP from load balancer"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.load_balancer.id]
  }

  # Allow containers to talk to the internet (for updates, API calls, etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.env_name}-ecs-sg"
    Environment = var.env_name
  }
}

# Database security group (only allows traffic from ECS containers)
resource "aws_security_group" "database" {
  name        = "${var.env_name}-db-sg"
  description = "Controls access to the PostgreSQL database"
  vpc_id      = aws_vpc.main.id

  # Only allow PostgreSQL traffic from ECS containers
  ingress {
    description     = "PostgreSQL from ECS containers"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_containers.id]
  }

  # Note: No egress rules needed for database - it only needs to respond to queries

  tags = {
    Name        = "${var.env_name}-db-sg"
    Environment = var.env_name
  }
}