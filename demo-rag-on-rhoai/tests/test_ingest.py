import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import ingest  # noqa: E402
from fake_ogx import FakeOGX  # noqa: E402


def make_files(tmp_path, *names):
    paths = []
    for n in names:
        p = tmp_path / n
        p.write_bytes(b"%PDF-1.4 test")
        paths.append(p)
    return paths


def test_creates_store_and_attaches_all_files(tmp_path):
    ogx = FakeOGX()
    result = ingest.ingest(ogx.client(), "redhat-docs", make_files(tmp_path, "a.pdf", "b.pdf"), poll_interval=0)
    assert [s["name"] for s in ogx.stores.values()] == ["redhat-docs"]
    assert result.store_id in ogx.stores
    assert sorted(result.completed) == ["a.pdf", "b.pdf"]
    assert result.failed == [] and result.skipped == []
    assert ogx.store_bodies == [{"name": "redhat-docs", "embedding_model": "vllm-embedding/granite-embedding",
                                 "embedding_dimension": 768, "provider_id": "milvus-remote"}]


def test_reuses_existing_store_and_skips_attached(tmp_path):
    ogx = FakeOGX()
    sid = ogx.add_store("redhat-docs", ["a.pdf"])
    result = ingest.ingest(ogx.client(), "redhat-docs", make_files(tmp_path, "a.pdf", "b.pdf"), poll_interval=0)
    assert len(ogx.stores) == 1 and result.store_id == sid
    assert result.skipped == ["a.pdf"]
    assert ogx.uploads == ["b.pdf"]
    assert result.completed == ["b.pdf"]


def test_failed_file_is_reported(tmp_path, monkeypatch):
    ogx = FakeOGX(fail_files=["bad.pdf"])
    paths = make_files(tmp_path, "good.pdf", "bad.pdf")
    result = ingest.ingest(ogx.client(), "redhat-docs", paths, poll_interval=0)
    assert result.failed == ["bad.pdf"]
    assert result.completed == ["good.pdf"]

    monkeypatch.setattr(ingest, "download_all", lambda urls, dest: (paths, []))
    monkeypatch.setattr(ingest, "make_client", lambda base_url: ogx.client())
    docs = tmp_path / "documents.txt"
    docs.write_text("https://example.com/good.pdf\nhttps://example.com/bad.pdf\n")
    assert ingest.main(["--base-url", "http://ogx", "--store", "redhat-docs", "--documents", str(docs)]) == 1
