module "rosa-lokistack-machine-pool" {
  source  = "terraform-redhat/rosa-hcp/rhcs//modules/machine-pool"
  version = "1.6.3"

  # ROSA HCP caps machine pool names at 15 characters. Keep <cluster>-loki
  # when it fits, so existing pools are not replaced.
  cluster_id        = var.cluster_id
  name              = length("${var.cluster_name}-loki") <= 15 ? "${var.cluster_name}-loki" : "loki"
  openshift_version = var.openshift_version

  aws_node_pool = {
    instance_type = "m5.4xlarge"
    tags          = var.tags
  }

  # The LokiStack manifests (demo-openshift-logging, demo-hybrid-logging)
  # select these nodes with node_type: lokistack. Label only, no taint, so
  # the log collector and other DaemonSets still run here.
  labels = { node_type = "lokistack" }

  subnet_id = var.subnet_id
  autoscaling = {
    enabled      = false
    min_replicas = null
    max_replicas = null
  }
  replicas = 2
}

data "aws_caller_identity" "current" {}
data "rhcs_cluster_rosa_hcp" "cluster" {
  id = var.cluster_id
}

locals {
  oidc_id = replace(data.rhcs_cluster_rosa_hcp.cluster.sts.oidc_endpoint_url, "https://", "")
}

data "aws_iam_policy_document" "lokistack-oidc" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    effect  = "Allow"

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_id}:sub"
      values   = ["system:serviceaccount:openshift-logging:logging-loki"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_id}:aud"
      values   = ["openshift"]
    }

    principals {
      identifiers = [
        "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${local.oidc_id}"
      ]
      type = "Federated"
    }
  }
}

resource "aws_s3_bucket" "loki-data" {
  bucket = "${var.cluster_name}-lokistack-storage"
}

resource "aws_s3_bucket_versioning" "loki-data" {
  bucket = aws_s3_bucket.loki-data.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "loki-data" {
  bucket = aws_s3_bucket.loki-data.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "loki-data" {
  bucket                  = aws_s3_bucket.loki-data.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "grant-access" {
  bucket = aws_s3_bucket.loki-data.id
  policy = jsonencode({
    Version : "2012-10-17",
    Statement : [
      {
        Sid : "Statement1",
        Effect : "Allow",
        Principal : {
          AWS : aws_iam_role.loki.arn
        },
        Action : [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ],
        Resource : [
          aws_s3_bucket.loki-data.arn,
          "${aws_s3_bucket.loki-data.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role" "loki" {
  name               = "${var.cluster_name}-lokistack-access-role"
  assume_role_policy = data.aws_iam_policy_document.lokistack-oidc.json

  inline_policy {}
}

resource "aws_iam_policy" "loki" {
  name        = "${var.cluster_name}-lokistack-access-policy"
  path        = "/"
  description = "Allows Loki to access bucket"

  policy = jsonencode({
    Version : "2012-10-17",
    Statement : [
      {
        Effect : "Allow",
        Action : [
          "s3:ListBucket",
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject"
        ],
        Resource : [
          aws_s3_bucket.loki-data.arn,
          "${aws_s3_bucket.loki-data.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "loki-attach" {
  role       = aws_iam_role.loki.name
  policy_arn = aws_iam_policy.loki.arn
}

output "bucket_name" {
  value       = aws_s3_bucket.loki-data.bucket
  description = "S3 bucket LokiStack stores logs in."
}

output "iam_role_arn" {
  value       = aws_iam_role.loki.arn
  description = "IAM role the logging-loki ServiceAccount assumes (audience openshift)."
}
