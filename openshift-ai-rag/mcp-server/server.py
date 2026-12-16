"""MCP server that searches an OGX vector store of Red Hat documentation.

One read-only tool, search_redhat_docs, returns the most relevant chunks with
their source document. It only searches: the calling model writes the answer.
Served over Streamable HTTP on :8080/mcp.
"""
import os

import httpx
import uvicorn
from mcp.server.mcpserver import MCPServer
from mcp.server.transport_security import TransportSecuritySettings
from mcp.types import ToolAnnotations


async def search(ogx: httpx.AsyncClient, store_name: str, query: str, max_results: int) -> str:
    try:
        resp = await ogx.get("/v1/vector_stores", params={"limit": 100})
        resp.raise_for_status()
        store_id = next((s["id"] for s in resp.json()["data"] if s.get("name") == store_name), None)
        if store_id is None:
            return f"RAG search failed: vector store {store_name} not found"
        resp = await ogx.post(f"/v1/vector_stores/{store_id}/search",
                              json={"query": query, "max_num_results": max_results})
        resp.raise_for_status()
        hits = sorted(resp.json()["data"], key=lambda h: h.get("score", 0), reverse=True)
    except (httpx.HTTPError, KeyError, ValueError) as exc:
        return f"RAG search failed: {type(exc).__name__}: {exc}"
    if not hits:
        return "No matching documentation found."
    blocks = []
    for hit in hits[:max_results]:
        text = "\n".join(c.get("text", "") for c in hit.get("content", []))
        blocks.append(f"Source: {hit.get('filename', hit.get('file_id'))} (score {hit.get('score', 0):.2f})\n{text}")
    return "\n\n".join(blocks)


def build_server(ogx: httpx.AsyncClient, store_name: str, max_results: int) -> MCPServer:
    mcp = MCPServer("rag-docs", instructions="Search Red Hat product documentation (ROSA, OpenShift AI).")

    @mcp.tool(annotations=ToolAnnotations(readOnlyHint=True, openWorldHint=False))
    async def search_redhat_docs(query: str) -> str:
        """Search Red Hat product documentation (ROSA, OpenShift AI) and return
        the most relevant passages with their source document. Use it for
        questions about how Red Hat products work or are configured."""
        return await search(ogx, store_name, query, max_results)

    return mcp


def build_app(mcp: MCPServer):
    # The server is reached through a cluster Service name, not localhost, so
    # DNS rebinding protection (which only allows localhost Host headers) is off.
    return mcp.streamable_http_app(
        stateless_http=True,
        json_response=True,
        host="0.0.0.0",
        transport_security=TransportSecuritySettings(enable_dns_rebinding_protection=False),
    )


def main() -> None:
    ogx = httpx.AsyncClient(base_url=os.environ["OGX_URL"],
                            timeout=float(os.environ.get("OGX_TIMEOUT_SECONDS", "10")))
    mcp = build_server(ogx, os.environ.get("VECTOR_STORE_NAME", "redhat-docs"),
                       int(os.environ.get("MAX_RESULTS", "5")))
    uvicorn.run(build_app(mcp), host="0.0.0.0", port=int(os.environ.get("PORT", "8080")))


if __name__ == "__main__":
    main()
