# ---------------------------------------------------------------------------
# External ALB (web tier) - internet facing
# ---------------------------------------------------------------------------
resource "aws_lb" "web_external" {
  name               = "app-external-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.web_alb.id]
  subnets            = aws_subnet.public[*].id
  tags               = { Name = "app-external-alb" }
}

resource "aws_lb_target_group" "web" {
  name     = "Web-TG"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  health_check {
    path                = "/"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }
  tags = { Name = "Web-TG" }
}

# HTTP :80 -> redirect to HTTPS :443
resource "aws_lb_listener" "web_http" {
  load_balancer_arn = aws_lb.web_external.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# HTTPS :443 -> Web-TG (TLS terminated here with the ACM cert)
resource "aws_lb_listener" "web_https" {
  load_balancer_arn = aws_lb.web_external.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.cert.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# ---------------------------------------------------------------------------
# Web tier launch template + ASG (public subnets)
# ---------------------------------------------------------------------------
resource "aws_launch_template" "web" {
  name_prefix   = "${local.name}-web-"
  image_id      = data.aws_ami.al2023.id
  instance_type = var.instance_type
  key_name      = aws_key_pair.bastion.key_name

  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2.arn
  }

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.web.id]
  }

  user_data = base64encode(templatefile("${path.module}/templates/web_userdata.sh.tpl", {
    internal_alb_dns = aws_lb.app_internal.dns_name
    region           = var.region
    repo_url         = var.app_repo_url
  }))

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${local.name}-Web-Server" }
  }

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }
}

resource "aws_autoscaling_group" "web" {
  name                      = "${local.name}-web-asg"
  min_size                  = var.web_asg.min
  desired_capacity          = var.web_asg.desired
  max_size                  = var.web_asg.max
  vpc_zone_identifier       = aws_subnet.public[*].id
  target_group_arns         = [aws_lb_target_group.web.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name}-Web-Server"
    propagate_at_launch = true
  }

  # Web instances proxy to the internal ALB, which must exist first.
  depends_on = [aws_lb.app_internal, aws_autoscaling_group.app]
}
