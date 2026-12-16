import json
import sys
from pathlib import Path

import httpx
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import server  # noqa: E402

pytestmark = pytest.mark.anyio


@pytest.fixture
def anyio_backend():
    return "asyncio"


def fake_ogx(stores=None, hits=None, error=None):
    stores = {"redhat-docs": "vs_1"} if stores is None else stores

    def handle(request: httpx.Request) -> httpx.Response:
        if error:
            raise error
        if request.url.path == "/v1/vector_stores":
            return httpx.Response(200, json={"data": [{"id": i, "name": n} for n, i in stores.items()], "has_more": False})
        if request.url.path == "/v1/vector_stores/vs_1/search":
            body = json.loads(request.content)
            assert body["query"] and body["max_num_results"] == 5
            return httpx.Response(200, json={"data": hits or []})
        return httpx.Response(404)

    return httpx.AsyncClient(base_url="http://ogx", transport=httpx.MockTransport(handle))


def text_of(result):
    return "".join(c.text for c in result.content)


async def test_lists_one_readonly_tool():
    mcp = server.build_server(fake_ogx(), "redhat-docs", 5)
    tools = await mcp.list_tools()
    assert [t.name for t in tools] == ["search_redhat_docs"]
    assert tools[0].annotations.read_only_hint is True


async def test_search_formats_sources():
    hits = [
        {"file_id": "f2", "filename": "networking.pdf", "score": 0.61, "content": [{"type": "text", "text": "machine CIDR"}]},
        {"file_id": "f1", "filename": "install.pdf", "score": 0.83, "content": [{"type": "text", "text": "rosa create cluster"}]},
    ]
    mcp = server.build_server(fake_ogx(hits=hits), "redhat-docs", 5)
    out = text_of(await mcp.call_tool("search_redhat_docs", {"query": "how to install"}))
    first, second = out.index("Source: install.pdf (score 0.83)"), out.index("Source: networking.pdf (score 0.61)")
    assert first < second
    assert "rosa create cluster" in out and "machine CIDR" in out


async def test_ogx_down_returns_error_text():
    mcp = server.build_server(fake_ogx(error=httpx.ConnectError("refused")), "redhat-docs", 5)
    out = text_of(await mcp.call_tool("search_redhat_docs", {"query": "x"}))
    assert out.startswith("RAG search failed:")


async def test_store_missing_returns_error_text():
    mcp = server.build_server(fake_ogx(stores={}), "redhat-docs", 5)
    out = text_of(await mcp.call_tool("search_redhat_docs", {"query": "x"}))
    assert out == "RAG search failed: vector store redhat-docs not found"


async def test_http_accepts_in_cluster_host_header():
    app = server.build_app(server.build_server(fake_ogx(), "redhat-docs", 5))
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://rag-docs.rag.svc:8080") as c:
            resp = await c.post("/mcp", headers={"Accept": "application/json, text/event-stream"}, json={
                "jsonrpc": "2.0", "id": 1, "method": "tools/list"})
    assert resp.status_code == 200, resp.text
    assert "search_redhat_docs" in resp.text
