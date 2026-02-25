############################################
# Locals (naming convention: jalen-*)
############################################
locals {
  name_prefix = var.project_name
}

############################################
# VPC + Internet Gateway
############################################

# Explanation: jalen needs a hyperlane—this VPC is the Millennium Falcon’s flight corridor.
resource "aws_vpc" "jalen_vpc01" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-vpc01"
  }
}

# Explanation: Even Wookiees need to reach the wider galaxy—IGW is your door to the public internet.
resource "aws_internet_gateway" "jalen_igw01" {
  vpc_id = aws_vpc.jalen_vpc01.id

  tags = {
    Name = "${local.name_prefix}-igw01"
  }
}

############################################
# Subnets (Public + Private)
############################################

# Explanation: Public subnets are like docking bays—ships can land directly from space (internet).
resource "aws_subnet" "jalen_public_subnets" {
  count                   = length(var.public_subnet_cidrs)
  vpc_id                  = aws_vpc.jalen_vpc01.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "${local.name_prefix}-public-subnet0${count.index + 1}"
  }
}

# Explanation: Private subnets are the hidden Rebel base—no direct access from the internet.
resource "aws_subnet" "jalen_private_subnets" {
  count             = length(var.private_subnet_cidrs)
  vpc_id            = aws_vpc.jalen_vpc01.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.azs[count.index]

  tags = {
    Name = "${local.name_prefix}-private-subnet0${count.index + 1}"
  }
}

############################################
# NAT Gateway + EIP
############################################

# Explanation: jalen wants the private base to call home—EIP gives the NAT a stable “holonet address.”
resource "aws_eip" "jalen_nat_eip01" {
  domain = "vpc"

  tags = {
    Name = "${local.name_prefix}-nat-eip01"
  }
}

# Explanation: NAT is jalen’s smuggler tunnel—private subnets can reach out without being seen.
resource "aws_nat_gateway" "jalen_nat01" {
  allocation_id = aws_eip.jalen_nat_eip01.id
  subnet_id     = aws_subnet.jalen_public_subnets[0].id # NAT in a public subnet

  tags = {
    Name = "${local.name_prefix}-nat01"
  }

  depends_on = [aws_internet_gateway.jalen_igw01]
}

############################################
# Routing (Public + Private Route Tables)
############################################

resource "aws_route_table" "jalen_public_rt01" {
  vpc_id = aws_vpc.jalen_vpc01.id

  tags = {
    Name = "${local.name_prefix}-public-rt01"
  }
}

resource "aws_route" "jalen_public_default_route" {
  route_table_id         = aws_route_table.jalen_public_rt01.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.jalen_igw01.id
}

resource "aws_route_table_association" "jalen_public_rta" {
  count          = length(aws_subnet.jalen_public_subnets)
  subnet_id      = aws_subnet.jalen_public_subnets[count.index].id
  route_table_id = aws_route_table.jalen_public_rt01.id
}

resource "aws_route_table" "jalen_private_rt01" {
  vpc_id = aws_vpc.jalen_vpc01.id

  tags = {
    Name = "${local.name_prefix}-private-rt01"
  }
}

resource "aws_route" "jalen_private_default_route" {
  route_table_id         = aws_route_table.jalen_private_rt01.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.jalen_nat01.id
}

resource "aws_route_table_association" "jalen_private_rta" {
  count          = length(aws_subnet.jalen_private_subnets)
  subnet_id      = aws_subnet.jalen_private_subnets[count.index].id
  route_table_id = aws_route_table.jalen_private_rt01.id
}

############################################
# Security Groups (EC2 + RDS)
############################################

