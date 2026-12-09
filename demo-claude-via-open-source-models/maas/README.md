# MaaS objects for the Claude Code demo

This folder holds the Claude Code demo's own Models-as-a-Service objects: the
model registrations, the access policy and the subscription with its token
limits. The MaaS platform itself (gateway, PostgreSQL, Kuadrant, Authorino,
usage dashboards, MaaS API route) comes from
[`openshift-ai-maas/`](../../openshift-ai-maas/), and Step 5 of the demo's
[README](../README.md#step-5-register-models-and-create-user-access) applies
these files, with the ROSA and ARO HCP variants.

## Why MaaS

MaaS replaces LiteLLM's auth and usage tracking with a fully Red Hat-supported stack:

- **API key auth** via Kuadrant/Authorino
- **Per-user token quotas** via MaaSSubscription CRDs
- **Usage dashboards** in the OpenShift AI console, enabled by [`openshift-ai-maas/`](../../openshift-ai-maas/README.md#4-enable-usage-monitoring)
- **Self-service keys** from the OpenShift AI dashboard (Gen AI Studio)
- **GitOps-friendly** subscription management via CRDs

```
Claude Code --> LiteLLM --> MaaS Gateway --> vLLM --> Model
                            (auth + quota)
Cursor ----------------------^
                (direct, OpenAI API)
```

MaaS supports both OpenAI and Anthropic API formats. Claude Code can connect
to MaaS directly, but LiteLLM provides convenient model name aliasing (mapping
`claude-opus-5` to `qwen3-8-27b` and so on). Cursor and other
OpenAI-compatible tools can connect to MaaS directly.

## Files

| File | Purpose |
|------|---------|
| `model-refs.yaml` | MaaSModelRef registrations for the demo's models (namespace `claude-code-demo`) |
| `auth-policy.yaml` | MaaSAuthPolicy granting the `claude-code-users` group (or, on ARO HCP, listed users) access |
| `subscription.yaml` | MaaSSubscription with per-model token limits |

Troubleshooting for the MaaS platform is in
[`openshift-ai-maas/`](../../openshift-ai-maas/README.md#troubleshooting).

## References

- [RHOAI 3.5 MaaS Documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5/html/govern_llm_access_with_models-as-a-service/)
- [Community Deployment Guide](https://github.com/rh-aiservices-bu/rhoai-maas-guide)
- [Upstream MaaS Repository](https://github.com/opendatahub-io/models-as-a-service)
