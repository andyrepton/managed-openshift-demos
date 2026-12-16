"""A small in-memory stand-in for the OGX Files and Vector Stores API."""
import json
import re

import httpx


class FakeOGX:
    def __init__(self, fail_files=()):
        self.stores = {}  # id -> {"name": str, "files": {file_id: status}}
        self.files = {}  # id -> filename
        self.fail_files = set(fail_files)
        self.uploads = []
        self.responses_requests = []
        self.responses_payload = None
        self.store_bodies = []

    def client(self):
        return httpx.Client(base_url="http://ogx", transport=httpx.MockTransport(self.handle))

    def add_store(self, name, filenames=()):
        sid = f"vs_{len(self.stores) + 1}"
        self.stores[sid] = {"name": name, "files": {}}
        for f in filenames:
            fid = f"file_{len(self.files) + 1}"
            self.files[fid] = f
            self.stores[sid]["files"][fid] = "completed"
        return sid

    def handle(self, request: httpx.Request) -> httpx.Response:
        path, method = request.url.path, request.method
        if path == "/v1/vector_stores" and method == "GET":
            return httpx.Response(200, json={"data": [{"id": k, "name": v["name"]} for k, v in self.stores.items()], "has_more": False})
        if path == "/v1/vector_stores" and method == "POST":
            body = json.loads(request.content)
            self.store_bodies.append(body)
            sid = self.add_store(body["name"])
            return httpx.Response(200, json={"id": sid, "name": self.stores[sid]["name"]})
        if path == "/v1/files" and method == "GET":
            return httpx.Response(200, json={"data": [{"id": k, "filename": v} for k, v in self.files.items()], "has_more": False})
        if path == "/v1/files" and method == "POST":
            name = re.search(rb'filename="([^"]+)"', request.content).group(1).decode()
            fid = f"file_{len(self.files) + 1}"
            self.files[fid] = name
            self.uploads.append(name)
            return httpx.Response(200, json={"id": fid, "filename": name})
        m = re.fullmatch(r"/v1/vector_stores/([^/]+)/files", path)
        if m and method == "GET":
            store = self.stores[m.group(1)]
            return httpx.Response(200, json={"data": [{"id": f, "status": s} for f, s in store["files"].items()], "has_more": False})
        if m and method == "POST":
            body = json.loads(request.content)
            fid = body["file_id"]
            status = "failed" if self.files[fid] in self.fail_files else "completed"
            self.stores[m.group(1)]["files"][fid] = status
            return httpx.Response(200, json={"id": fid, "status": "in_progress"})
        m = re.fullmatch(r"/v1/vector_stores/([^/]+)/files/([^/]+)", path)
        if m and method == "GET":
            status = self.stores[m.group(1)]["files"][m.group(2)]
            err = {"code": "server_error", "message": "could not parse"} if status == "failed" else None
            return httpx.Response(200, json={"id": m.group(2), "status": status, "last_error": err})
        if path == "/v1/models" and method == "GET":
            return httpx.Response(200, json={"data": [
                {"id": "vllm-embedding/granite-embedding", "custom_metadata": {"model_type": "embedding"}},
                {"id": "vllm-inference/granite-chat", "custom_metadata": {"model_type": "llm"}},
            ]})
        if path == "/v1/responses" and method == "POST":
            self.responses_requests.append(json.loads(request.content))
            return httpx.Response(200, json=self.responses_payload)
        return httpx.Response(404, json={"error": f"{method} {path} not faked"})
