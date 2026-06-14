resource "aws_db_subnet_group" "main" {
  name       = "rds-${local.name}-subnet-group"
  subnet_ids = aws_subnet.db[*].id
  tags       = { Name = "${local.name}-subnet-group" }
}

resource "aws_db_instance" "mysql" {
  identifier     = "my3tierdb"
  engine         = "mysql"
  engine_version = "8.0"
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name
  username = var.db_username
  password = var.db_password

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period = 0
  skip_final_snapshot     = true
  deletion_protection     = false

  tags = { Name = "my3tierdb" }
}
