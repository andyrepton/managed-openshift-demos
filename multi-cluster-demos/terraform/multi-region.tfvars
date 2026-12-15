# Multi-region: one cluster in each of two regions, for
# ../../demo-multi-region-rosa (Route 53 and Global Accelerator in front).
demo             = "multi-region"
aws_region       = "eu-west-1"
secondary_region = "eu-central-1"

clusters = {
  west = {
    name              = "poc-andyr-1"
    openshift_version = "4.22.12"
    vpc_cidr          = "10.10.0.0/16"
  }
  central = {
    name              = "poc-andyr-2"
    openshift_version = "4.22.12"
    vpc_cidr          = "10.20.0.0/16"
    secondary_region  = true
  }
}
