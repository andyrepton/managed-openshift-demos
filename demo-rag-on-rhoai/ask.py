#!/usr/bin/env python3
"""Ask one question through the OGX Responses API, answered from a vector store.

Prints the answer, then the documents it cited.
"""
import argparse
import re
import sys
from dataclasses import dataclass, field

import httpx

from ingest import list_all


@dataclass
class Answer:
    text: str
    citations: list[str] = field(default_factory=list)  # documents the answer cites
    retrieved: list[str] = field(default_factory=list)  # documents file_search returned


# Without these, Granite often answers from memory instead of searching.
INSTRUCTIONS = (
    "Answer only from the Red Hat documentation returned by the file_search tool. "
    "Always search before answering, and cite the source of every fact. "
    "If the documents do not contain the answer, say so."
)
MARKER = re.compile(r"\s*<\|([^|<>]+)\|>")


def ask(client: httpx.Client, model: str, store_id: str, question: str) -> Answer:
    resp = client.post("/v1/responses", json={
        "model": model,
        "input": question,
        "instructions": INSTRUCTIONS,
        "tools": [{"type": "file_search", "vector_store_ids": [store_id]}],
        "tool_choice": "required",
        "include": ["file_search_call.results"],
    })
    resp.raise_for_status()
    texts, cited, names, retrieved = [], [], {}, []
    for item in resp.json().get("output", []):
        if item.get("type") == "file_search_call":
            # Map every id a search result can be cited by to its filename.
            for result in item.get("results") or []:
                attrs = result.get("attributes") or {}
                name = attrs.get("filename") or result.get("filename")
                if name and name not in retrieved:
                    retrieved.append(name)
                for key in (result.get("file_id"), attrs.get("document_id"), attrs.get("file_id")):
                    if key and name:
                        names[key] = name
        if item.get("type") != "message":
            continue
        for part in item.get("content", []):
            if part.get("type") != "output_text":
                continue
            texts.append(part["text"])
            for ann in part.get("annotations", []):
                if ann.get("type") == "file_citation":
                    cited.append(ann["file_id"])
                    if ann.get("filename"):
                        names[ann["file_id"]] = ann["filename"]
    text = "".join(texts)
    # OGX on RHOAI 3.5.6 with remote Milvus leaves annotations empty: the
    # model's <|id|> markers name the chunk's document_id, which OGX's
    # citation parser does not recognise. Read the markers here instead.
    # Models sometimes write the id with non-breaking hyphens (U+2011).
    cited.extend(m.replace("\u2011", "-").replace("\u2010", "-") for m in MARKER.findall(text))
    if any(c not in names for c in cited):
        names.update({f["id"]: f["filename"] for f in list_all(client, "/v1/files")})
    citations = []
    for c in cited:
        name = names.get(c, c)
        if name not in citations:
            citations.append(name)
    return Answer(MARKER.sub("", text).strip(), citations, retrieved)


def default_model(client: httpx.Client) -> str:
    resp = client.get("/v1/models")
    resp.raise_for_status()
    for model in resp.json()["data"]:
        if (model.get("custom_metadata") or {}).get("model_type") == "llm":
            return model["id"]
    raise SystemExit("the OGX server has no chat model")


def store_id_for(client: httpx.Client, name: str) -> str:
    for store in list_all(client, "/v1/vector_stores"):
        if store.get("name") == name:
            return store["id"]
    raise SystemExit(f"vector store {name} not found: run ingest.py first")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("question")
    parser.add_argument("--base-url", default="http://localhost:8321")
    parser.add_argument("--store", default="redhat-docs")
    parser.add_argument("--model", help="an OGX model id; defaults to the server's first chat model")
    args = parser.parse_args(argv)
    with httpx.Client(base_url=args.base_url, timeout=300) as client:
        model = args.model or default_model(client)
        answer = ask(client, model, store_id_for(client, args.store), args.question)
    print(answer.text)
    print("\nSources:", ", ".join(answer.citations) or "none cited")
    print("Searched:", ", ".join(answer.retrieved) or "nothing found")
    return 0


if __name__ == "__main__":
    sys.exit(main())
