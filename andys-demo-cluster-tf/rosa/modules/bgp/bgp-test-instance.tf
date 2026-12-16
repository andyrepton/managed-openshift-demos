# Optional EC2 instance in the cluster's VPC for demo-bgp-on-rosa's
# reachability check: the VMs' CUDN addresses are routed in the VPC by the
# Route Server, so an instance here reaches them directly. Reached with AWS
# SSM (no SSH key, no inbound rules); it uses the VPC's NAT gateway for the
# SSM endpoints. Off by default (deploy_test_instance).

data "aws_ssm_parameter" "test_instance_ami" {
  count = var.deploy_test_instance ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_iam_role" "test_instance" {
  count = var.deploy_test_instance ? 1 : 0
  name  = "${var.cluster_name}-bgp-test-instance"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "test_instance_ssm" {
  count      = var.deploy_test_instance ? 1 : 0
  role       = aws_iam_role.test_instance[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "test_instance" {
  count = var.deploy_test_instance ? 1 : 0
  name  = "${var.cluster_name}-bgp-test-instance"
  role  = aws_iam_role.test_instance[0].name
}

resource "aws_security_group" "test_instance" {
  count       = var.deploy_test_instance ? 1 : 0
  name        = "${var.cluster_name}-bgp-test-instance"
  description = "BGP test instance: no inbound, all outbound"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "test_instance" {
  count                       = var.deploy_test_instance ? 1 : 0
  ami                         = data.aws_ssm_parameter.test_instance_ami[0].value
  instance_type               = "t3.micro"
  subnet_id                   = var.private_subnets[0]
  associate_public_ip_address = false
  iam_instance_profile        = aws_iam_instance_profile.test_instance[0].name
  vpc_security_group_ids      = [aws_security_group.test_instance[0].id]

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "${var.cluster_name}-bgp-test-instance" }

  lifecycle {
    ignore_changes = [ami]
  }
}

output "test_instance_id" {
  value       = var.deploy_test_instance ? aws_instance.test_instance[0].id : null
  description = "Instance ID of the BGP test instance, for aws ssm send-command."
}
