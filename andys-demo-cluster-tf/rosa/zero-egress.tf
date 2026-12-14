# Zero egress (rosa_zero_egress): the cluster has no outbound internet path.
# Red Hat images come from an ECR mirror in the cluster's region, reached over
# the VPC endpoints below; the VPC gets no NAT gateway (vpc.tf).
#
# Zero egress needs a private cluster. Tested on 2026-12-14 with a public one:
# the nodes cannot reach the public ingress load balancer or the public API
# without NAT, and inside the VPC the OAuth server name does not resolve, so
# the ingress canary fails, the console never starts and the cluster never
# reports Available. A private cluster resolves the API, OAuth and the routes
# inside the VPC. The SSM bastion at the end of this file is the way in.

locals {
  zero_egress = var.zero_egress ? 1 : 0
  # Interface endpoints: images from ECR and STS for the operators'
  # short-lived credentials (the nodes), and the three SSM endpoints the
  # bastion's agent needs without internet access.
  zero_egress_interface_endpoints = var.zero_egress ? toset(["sts", "ecr.api", "ecr.dkr", "ssm", "ssmmessages", "ec2messages"]) : toset([])
}

data "aws_region" "current" {}

resource "terraform_data" "zero_egress_checks" {
  count = local.zero_egress
  lifecycle {
    precondition {
      condition     = var.create_vpc
      error_message = "rosa_zero_egress needs create_vpc = true: the VPC endpoints and the NAT-less VPC are created here."
    }
    precondition {
      condition     = var.private_cluster
      error_message = "rosa_zero_egress needs private_cluster = true: with a public API and ingress the cluster cannot reach its own load balancers or OAuth server and never becomes Available."
    }
  }
}

# Red Hat's order for zero egress: account roles first, then
# AmazonEC2ContainerRegistryReadOnly on the worker role, then the cluster, so
# new nodes can pull from ECR as they start. Without zero egress the
# rosa-hcp module creates the account roles itself (rosa-cluster.tf).
module "account_iam_resources" {
  count               = local.zero_egress
  source              = "terraform-redhat/rosa-hcp/rhcs//modules/account-iam-resources"
  version             = "1.7.5"
  account_role_prefix = local.cluster_name
}

resource "aws_iam_role_policy_attachment" "zero_egress_worker_ecr" {
  count      = local.zero_egress
  role       = "${local.cluster_name}-HCP-ROSA-Worker-Role"
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  depends_on = [module.account_iam_resources]
}

# The cluster takes its account role prefix from the attachment above when zero
# egress is on, so it waits for the attachment. The value is the same either
# way. A depends_on on the rosa-hcp module would do the same, but would also
# defer that module's data sources to apply time on every preset.
locals {
  account_role_prefix = var.zero_egress ? trimsuffix(aws_iam_role_policy_attachment.zero_egress_worker_ecr[0].role, "-HCP-ROSA-Worker-Role") : local.cluster_name
}

resource "aws_security_group" "zero_egress_endpoints" {
  count       = local.zero_egress
  name        = "${local.cluster_name}-zero-egress-endpoints"
  description = "VPC endpoints for a zero egress ROSA cluster: HTTPS from the VPC"
  vpc_id      = module.vpc[0].vpc_id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr_block]
  }
}

resource "aws_vpc_endpoint" "zero_egress_interface" {
  for_each            = local.zero_egress_interface_endpoints
  service_name        = "com.amazonaws.${data.aws_region.current.name}.${each.key}"
  vpc_id              = module.vpc[0].vpc_id
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = module.vpc[0].private_subnets
  security_group_ids  = [aws_security_group.zero_egress_endpoints[0].id]
  tags                = { Name = "${local.cluster_name}-${each.key}" }
}

# ECR image layers are stored in S3.
resource "aws_vpc_endpoint" "zero_egress_s3" {
  count             = local.zero_egress
  service_name      = "com.amazonaws.${data.aws_region.current.name}.s3"
  vpc_id            = module.vpc[0].vpc_id
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc[0].private_route_table_ids
  tags              = { Name = "${local.cluster_name}-s3" }
}

# SSM bastion: the way into the private cluster. No public IP, no inbound
# rules, no SSH key; reached with AWS SSM Session Manager. It runs Squid
# (installed at boot from the Amazon Linux repositories, which are served from
# S3 through the gateway endpoint above). An SSM port-forward to port 3128
# then lets oc and a browser on your laptop reach the API, OAuth server and
# console names, which only resolve inside the VPC. See the README.

data "aws_ssm_parameter" "zero_egress_bastion_ami" {
  count = local.zero_egress
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_iam_role" "zero_egress_bastion" {
  count = local.zero_egress
  name  = "${local.cluster_name}-zero-egress-bastion"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "zero_egress_bastion_ssm" {
  count      = local.zero_egress
  role       = aws_iam_role.zero_egress_bastion[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "zero_egress_bastion" {
  count = local.zero_egress
  name  = "${local.cluster_name}-zero-egress-bastion"
  role  = aws_iam_role.zero_egress_bastion[0].name
}

resource "aws_security_group" "zero_egress_bastion" {
  count       = local.zero_egress
  name        = "${local.cluster_name}-zero-egress-bastion"
  description = "SSM bastion for a zero egress ROSA cluster: no inbound, outbound only inside the VPC and to S3"
  vpc_id      = module.vpc[0].vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr_block]
  }

  # The S3 gateway endpoint is reached through its AWS prefix list, not the
  # VPC CIDR (Amazon Linux repositories).
  egress {
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [aws_vpc_endpoint.zero_egress_s3[0].prefix_list_id]
  }
}

resource "aws_instance" "zero_egress_bastion" {
  count                       = local.zero_egress
  ami                         = data.aws_ssm_parameter.zero_egress_bastion_ami[0].value
  instance_type               = "t3.small"
  subnet_id                   = module.vpc[0].private_subnets[0]
  associate_public_ip_address = false
  iam_instance_profile        = aws_iam_instance_profile.zero_egress_bastion[0].name
  vpc_security_group_ids      = [aws_security_group.zero_egress_bastion[0].id]
  user_data                   = <<-EOT
    #!/bin/bash
    dnf install -y squid
    systemctl enable --now squid
  EOT

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "${local.cluster_name}-zero-egress-bastion" }

  depends_on = [aws_vpc_endpoint.zero_egress_interface, aws_vpc_endpoint.zero_egress_s3]

  lifecycle {
    ignore_changes = [ami]
  }
}

output "zero_egress_bastion_id" {
  value       = var.zero_egress ? aws_instance.zero_egress_bastion[0].id : null
  description = "Instance ID of the SSM bastion of a zero egress cluster."
}