resource "aws_security_group" "jalen_ec2_sg01" {
  name        = "${local.name_prefix}-ec2-sg01"
  description = "EC2 app security group"
  vpc_id      = aws_vpc.jalen_vpc01.id

  tags = {
    Name = "${local.name_prefix}-ec2-sg01"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_http_ec2" {
  security_group_id = aws_security_group.jalen_ec2_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "allow_ssh_ec2" {
  security_group_id = aws_security_group.jalen_ec2_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  ip_protocol       = "tcp"
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_ec2" {
  security_group_id = aws_security_group.jalen_ec2_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all ports
}



  # TODO: student adds inbound rules (HTTP 80, SSH 22 from their IP)
  # TODO: student ensures outbound allows DB port to RDS SG (or allow all outbound)

resource "aws_security_group" "jalen_rds_sg01" {
  name        = "${local.name_prefix}-rds-sg01"
  description = "RDS security group"
  vpc_id      = aws_vpc.jalen_vpc01.id

  # TODO: student adds inbound MySQL 3306 from aws_security_group.jalen_ec2_sg01.id

  tags = {
    Name = "${local.name_prefix}-rds-sg01"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_http_rds" {
  security_group_id = aws_security_group.jalen_rds_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 3306
  ip_protocol       = "tcp"
  to_port           = 3306
}

resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_rds" {
  security_group_id = aws_security_group.jalen_rds_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all ports
}

#####################

resource "aws_security_group" "jalen_alb_sg01" {
  name        = "${local.name_prefix}-alb-sg01"
  description = "alb security group"
  vpc_id      = aws_vpc.jalen_vpc01.id

  tags = {
    Name = "${local.name_prefix}-alb-sg01"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_http_alb" {
  security_group_id = aws_security_group.jalen_alb_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "allow_https_alb" {
  security_group_id = aws_security_group.jalen_alb_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  ip_protocol       = "tcp"
  to_port           = 443
}
resource "aws_vpc_security_group_ingress_rule" "allow_ssh_alb" {
  security_group_id = aws_security_group.jalen_alb_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  ip_protocol       = "tcp"
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_alb" {
  security_group_id = aws_security_group.jalen_alb_sg01.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all ports
}


############################################
# RDS Subnet Group
############################################

resource "aws_db_subnet_group" "jalen_rds_subnet_group01" {
  name       = "${local.name_prefix}-rds-subnet-group01"
  subnet_ids = aws_subnet.jalen_private_subnets[*].id

  tags = {
    Name = "${local.name_prefix}-rds-subnet-group01"
  }
}

############################################
# RDS Instance (MySQL)
############################################

resource "aws_db_instance" "jalen_rds01" {
  identifier             = "${local.name_prefix}-rds01"
  engine                 = var.db_engine
  instance_class         = var.db_instance_class
  allocated_storage      = 20
  db_name                = var.db_name
  username               = var.db_username
  password               = var.db_password

  db_subnet_group_name   = aws_db_subnet_group.jalen_rds_subnet_group01.name
  vpc_security_group_ids = [aws_security_group.jalen_rds_sg01.id]

  publicly_accessible    = false
  skip_final_snapshot    = true
  multi_az               = true  
  backup_retention_period = 7  

  monitoring_interval    = 1
  monitoring_role_arn    = aws_iam_role.rds_monitoring_role.arn

    enabled_cloudwatch_logs_exports = [
    "audit",
    "error",
    "general",
    "iam-db-auth-error",
    "slowquery",
  ]

  # TODO: student sets multi_az / backups / monitoring as stretch goals

  tags = {
    Name = "${local.name_prefix}-rds01"
  }
}

############################################
# IAM Role + Instance Profile for EC2
############################################

resource "aws_iam_role" "jalen_ec2_role01" {
  name = "${local.name_prefix}-ec2-role01"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "jalen_waf_attach" {
  role       = aws_iam_role.jalen_ec2_role01.name
  policy_arn  = "arn:aws:iam::905418326087:policy/ReadWebACL"
}

resource "aws_iam_role_policy_attachment" "jalen_cf_attach" {
  role       = aws_iam_role.jalen_ec2_role01.name
  policy_arn  = "arn:aws:iam::905418326087:policy/CloudFrontGetDistribution"
}

resource "aws_iam_role_policy_attachment" "jalen_ec2_ssm_attach" {
  role       = aws_iam_role.jalen_ec2_role01.name
  policy_arn  = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "jalen_ec2_secrets_attach" {
  role      = aws_iam_role.jalen_ec2_role01.name
  policy_arn = "arn:aws:iam::aws:policy/SecretsManagerReadWrite" # TODO: student replaces w/ least privilege
}

resource "aws_iam_role_policy_attachment" "jalen_ec2_cw_attach" {
  role      = aws_iam_role.jalen_ec2_role01.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "jalen_instance_profile01" {
  name = "${local.name_prefix}-instance-profile01"
  role = aws_iam_role.jalen_ec2_role01.name
}

resource "aws_iam_role" "rds_monitoring_role" {
  name = "rds-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "monitoring.rds.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring_role_attachment" {
  role       = aws_iam_role.rds_monitoring_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}


############################################
# EC2 Instance (App Host)
############################################

resource "aws_instance" "jalen_ec201" {
  ami                    = var.ec2_ami_id
  instance_type           = var.ec2_instance_type
  subnet_id               = aws_subnet.jalen_public_subnets[0].id
  vpc_security_group_ids  = [aws_security_group.jalen_ec2_sg01.id]
  iam_instance_profile    = aws_iam_instance_profile.jalen_instance_profile01.name

  user_data = file("${path.module}/user_data.sh")
  key_name  = "newkey"

  tags = {
    Name = "${local.name_prefix}-ec201"
  }
}

############################################
# Parameter Store (SSM Parameters)
############################################

resource "aws_ssm_parameter" "jalen_db_endpoint_param" {
  name  = "/lab/db/endpoint"
  type  = "String"
  value = aws_db_instance.jalen_rds01.address

  tags = {
    Name = "${local.name_prefix}-param-db-endpoint"
  }
}

resource "aws_ssm_parameter" "jalen_db_port_param" {
  name  = "/lab/db/port"
  type  = "String"
  value = tostring(aws_db_instance.jalen_rds01.port)

  tags = {
    Name = "${local.name_prefix}-param-db-port"
  }
}

resource "aws_ssm_parameter" "jalen_db_name_param" {
  name  = "/lab/db/name"
  type  = "String"
  value = var.db_name

  tags = {
    Name = "${local.name_prefix}-param-db-name"
  }
}

############################################
# Secrets Manager (DB Credentials)
############################################

resource "aws_secretsmanager_secret" "jalen_db_secret01" {
  name = "${local.name_prefix}/rds/mysql"
}

resource "aws_secretsmanager_secret_version" "jalen_db_secret_version01" {
  secret_id = aws_secretsmanager_secret.jalen_db_secret01.id

  secret_string = jsonencode({
    username = var.db_username
    password = var.db_password
    host     = aws_db_instance.jalen_rds01.address
    port     = aws_db_instance.jalen_rds01.port
    dbname   = var.db_name
  })
}

############################################
# CloudWatch Logs (Log Group)
############################################

# Explanation: When the Falcon is on fire, logs tell you *which* wire sparked—ship them centrally.
resource "aws_cloudwatch_log_group" "jalen_log_group01" {
  name              = "/aws/ec2/${local.name_prefix}-rds-app"
  retention_in_days = 7

  tags = {
    Name = "${local.name_prefix}-log-group01"
  }
}

############################################
# Custom Metric + Alarm (Skeleton)
############################################

# Explanation: Metrics are jalen’s growls—when they spike, something is wrong.
# NOTE: Students must emit the metric from app/agent; this just declares the alarm.
resource "aws_cloudwatch_metric_alarm" "jalen_db_alarm01" {
  alarm_name          = "${local.name_prefix}-db-connection-failure"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "DBConnectionErrors"
  namespace           = "Lab/RDSApp"
  period              = 300
  statistic           = "Sum"
  threshold           = 1

  alarm_actions       = [aws_sns_topic.jalen_sns_topic01.arn]

  tags = {
    Name = "${local.name_prefix}-alarm-db-fail"
  }
}

############################################
# SNS (PagerDuty simulation)
############################################

# Explanation: SNS is the distress beacon—when the DB dies, the galaxy (your inbox) must hear about it.
resource "aws_sns_topic" "jalen_sns_topic01" {
  name = "${local.name_prefix}-db-incidents"
}

# Explanation: Email subscription = “poor man’s PagerDuty”—still enough to wake you up at 3AM.
resource "aws_sns_topic_subscription" "jalen_sns_sub01" {
  topic_arn = aws_sns_topic.jalen_sns_topic01.arn
  protocol  = "email"
  endpoint  = var.sns_email_endpoint
}



