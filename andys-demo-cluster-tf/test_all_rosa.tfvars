# All-in-one ROSA cluster for testing many demos on one build: GPUs for the
# AI demos, plus the Graviton, LokiStack and metal (virt) pools, BGP, and the
# IAM roles for CloudWatch, ACK S3 and AutoNode. Costly: use it for test runs,
# not for a single demo. Run the GPU capacity script first; the GPU pool's AZ
# is ai_gpu_subnet_index (0 = a, 1 = b, 2 = c), the other pools use subnet 0.
# Give the cluster your own name with -var rosa_cluster_name=<name>. The
# full testing run (what to start in parallel, teardown order) is in
# TESTING.md.
create_vpc                    = true
aws_region                    = "eu-west-2"
private_cluster               = false
rosa_cluster_name             = "poc-andyr1"

deploy_ai_machine_pool        = true
ai_gpu_instance_type          = "g7e.2xlarge"
ai_gpu_replicas               = 3
ai_gpu_subnet_index           = 2

deploy_graviton_machine_pool  = true
deploy_lokistack_machine_pool = true
deploy_virt_machine_pool      = true
deploy_bgp                    = true
deploy_cloudwatch_logging     = true
deploy_cloudwatch_metrics     = true
deploy_ack_s3                 = true
deploy_autonode               = true

create_aro     = false
create_aro_hcp = false
create_osd     = false
create_rosa    = true
