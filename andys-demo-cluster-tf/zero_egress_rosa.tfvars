# ROSA HCP with zero egress: the cluster has no outbound internet path. Red Hat
# images come from an ECR mirror in the cluster's region over VPC endpoints,
# and the VPC has no NAT gateway. The cluster is private (zero egress needs
# it); an SSM bastion with a proxy is the way in from your laptop (see the
# README). Give the cluster your own name with -var rosa_cluster_name=<name>.
#
# Base cluster only: the AI, LokiStack, BGP and other add-ons need images or
# downloads from the internet, so they stay off here.
create_vpc       = true
private_cluster  = true
multi_az         = true
rosa_zero_egress = true

deploy_ai_machine_pool        = false
deploy_graviton_machine_pool  = false
deploy_lokistack_machine_pool = false
deploy_virt_machine_pool      = false
deploy_cloudwatch_logging     = false

rosa_cluster_name = "poc-andyr1"

create_aro  = false
create_rosa = true
