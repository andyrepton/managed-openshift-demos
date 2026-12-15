# MCP Server on OpenShift AI

This folder runs the Red Hat OpenShift MCP server on Red Hat OpenShift AI
(RHOAI), through RHOAI's MCP Lifecycle Operator. The server speaks the Model
Context Protocol (MCP) over Streamable HTTP, so an AI assistant or agent can
call its tools: here read-only network edge tools (routes, the router, DNS,
service endpoints) that Lightspeed's built-in MCP server does not have. It is
here as the external MCP server for
[demo-lightspeed-tuning](../demo-lightspeed-tuning), and for any other demo
that needs an MCP server the cluster hosts itself.

Tested: 2026-12-15, ROSA HCP 4.22.12, RHOAI 3.5.6, openshift-mcp-server-rhel9 1.1: Setup and Verify as written, then used by Lightspeed from demo-lightspeed-tuning.

## Prerequisites

* [openshift-ai](../openshift-ai) installed (RHOAI 3.5 or later).
* `oc` with cluster-admin access.

The MCP Lifecycle Operator, the `MCPServer` API and the server image are
Technology Preview in RHOAI 3.5.

## Setup

Run these from this folder.

### 1. Turn on the MCP Lifecycle Operator

It is a DataScienceCluster component, `Removed` by default:

```bash
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"mcplifecycleoperator":{"managementState":"Managed"}}}}'
until oc get crd mcpservers.mcp.x-k8s.io >/dev/null 2>&1; do sleep 10; done
oc wait datasciencecluster/default-dsc --for=condition=MCPLifecycleOperatorReady --timeout=5m
```

### 2. Deploy the server

```bash
oc apply -f namespace.yaml -f rbac.yaml -f config.yaml -f mcpserver.yaml
oc wait mcpserver/openshift-ai-mcp -n mcp-servers --for=condition=Ready --timeout=5m
oc get mcpserver openshift-ai-mcp -n mcp-servers
```

The last command shows `READY True` and the address:
`http://openshift-ai-mcp.mcp-servers.svc.cluster.local:8080/mcp`.

## Verify

List the server's tools with an MCP `initialize` and `tools/list` from a
throwaway pod:

```bash
oc run mcp-list -n mcp-servers --rm -i --restart=Never \
  --image=registry.access.redhat.com/ubi9/ubi-minimal --command -- sh -c '
U=http://openshift-ai-mcp.mcp-servers.svc:8080/mcp
A="Accept: application/json, text/event-stream"; J="Content-Type: application/json"
S=$(curl -s -D - -o /dev/null -X POST $U -H "$J" -H "$A" -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},\"clientInfo\":{\"name\":\"check\",\"version\":\"1\"}}}" | grep -i "^mcp-session-id" | tr -d "\r" | cut -d" " -f2)
curl -s -X POST $U -H "$J" -H "$A" -H "Mcp-Session-Id: $S" -d "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}" >/dev/null
curl -s -X POST $U -H "$J" -H "$A" -H "Mcp-Session-Id: $S" -d "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}"' \
  | grep -oE '"name":"[a-z_]+"' | sort -u
```

The pod prints a PodSecurity warning (`would violate PodSecurity
"restricted:latest"`), which is harmless for a throwaway check. It lists
`get_coredns_config`, `get_router_config`, `get_router_info`,
`get_router_sessions`, `get_service_endpoints`, `inspect_route`,
`netedge_query_prometheus`, `probe_dns_local` and `probe_http`.

## Notes

* **Security.** The server is read-only (`read_only = true`), cannot read
  Secrets (`denied_resources`), and runs as `mcp-viewer`, which has only the
  `view` role. It has no authentication of its own, and the NetworkPolicy the
  operator creates allows port 8080 from every namespace; the operator owns
  that policy, and NetworkPolicies only add access, so it cannot be narrowed
  with a second one.
* **Toolsets.** `config.yaml` picks toolsets Lightspeed's built-in server does
  not have. The server rejects an unknown name and lists the valid ones in its
  log (`oc logs -n mcp-servers deploy/openshift-ai-mcp`).
* **The RHOAI dashboard.** RHOAI 3.5 also has an MCP catalog page (AI hub >
  MCP servers), off by default (`mcpCatalog` in the dashboard config); its
  Deploy button creates the same kind of `MCPServer`.

## Clean Up

```bash
oc delete -f mcpserver.yaml -f config.yaml -f rbac.yaml -f namespace.yaml
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"mcplifecycleoperator":{"managementState":"Removed"}}}}'
```
