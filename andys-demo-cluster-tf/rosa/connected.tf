# Traffic from the VPCs of other clusters (connected_cidrs), for clusters
# joined by a transit gateway or peering (multi-cluster-demos/terraform).
# ROSA's own worker security group only allows the cluster's own VPC, so
# without this group the routes work but the traffic is dropped. ROSA only
# takes extra worker security groups when the cluster is created.

resource "aws_security_group" "connected" {
  count       = var.create_vpc && length(var.connected_cidrs) > 0 ? 1 : 0
  name        = "${local.cluster_name}-connected"
  description = "Traffic from the VPCs of connected clusters"
  vpc_id      = module.vpc[0].vpc_id

  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = var.connected_cidrs
  }
}
