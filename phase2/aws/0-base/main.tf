terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-southeast-2"

  default_tags {
    tags = {
      "umccr:Stack" = local.stack_name
      "umccr:Environment" : "onboarding",
      "umccr:Creator" = "Terraform"
    }
  }

}

locals {
  stack_name = "ipv6-exploration-base"
}

variable "source_bucket_name" {
  type        = string
  description = "Name of the S3 bucket containing source data for transfers"
  default     = "ipv6-exploration-042906701326-ap-southeast-2"
}

# ── VPC ──────────────────────────────────────────────────────────────────────

resource "aws_vpc" "ipv6_test" {
  cidr_block                       = "10.0.0.0/16"
  assign_generated_ipv6_cidr_block = true # AWS assigns a /56

  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${local.stack_name}-vpc" }
}

# ── GATEWAYS ─────────────────────────────────────────────────────────────────

# Internet Gateway (needed for IPv4 SSM access to the instance)
# TODO: technically not needed
#       - investigate VPC Endpoint for SSM or similar
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.ipv6_test.id
  tags   = { Name = "${local.stack_name}-igw" }
}

# Egress-Only Internet Gateway — IPv6 outbound only, no inbound
resource "aws_egress_only_internet_gateway" "eigw" {
  vpc_id = aws_vpc.ipv6_test.id
  tags   = { Name = "${local.stack_name}-eigw" }
}

# ── SUBNET ───────────────────────────────────────────────────────────────────

resource "aws_subnet" "ipv6_egress" {
  vpc_id     = aws_vpc.ipv6_test.id
  cidr_block = "10.0.1.0/24"

  # Carve a /64 from the VPC's /56 — required for IPv6 on a subnet
  ipv6_cidr_block                 = cidrsubnet(aws_vpc.ipv6_test.ipv6_cidr_block, 8, 1)
  assign_ipv6_address_on_creation = true

  # No public IPv4 — instances won't get a public IPv4 address
  map_public_ip_on_launch = false

  availability_zone = "ap-southeast-2a"

  tags = { Name = "${local.stack_name}-ipv6-egress-only" }
}

# ── ROUTE TABLE ──────────────────────────────────────────────────────────────

resource "aws_route_table" "ipv6_egress" {
  vpc_id = aws_vpc.ipv6_test.id

  # IPv4 default route to IGW — needed so SSM can reach instance metadata
  # (IMDSv2 uses 169.254.169.254, which is IPv4 link-local)
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  # IPv6 default route via EIGW — all outbound IPv6 goes here, no inbound
  route {
    ipv6_cidr_block        = "::/0"
    egress_only_gateway_id = aws_egress_only_internet_gateway.eigw.id
  }

  tags = { Name = "${local.stack_name}-ipv6-egress-only" }
}

resource "aws_route_table_association" "ipv6_egress" {
  subnet_id      = aws_subnet.ipv6_egress.id
  route_table_id = aws_route_table.ipv6_egress.id
}

# ── SECURITY GROUP ───────────────────────────────────────────────────────────

resource "aws_security_group" "worker" {
  name   = "${local.stack_name}-worker"
  vpc_id = aws_vpc.ipv6_test.id

  # Inbound HTTPS from within the VPC — required for the SSM VPC endpoint ENIs
  # (the endpoint's SG must allow inbound 443 from the instance connecting to it)
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.ipv6_test.cidr_block]
  }

  # Outbound IPv4 (for IMDS and SSM endpoints)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Outbound IPv6 (for S3 and GCS transfers)
  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = { Name = "${local.stack_name}-ipv6-worker" }
}

# ── VPC ENDPOINTS (SSM) ──────────────────────────────────────────────────────

# Interface endpoints so the SSM agent can reach AWS APIs without a public IP or NAT.
# private_dns_enabled means the agent resolves the regional endpoint names to these
# private IPs automatically — no config changes needed on the instance.
resource "aws_vpc_endpoint" "ssm" {
  for_each = toset([
    "com.amazonaws.ap-southeast-2.ssm",
    "com.amazonaws.ap-southeast-2.ssmmessages",
    "com.amazonaws.ap-southeast-2.ec2messages",
  ])

  vpc_id              = aws_vpc.ipv6_test.id
  service_name        = each.value
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.ipv6_egress.id]
  security_group_ids  = [aws_security_group.worker.id]
  private_dns_enabled = true

  tags = { Name = "${local.stack_name}-${split(".", each.value)[3]}" }
}

# ── IAM ROLE FOR EC2 (SSM + S3) ──────────────────────────────────────────────

resource "aws_iam_role" "worker" {
  name = "${local.stack_name}-worker"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# SSM so we can shell in without SSH or a bastion
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.worker.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Full S3 read only
resource "aws_iam_role_policy_attachment" "s3_read_only" {
  role       = aws_iam_role.worker.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}


# Read access to your source S3 bucket
resource "aws_iam_role_policy" "s3_read" {
  role = aws_iam_role.worker.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:GetBucketLocation",
        "s3:ListBucket",
        "s3:List*"
      ]
      Resource = [
        "arn:aws:s3:::${var.source_bucket_name}",
        "arn:aws:s3:::${var.source_bucket_name}/*"
      ]
    }]
    })
}

resource "aws_iam_instance_profile" "worker" {
  name = "${local.stack_name}-worker"
  role = aws_iam_role.worker.name
}

# ── OUTPUTS ──────────────────────────────────────────────────────────────────

output "subnet_id" {
  value       = aws_subnet.ipv6_egress.id
  description = "ID of the IPv6 egress subnet — used by the worker stack"
}

output "security_group_id" {
  value       = aws_security_group.worker.id
  description = "ID of the worker security group — used by the worker stack"
}

output "instance_profile_name" {
  value       = aws_iam_instance_profile.worker.name
  description = "IAM instance profile name — used by the worker stack"
}

output "vpc_ipv6_cidr" {
  value = aws_vpc.ipv6_test.ipv6_cidr_block
}
