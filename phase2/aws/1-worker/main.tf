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
      "umccr:Stack"       = local.stack_name
      "umccr:Environment" = "onboarding"
      "umccr:Creator"     = "Terraform"
    }
  }
}

locals {
  stack_name = "ipv6-exploration-worker"
}

# ── BASE STACK REFERENCES ─────────────────────────────────────────────────────

data "terraform_remote_state" "base" {
  backend = "local"

  config = {
    path = "../0-base/terraform.tfstate"
  }
}

# ── EC2 INSTANCE ─────────────────────────────────────────────────────────────

# Latest Amazon Linux 2023 AMI
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "worker" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.small"
  subnet_id              = data.terraform_remote_state.base.outputs.subnet_id
  vpc_security_group_ids = [data.terraform_remote_state.base.outputs.security_group_id]
  iam_instance_profile   = data.terraform_remote_state.base.outputs.instance_profile_name

  # No public IPv4 — we access via SSM
  associate_public_ip_address = false

  # Ensure IPv6 address is assigned
  ipv6_address_count = 1

  user_data = <<-EOF
    #!/bin/bash
    curl https://rclone.org/install.sh | sudo bash
  EOF

  tags = { Name = "${local.stack_name}-instance" }
}

# ── OUTPUTS ──────────────────────────────────────────────────────────────────

output "instance_id" {
  value = aws_instance.worker.id
}

output "instance_ipv6" {
  value = aws_instance.worker.ipv6_addresses
}
