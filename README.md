# Managed OpenShift Demos

This repository provides a collection of "solution-based" demonstrations for Managed OpenShift environments (ROSA and ARO).

In a managed environment, the cloud provider and Red Hat handle the cluster's lifecycle. These demos focus on what you can build **on top** of the platform once the operational burden of the infrastructure is removed.

-----

## Demo Categories

### Infrastructure & Scaling

* **[AutoNode on ROSA](./demo-autonode-on-rosa):** Karpenter-based dynamic node provisioning for ROSA HCP.
* **[Graviton on ROSA](./demo-graviton-on-rosa):** Multi-architecture builds and ARM64/Graviton node deployment.
* **[Compliance Scanning](./demo-openshift-compliance):** Scan worker nodes against CIS or PCI-DSS 4.0 with the Compliance Operator and read the results per check and per node.
* **[Multi-Region ROSA](./demo-multi-region-rosa):** Multi-region failover with Route53 and Global Accelerator.
* **[Stretched Layer 2 onto ROSA](./demo-stretched-layer2-onto-rosa):** Bridge factory-floor L2 protocols to VMs on ROSA via VXLAN/VPN.
* **[BGP Direct Routing on ROSA HCP](./demo-bgp-on-rosa):** Advertise pod and VM networks directly to the physical fabric with BGP.
* **[BGP Direct Routing and OpenShift Virtualization on ARO](./demo-bgp-on-aro):** Reach a VM on ARO at its own IP from a peered VNet, with no NAT or load balancer.
* **[BGP Cloud Connector](./bgp-cloud-connector):** Installs the BGP Cloud Connector operator. Prerequisite for the BGP demos.
* **[ROSA HCP with Zero Egress](./andys-demo-cluster-tf#rosa-hcp-with-zero-egress):** A preset of the shared Terraform for a ROSA HCP cluster with no outbound internet path: Red Hat images come from the regional ECR mirror over VPC endpoints.
* **[ROSA HCP with an Admin User](./rosa-hcp-with-user-add):** Standalone Terraform that builds a ROSA HCP cluster with roles, OIDC and an htpasswd admin user in one apply.

### AWS Integration

* **[S3 Buckets via ACK](./demo-deploy-s3-buckets-with-ack):** Kubernetes-native S3 bucket provisioning with AWS Controllers for Kubernetes.
* **[CloudWatch Metrics](./demo-forward-metrics-to-aws-cloudwatch):** Export Prometheus metrics to AWS CloudWatch dashboards.
* **[CloudWatch Logs](./demo-forward-logs-to-aws-cloudwatch):** Forward infrastructure and audit logs to CloudWatch with Logging 6.x, using IAM roles instead of stored credentials.

### Observability & Logging

* **[OpenShift Logging with LokiStack](./demo-openshift-logging):** Deploy LokiStack-based logging on ROSA.
* **[Logging and Loki Operators](./logging-operator-lokistack):** Installs the OpenShift Logging and Loki operators. Prerequisite for LokiStack logging.
* **[Multi-Namespace Log & Metrics Forwarding](./demo-multi-namespace-log-metrics-forwarding):** Per-team log/metrics forwarding to New Relic using COO and OpenTelemetry.

### Multi-Cluster & Hybrid

* **[Hybrid Centralized Logging](./demo-hybrid-logging):** Forward logs from an on-prem OpenShift cluster to a ROSA LokiStack for centralized observability.
* **[Hybrid ACM Management](./demo-hybrid-acm):** Manage an on-prem cluster from a ROSA hub with ACM governance policies, app deployment, and observability.
* **[Service Interconnect (Skupper)](./rh-interconnect):** Installs the community Skupper operator behind Red Hat Service Interconnect.
* **[ROSA HCP Blue-Green](./multi-cluster-demos/rosa-blue-green):** Two ROSA HCP clusters joined by a transit gateway, each on its own OpenShift version, for zero-downtime upgrades one cluster at a time.
* **[Multi-Cluster Terraform](./multi-cluster-demos/terraform):** Builds the clusters of the multi-cluster demos (blue-green, multi-region) with the shared ROSA module, one workspace per demo.
* **[Hybrid App Deployment](./multi-cluster-demos/rosa-onprem):** Deploy one application to an on-premises cluster and a ROSA cluster from GitHub Actions. Not yet tested.

### Virtualization & Migration

* **[Deploy a VM with OpenShift Virt](./demo-deploying-a-vm-with-openshift-virt):** VM lifecycle management on managed OpenShift.
* **[OpenShift Virt on OSD (GCP)](./demo-openshift-virt-on-osd):** OpenShift Virtualization on bare-metal GCP instances.
* **[Multi-Cloud VM Migration (MTV)](./demo-mtv-migration-multi-cloud):** Cross-cluster VM migration with the Migration Toolkit for Virtualization.
* **[Cross-Cluster Live VM Migration](./demo-cross-cluster-live-migration):** Bidirectional live VM migration between on-prem and ROSA using MTV and a stretched L2 network.
* **[OpenShift Virtualization](./openshift-virt):** Installs OpenShift Virtualization and its HyperConverged resource. Prerequisite for the VM demos.
* **[Migration Toolkit for Virtualization](./mtv):** Installs MTV and its controller. Prerequisite for the VM migration demos.

### AI & Machine Learning

* **[OpenShift AI Base](./openshift-ai):** GPU infrastructure for all AI demos (NFD, NVIDIA drivers, RHOAI). Prerequisite for demos below.
* **[OpenShift AI MaaS Base](./openshift-ai-maas):** Models-as-a-Service platform (gateway, auth, PostgreSQL, usage dashboards). Prerequisite for MaaS demos.
* **[RAG Server on OpenShift AI](./openshift-ai-rag):** OGX (Llama Stack) with Milvus and PostgreSQL, run by RHOAI's OGX operator (Technology Preview): store documents and get answers grounded in them through the OpenAI-compatible APIs and the Gen AI playground.
* **[RAG on OpenShift AI: Ask Red Hat Documentation](./demo-rag-on-rhoai):** Load ROSA documentation pages into the RAG server and answer questions from them with Granite, with citations and an answer check.
* **[MCP Server on OpenShift AI](./openshift-ai-mcp-server):** The Red Hat OpenShift MCP server run by RHOAI's MCP Lifecycle Operator (Technology Preview), with read-only network edge tools. External MCP server for the Lightspeed demo.
* **[Object Detection on ROSA](./demo-object-detection-on-rosa):** YOLO object detection built with source-to-image and served on ordinary CPU workers (no GPU or OpenShift AI).
* **[vLLM Model Serving](./demo-vllm-model-serving):** Serve Devstral coding model via vLLM on OpenShift AI with RawDeployment.
* **[Claude Code via Open Source Models](./demo-claude-via-open-source-models):** Run Claude Code against self-hosted LLMs with LiteLLM and MaaS.
* **[Model as a Service (MaaS)](./demo-maas-on-rosa):** LLM inference via OpenAI-compatible MaaS API.
* **[GitLab Duo on ROSA](./demo-gitlab-duo-on-rosa):** GitLab + Duo AI code assistant with in-cluster LLM serving. Deprecated: no longer maintained or tested (no GitLab Duo licence).
* **[Tuning OpenShift Lightspeed](./demo-lightspeed-tuning):** Improve Lightspeed tool calling against a self-hosted model.
* **[Claude Code with vLLM Semantic Router](./demo-semantic-router-claude-code):** One model name for Claude Code: everyday coding runs on local GPUs, hard reasoning goes to a frontier model.

### Developer Portal (Red Hat Developer Hub)

* **[Red Hat Developer Hub](./demo-developer-hub):** RHDH 1.10 with GitHub sign-in, the software catalog and the dynamic-plugin loader. Prerequisite for the plugins below.
* **[Deployment Planner](./demo-rhdh-cluster-planner):** Self-service wizard comparing a shared namespace, a dedicated ARO cluster and on-premises, with live Azure pricing and generated NetworkPolicies.
* **[Dev Spaces Self-Service](./demo-rhdh-devspaces-self-service):** Request a Dev Space and get a namespace, quota and running workspace with the AI assistants you picked.

### Developer Experience & GitOps

* **[OpenCode in Dev Spaces](./demo-opencode-devspaces):** AI coding assistant (OpenCode) in Dev Spaces backed by self-hosted vLLM.
* **[Custom Universal Developer Image](./demo-custom-udi):** Build a Dev Spaces workspace image with newer runtimes and the approved AI assistants baked in.
* **[Segregated GitOps](./demo-deploying-segregated-gitops):** Per-team ArgoCD instances managed by a central platform team.
* **[OpenShift Serverless](./openshift-serverless):** Installs the OpenShift Serverless (Knative) operator. A building block for demos that need Knative.
* **[Source-to-Image & Dev Spaces](./demo-source2image):** Build and deploy from source with S2I and browser-based IDEs.
* **[Service Mesh App Deployment](./demo-deploying-an-app-with-service-mesh):** Add Bookinfo to OpenShift Service Mesh 3 with labels, expose it through a gateway, and prove mutual TLS.
* **[OpenShift Service Mesh 3](./openshift-service-mesh):** Installs Service Mesh 3 (Istio and its CNI plugin) and Kiali. Prerequisite for the mesh demo.
* **[OpenShift Dev Spaces](./openshift-devspaces):** Installs Dev Spaces. Prerequisite for the Dev Spaces demos.
* **[OpenShift GitOps](./openshift-gitops):** Installs the OpenShift GitOps (Argo CD) operator. Prerequisite for the GitOps demos.

-----

## General Prerequisites

While each demo has its own specific requirements, you will generally need:

1.  An active **ROSA** or **ARO** cluster.
2.  The `oc` CLI tool.
3.  The `rosa` or `az` CLI (depending on the provider).
4.  `terraform` (for infrastructure-based demos).

## Terraform Pre-start

The `andys-demo-cluster-tf` folder has working Terraform code to build ROSA and ARO clusters, which can be used as a baseline. See the `.tfvars` files for preset configurations:

* `basic_rosa.tfvars` -- ROSA HCP cluster only.
* `basic_aro.tfvars` -- ARO cluster only.
* `virt_aro.tfvars` -- ARO with Azure Route Server and a peered spoke VNet, for `demo-bgp-on-aro`.
* `ai_rosa.tfvars` -- ROSA with AI/GPU machine pool enabled.

## Contributing

This is an ever-growing repository. If you find a bug or have a suggestion for a new demo:

1.  **Open an Issue:** To report bugs or request features.
2.  **Submit a PR:** Contributions are welcome! Please ensure your demo includes a README following the established style.

-----

*Maintained by [Andy Repton](https://github.com/andyrepton)*
*Some files in this repository have been co-authored with [Claude](https://claude.ai), Anthropic's AI assistant.*
