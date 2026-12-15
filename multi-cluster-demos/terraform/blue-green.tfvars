# Blue-green: two clusters in one region, joined by a transit gateway, each on
# its own OpenShift version so one can be upgraded while the other serves.
# See ../rosa-blue-green/README.md.
demo                    = "blue-green"
aws_region              = "eu-west-2"
connect_transit_gateway = true

clusters = {
  blue = {
    name              = "poc-andyr-blue"
    openshift_version = "4.22.12"
    vpc_cidr          = "10.10.0.0/16"
  }
  green = {
    name              = "poc-andyr-green"
    openshift_version = "4.22.12"
    vpc_cidr          = "10.20.0.0/16"
  }
}

# Example IAM role for a service account (IRSA), read with
# terraform output irsa_role_arns:
# irsa_roles = {
#   blue-s3-reader = {
#     cluster         = "blue"
#     role_name       = "s3-reader"
#     namespace       = "my-app"
#     service_account = "my-app"
#     policy_arns     = ["arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"]
#   }
# }
