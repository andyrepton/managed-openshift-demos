#!/usr/bin/env python3
"""Load Red Hat documentation pages into an OGX vector store.

Fetches every docs.redhat.com page listed in a documents file and keeps only
the topic text (no site navigation), then creates the vector store (or
reuses the one with the same name), uploads each file, attaches it to the store and
waits until OGX has chunked and embedded it. Files already in the store are
skipped, so running it twice does not duplicate anything.

Exit code 0 when every file is in the store, 1 when any file failed.
"""
import argparse
import re
import subprocess
import sys
import tempfile
import time
from html.parser import HTMLParser
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import urlparse

import httpx

# Chunk size and overlap in tokens. Smaller chunks find exact facts better;
# larger ones keep more context around each fact.
CHUNKING = {
    "type": "static",
    "static": {"max_chunk_size_tokens": 800, "chunk_overlap_tokens": 100},
}


# The OGX server has no default embedding model, so each new store names one,
# and the vector database it lives in.
STORE_SETTINGS = {
    "embedding_model": "vllm-embedding/granite-embedding",
    "embedding_dimension": 768,
    "provider_id": "milvus-remote",
}


@dataclass
class IngestResult:
    store_id: str
    completed: list[str] = field(default_factory=list)
    failed: list[str] = field(default_factory=list)
    skipped: list[str] = field(default_factory=list)


def list_all(client: httpx.Client, path: str) -> list[dict]:
    """Return every item of an OpenAI-style paginated list."""
    items, params = [], {"limit": 100}
    while True:
        resp = client.get(path, params=params)
        resp.raise_for_status()
        body = resp.json()
        items.extend(body["data"])
        if not body.get("has_more") or not body["data"]:
            return items
        params["after"] = body["data"][-1]["id"]


def find_or_create_store(client: httpx.Client, name: str) -> str:
    for store in list_all(client, "/v1/vector_stores"):
        if store.get("name") == name:
            return store["id"]
    resp = client.post("/v1/vector_stores", json={"name": name, **STORE_SETTINGS})
    resp.raise_for_status()
    return resp.json()["id"]


def completed_filenames(client: httpx.Client, store_id: str) -> set[str]:
    names = {f["id"]: f["filename"] for f in list_all(client, "/v1/files")}
    return {
        names[f["id"]]
        for f in list_all(client, f"/v1/vector_stores/{store_id}/files")
        if f.get("status") == "completed" and f["id"] in names
    }


def wait_for(client: httpx.Client, store_id: str, file_id: str, poll_interval: float, timeout: float) -> dict:
    deadline = time.monotonic() + timeout
    while True:
        resp = client.get(f"/v1/vector_stores/{store_id}/files/{file_id}")
        resp.raise_for_status()
        body = resp.json()
        if body["status"] in ("completed", "failed", "cancelled"):
            return body
        if time.monotonic() > deadline:
            return {"status": "failed", "last_error": {"message": f"not done after {timeout:.0f}s"}}
        time.sleep(poll_interval)


def ingest(client: httpx.Client, store_name: str, paths: list[Path], poll_interval: float = 5, timeout: float = 600) -> IngestResult:
    result = IngestResult(store_id=find_or_create_store(client, store_name))
    done = completed_filenames(client, result.store_id)
    for path in paths:
        if path.name in done:
            result.skipped.append(path.name)
            continue
        with path.open("rb") as fh:
            resp = client.post("/v1/files", files={"file": (path.name, fh, "text/markdown")}, data={"purpose": "assistants"})
        resp.raise_for_status()
        file_id = resp.json()["id"]
        resp = client.post(
            f"/v1/vector_stores/{result.store_id}/files",
            json={"file_id": file_id, "chunking_strategy": CHUNKING},
        )
        resp.raise_for_status()
        status = wait_for(client, result.store_id, file_id, poll_interval, timeout)
        if status["status"] == "completed":
            result.completed.append(path.name)
        else:
            err = (status.get("last_error") or {}).get("message", status["status"])
            print(f"FAILED {path.name}: {err}", file=sys.stderr)
            result.failed.append(path.name)
    return result


