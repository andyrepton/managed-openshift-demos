# GPU Capacity Test Scripts

Test GPU instance availability before provisioning clusters. Useful for finding which region/AZ actually has capacity for GPU workloads.

## AWS

```bash
# Test a specific instance type in a region
./test-gpu-capacity-aws.sh eu-west-2 g7e.2xlarge

# Test multiple instance types
./test-gpu-capacity-aws.sh us-east-1 g5.2xlarge g7e.2xlarge p5.4xlarge

# Discover and test all GPU types in a region (slow)
./test-gpu-capacity-aws.sh eu-central-1
```

Creates a temporary VPC, attempts to launch a real instance in each AZ, reports which AZs have capacity, then terminates and cleans up. Requires `aws` CLI with valid credentials.

## Google Cloud

```bash
# Test a specific machine type in a region (the project is required, since
# the gcloud default project may be a different one)
./test-gpu-capacity-gcp.sh <project> europe-west4 g2-standard-4

# Test multiple machine types
./test-gpu-capacity-gcp.sh <project> us-central1 g2-standard-4 g4-standard-48

# Discover and test every machine type with built-in GPUs in a region (slow)
./test-gpu-capacity-gcp.sh <project> europe-west4
```

Creates a temporary VPC and subnet, launches a real instance (no public IP) in
each zone that offers the type, reports which zones have capacity, deletes the
instance, then deletes the network. A quota check alone would not show a zone
stockout: on 2026-12-14 `g2-standard-4` was out of stock in every zone of
`europe-west4` and `us-central1` while the project had L4 quota. Types that
only boot from Hyperdisk (G4, for example) are retried with a
`hyperdisk-balanced` boot disk. A quota error is reported as `QUOTA LIMIT`,
which says nothing about capacity. N1 VMs with attached GPUs are not covered.
Requires `gcloud` with a valid login (`gcloud auth login`).

## Azure

```bash
# Test a specific VM size in a region
./test-gpu-capacity-azure.sh uksouth Standard_NC40ads_H100_v5

# Test multiple VM sizes
./test-gpu-capacity-azure.sh westeurope Standard_NC40ads_H100_v5 Standard_NV36ads_A10_v5

# Discover all GPU SKUs in a region
./test-gpu-capacity-azure.sh westeurope
```

Queries the Azure SKU API for availability and quota restrictions. Does not launch real VMs. Requires `az` CLI with valid login.
