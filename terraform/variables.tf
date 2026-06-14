variable "region" {
  description = "AWS region (Mumbai, matching the original build)"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Name prefix for all resources"
  type        = string
  default     = "3tier-project"
}

variable "vpc_cidr" {
  description = "CIDR for the VPC"
  type        = string
  default     = "192.168.0.0/16"
}

# --- DNS / TLS ---
variable "domain_name" {
  description = "Root domain that already exists as a Route53 public hosted zone"
  type        = string
  default     = "pravincloud.click"
}

variable "subdomain" {
  description = "Subdomain to expose the app on (final URL = https://<subdomain>.<domain_name>)"
  type        = string
  default     = "boom"
}

# --- Database ---
variable "db_username" {
  description = "RDS master username"
  type        = string
  default     = "admin"
}

variable "db_password" {
  description = "RDS master password (supplied via TF_VAR_db_password / GitHub secret)"
  type        = string
  sensitive   = true
}

variable "db_name" {
  description = "Initial database name created on the RDS instance"
  type        = string
  default     = "webappdb"
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

# --- Compute ---
variable "instance_type" {
  type    = string
  default = "t2.micro"
}

variable "app_asg" {
  description = "App tier ASG sizing"
  type        = object({ min = number, desired = number, max = number })
  default     = { min = 2, desired = 2, max = 4 }
}

variable "web_asg" {
  description = "Web tier ASG sizing"
  type        = object({ min = number, desired = number, max = number })
  default     = { min = 2, desired = 2, max = 4 }
}

variable "app_port" {
  description = "Port the Node.js app listens on"
  type        = number
  default     = 4000
}

# GitHub repo holding the application-code (app-tier, web-tier, nginx.conf)
variable "app_repo_url" {
  type    = string
  default = "https://github.com/ReyazShaik/3tier-app-deployment-aws.git"
}

# --- Bastion ---
variable "bastion_allowed_cidr" {
  description = "CIDR allowed to SSH into the bastion. Set to <your-ip>/32 for security."
  type        = string
  default     = "0.0.0.0/0"
}

variable "bastion_instance_type" {
  type    = string
  default = "t2.micro"
}

locals {
  name = var.project_name
  azs  = slice(data.aws_availability_zones.available.names, 0, 2)
  fqdn = "${var.subdomain}.${var.domain_name}"

  # /16 split into /24s
  public_subnet_cidrs = ["192.168.0.0/24", "192.168.1.0/24"]
  app_subnet_cidrs    = ["192.168.2.0/24", "192.168.3.0/24"] # APP1, APP2
  db_subnet_cidrs     = ["192.168.4.0/24", "192.168.5.0/24"] # DB1, DB2
}
