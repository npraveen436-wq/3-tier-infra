# ---------------------------------------------------------------------------
# Bastion / Jump host
# ---------------------------------------------------------------------------
# NOTE: the instance role already grants SSM Session Manager, so you can also
# connect to private instances without SSH at all. The bastion below is the
# classic key-based path into the private app servers and RDS.

resource "aws_security_group" "bastion" {
  name        = "${local.name}-Bastion-SG"
  description = "Bastion - SSH from allowed CIDR"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.bastion_allowed_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${local.name}-Bastion-SG" }
}

# Generate a key pair and stash the private key in SSM Parameter Store
# (SecureString) so you can retrieve it securely after the CI run.
resource "tls_private_key" "bastion" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "bastion" {
  key_name   = "${local.name}-bastion-key"
  public_key = tls_private_key.bastion.public_key_openssh
}

resource "aws_ssm_parameter" "bastion_key" {
  name        = "/${local.name}/bastion/private-key"
  description = "Private SSH key for the bastion host"
  type        = "SecureString"
  value       = tls_private_key.bastion.private_key_pem
  tags        = { Name = "${local.name}-bastion-key" }
}

resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.bastion_instance_type
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.bastion.id]
  key_name                    = aws_key_pair.bastion.key_name
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.ec2.name

  # MySQL client so you can reach RDS straight from the bastion
  user_data = <<-EOF
    #!/bin/bash
    dnf install -y mariadb105
  EOF

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = { Name = "${local.name}-bastion" }
}
