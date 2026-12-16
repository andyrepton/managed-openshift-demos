import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import ask  # noqa: E402
import check_answers  # noqa: E402
from fake_ogx import FakeOGX  # noqa: E402


def payload(text, cited):
    return {
        "output": [
            {"type": "file_search_call", "id": "fs_1", "status": "completed"},
            {
                "type": "message",
                "role": "assistant",
                "content": [{
                    "type": "output_text",
                    "text": text,
                    "annotations": [{"type": "file_citation", "file_id": fid, "index": 0} for fid in cited],
                }],
            },
        ]
    }


def test_ask_sends_file_search_tool():
    ogx = FakeOGX()
    ogx.responses_payload = payload("hello", [])
    ask.ask(ogx.client(), "granite", "vs_1", "What is ROSA?")
    body = ogx.responses_requests[0]
    assert body["model"] == "granite"
    assert body["input"] == "What is ROSA?"
    assert body["tools"] == [{"type": "file_search", "vector_store_ids": ["vs_1"]}]
    # Granite answers from memory unless told to search.
    assert body["tool_choice"] == "required"
    assert "file_search" in body["instructions"]


def test_ask_extracts_citations():
    ogx = FakeOGX()
    ogx.add_store("redhat-docs", ["rosa.pdf", "rhoai.pdf"])
    ogx.responses_payload = payload("ROSA is OpenShift on AWS.", ["file_1", "file_2", "file_1"])
    answer = ask.ask(ogx.client(), "granite", "vs_1", "What is ROSA?")
    assert answer.text == "ROSA is OpenShift on AWS."
    assert answer.citations == ["rosa.pdf", "rhoai.pdf"]


def test_check_grades_citations():
    q = {"question": "q", "keywords": ["10.0.0.0/16"], "source": "rosa.md"}
    grade = check_answers.grade
    assert grade(q, ask.Answer("The default is 10.0.0.0/16.", ["rosa.md"], ["rosa.md"])) == "PASS"
    # Right answer, right page retrieved, but the model left out the marker.
    assert grade(q, ask.Answer("The default is 10.0.0.0/16.", [], ["rosa.md", "x.md"])) == "UNCITED"
    # Right words without the right page: not from the documents.
    assert grade(q, ask.Answer("The default is 10.0.0.0/16.", [], ["other.md"])) == "FAIL"
    assert grade(q, ask.Answer("The default is 10.0.0.0/16.", ["other.md"], ["other.md"])) == "FAIL"
    assert grade(q, ask.Answer("I do not know.", ["rosa.md"], ["rosa.md"])) == "FAIL"


def test_ask_maps_inline_markers_when_annotations_are_empty():
    # OGX on RHOAI 3.5.6 with remote Milvus: the model cites the chunk's
    # document_id, annotations stay empty, the filename is in attributes.
    ogx = FakeOGX()
    ogx.responses_payload = {"output": [
        {"type": "file_search_call", "status": "completed", "results": [
            {"file_id": "uuid-1", "filename": "uuid-1", "score": 0.9,
             "attributes": {"document_id": "uuid-1", "filename": "networking.md", "file_id": "file-abc"}},
        ]},
        {"type": "message", "content": [{"type": "output_text", "annotations": [],
                                         "text": "The default machine CIDR is 10.0.0.0/16. <|uuid-1|>"}]},
    ]}
    answer = ask.ask(ogx.client(), "granite", "vs_1", "machine CIDR?")
    assert answer.citations == ["networking.md"]
    assert answer.retrieved == ["networking.md"]
    assert answer.text == "The default machine CIDR is 10.0.0.0/16."
    assert ogx.responses_requests[0]["include"] == ["file_search_call.results"]


def test_check_normalises_unicode_spaces_and_hyphens():
    q = {"question": "q", "keywords": ["10 minutes", "break-glass"], "source": "a.md"}
    assert check_answers.grade(q, ask.Answer("A break\u2011glass credential lasts 10\u202fminutes to 24\xa0hours.", ["a.md"])) == "PASS"


def test_default_model_is_the_first_chat_model():
    assert ask.default_model(FakeOGX().client()) == "vllm-inference/granite-chat"


def test_marker_with_non_breaking_hyphens_still_maps():
    ogx = FakeOGX()
    ogx.responses_payload = {"output": [
        {"type": "file_search_call", "results": [
            {"file_id": "c75f-ac91", "attributes": {"document_id": "c75f-ac91", "filename": "glass.md"}}]},
        {"type": "message", "content": [{"type": "output_text", "annotations": [],
                                         "text": "24 hours <|c75f‑ac91|>."}]},
    ]}
    assert ask.ask(ogx.client(), "m", "vs_1", "q").citations == ["glass.md"]
