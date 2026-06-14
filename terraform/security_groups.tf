# ---------------------------------------------------------------------------
# 1) WebALB-SG : external ALB, open to the internet on 80/443
# ---------------------------------------------------------------------------
resource "aws_security_group" "web_alb" {
  name        = "${local.name}-WebALB-SG"
  description = "External ALB - allow HTTP/HTTPS from anywhere"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-WebALB-SG" }
}

# ---------------------------------------------------------------------------
# 2) Web-SG : web servers, only from the external ALB
# ---------------------------------------------------------------------------
resource "aws_security_group" "web" {
  name        = "${local.name}-Web-SG"
  description = "Web servers - HTTP from WebALB-SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "HTTP from external ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.web_alb.id]
  }
  ingress {
    description     = "SSH from bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-Web-SG" }
}

# ---------------------------------------------------------------------------
# 3) AppALB-SG : internal ALB, only from the web servers
# ---------------------------------------------------------------------------
resource "aws_security_group" "app_alb" {
  name        = "${local.name}-AppALB-SG"
  description = "Internal ALB - HTTP from Web-SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "HTTP from web servers"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-AppALB-SG" }
}

# ---------------------------------------------------------------------------
# 4) App-SG : app servers on app_port, only from the internal ALB
# ---------------------------------------------------------------------------
resource "aws_security_group" "app" {
  name        = "${local.name}-App-SG"
  description = "App servers - app port from AppALB-SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "App port from internal ALB"
    from_port       = var.app_port
    to_port         = var.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.app_alb.id]
  }
  ingress {
    description     = "SSH from bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-App-SG" }
}

# ---------------------------------------------------------------------------
# 5) Database-SG : MySQL 3306, only from the app servers
# ---------------------------------------------------------------------------
resource "aws_security_group" "db" {
  name        = "${local.name}-Database-SG"
  description = "RDS MySQL - 3306 from App-SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "MySQL from app servers"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }
  ingress {
    description     = "MySQL from bastion"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-Database-SG" }
}
