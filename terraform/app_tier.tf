# ---------------------------------------------------------------------------
# Internal ALB (app tier)
# ---------------------------------------------------------------------------
resource "aws_lb" "app_internal" {
  name               = "app-internal-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.app_alb.id]
  subnets            = aws_subnet.app[*].id
  tags               = { Name = "app-internal-alb" }
}

resource "aws_lb_target_group" "app" {
  name     = "App-TG"
  port     = var.app_port
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }
  tags = { Name = "App-TG" }
}

resource "aws_lb_listener" "app" {
  load_balancer_arn = aws_lb.app_internal.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ---------------------------------------------------------------------------
# App tier launch template + ASG
# ---------------------------------------------------------------------------
resource "aws_launch_template" "app" {
  name_prefix   = "${local.name}-app-"
  image_id      = data.aws_ami.al2023.id
  instance_type = var.instance_type
  key_name      = aws_key_pair.bastion.key_name

  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2.arn
  }

  vpc_security_group_ids = [aws_security_group.app.id]

  user_data = base64encode(templatefile("${path.module}/templates/app_userdata.sh.tpl", {
    db_host  = aws_db_instance.mysql.address
    db_user  = var.db_username
    db_pass  = var.db_password
    db_name  = var.db_name
    region   = var.region
    repo_url = var.app_repo_url
  }))

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${local.name}-App-Server" }
  }

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }
}

resource "aws_autoscaling_group" "app" {
  name                = "${local.name}-app-asg"
  min_size            = var.app_asg.min
  desired_capacity    = var.app_asg.desired
  max_size            = var.app_asg.max
  vpc_zone_identifier = aws_subnet.app[*].id
  target_group_arns   = [aws_lb_target_group.app.arn]
  health_check_type   = "ELB"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name}-App-Server"
    propagate_at_launch = true
  }

  # App instances initialise the DB schema on boot, so wait for RDS.
  depends_on = [aws_db_instance.mysql, aws_nat_gateway.nat]
}