class _TopicText(HTMLParser):
    """Collects the text of the docs page's <section class="rhdocs"> element
    as Markdown-like text: headings, paragraphs, list items, code blocks."""

    BLOCKS = {"p", "div", "section", "table", "tr", "dl", "dt", "dd", "ul", "ol"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.depth = 0  # nesting depth inside the topic section; 0 = outside
        self.found = False
        self.in_pre = False
        self.skip = 0
        self.out: list[str] = []

    def handle_starttag(self, tag, attrs):
        classes = (dict(attrs).get("class") or "").split()
        if self.depth == 0:
            if tag == "section" and "rhdocs" in classes and not self.found:
                self.found, self.depth = True, 1
            return
        if tag in ("script", "style", "button"):
            self.skip += 1
        if tag not in VOID_TAGS:
            self.depth += 1
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self.out.append("\n\n" + "#" * int(tag[1]) + " ")
        elif tag == "pre":
            self.in_pre = True
            self.out.append("\n\n```\n")
        elif tag == "li":
            self.out.append("\n- ")
        elif tag in self.BLOCKS or tag == "br":
            self.out.append("\n\n")

    def handle_endtag(self, tag):
        if self.depth == 0 or tag in VOID_TAGS:
            return
        self.depth -= 1
        if tag in ("script", "style", "button"):
            self.skip = max(0, self.skip - 1)
        if tag == "pre":
            self.in_pre = False
            self.out.append("\n```\n\n")

    def handle_data(self, data):
        if self.depth == 0 or self.skip:
            return
        self.out.append(data if self.in_pre else re.sub(r"\s+", " ", data))


VOID_TAGS = {"br", "img", "hr", "input", "meta", "link", "wbr", "source", "col", "area"}


def extract_text(html: str) -> str:
    parser = _TopicText()
    parser.feed(html)
    if not parser.found:
        raise ValueError("no <section class=\"rhdocs\"> topic content in the page")
    text = "".join(parser.out)
    text = re.sub(r"[ \t]+\n", "\n", text)
    text = re.sub(r"\n[ \t]+(?=\S)", "\n", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip() + "\n"


def fetch(url: str) -> str:
    """Fetch a page with the curl binary. docs.redhat.com answers curl but
    refuses most other HTTP clients."""
    proc = subprocess.run(["curl", "-sSfL", "--max-time", "120", url], capture_output=True, text=True)
    if proc.returncode != 0:
        raise ValueError(f"curl exit {proc.returncode}: {proc.stderr.strip()}")
    return proc.stdout


# docs.redhat.com/robots.txt asks for 10 seconds between requests.
CRAWL_DELAY_SECONDS = 10


def download_all(urls: list[str], dest: Path) -> tuple[list[Path], list[str]]:
    """Fetch each docs page and save its topic text as <last path part>.md.
    Returns the saved files and the names of pages that could not be read."""
    paths, failed, fetched = [], [], 0
    for url in urls:
        path = dest / (Path(urlparse(url).path).name + ".md")
        if not path.exists():
            if fetched:
                time.sleep(CRAWL_DELAY_SECONDS)
            fetched += 1
            try:
                path.write_text(f"Source: {url}\n\n" + extract_text(fetch(url)))
            except ValueError as exc:
                print(f"FAILED {path.name}: {exc}", file=sys.stderr)
                failed.append(path.name)
                continue
        paths.append(path)
    return paths, failed


def make_client(base_url: str) -> httpx.Client:
    return httpx.Client(base_url=base_url, timeout=120)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base-url", default="http://localhost:8321")
    parser.add_argument("--store", default="redhat-docs")
    parser.add_argument("--documents", default="documents.txt")
    parser.add_argument("--download-dir", default=str(Path(tempfile.gettempdir()) / "redhat-docs"))
    args = parser.parse_args(argv)

    urls = [line.strip() for line in Path(args.documents).read_text().splitlines() if line.strip() and not line.startswith("#")]
    dest = Path(args.download_dir)
    dest.mkdir(parents=True, exist_ok=True)
    paths, download_failed = download_all(urls, dest)
    with make_client(args.base_url) as client:
        result = ingest(client, args.store, paths)
    result.failed.extend(download_failed)
    print(f"store {result.store_id} {args.store}: {len(result.completed)} completed, "
          f"{len(result.failed)} failed, {len(result.skipped)} skipped")
    return 1 if result.failed else 0


if __name__ == "__main__":
    sys.exit(main())
