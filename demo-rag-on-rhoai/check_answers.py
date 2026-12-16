#!/usr/bin/env python3
"""Ask every question in questions.yaml and grade the answers.

PASS: the answer has every expected keyword (case-insensitive) and cites the
expected source page. UNCITED: the right words, and the search returned the
expected page, but the answer has no citation (Granite leaves the citation out
of roughly one correct answer in ten). FAIL: anything else, including the right
words without the right page, which means the answer did not come from the
documents. The exit code is 1 when any question fails.
"""
import argparse
import sys

import httpx
import yaml

from ask import Answer, ask, default_model, store_id_for


# Models write narrow and non-breaking spaces and hyphens ("10\u202fminutes").
UNICODE_FOLD = str.maketrans({"\u00a0": " ", "\u202f": " ", "\u2009": " ", "\u2011": "-", "\u2010": "-", "\u2013": "-"})


def normalise(text: str) -> str:
    return text.translate(UNICODE_FOLD).lower()


def grade(question: dict, answer: Answer) -> str:
    text = normalise(answer.text)
    if not all(normalise(k) in text for k in question["keywords"]):
        return "FAIL"
    if question["source"] in answer.citations:
        return "PASS"
    if not answer.citations and question["source"] in answer.retrieved:
        return "UNCITED"
    return "FAIL"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base-url", default="http://localhost:8321")
    parser.add_argument("--store", default="redhat-docs")
    parser.add_argument("--model", help="an OGX model id; defaults to the server's first chat model")
    parser.add_argument("--questions", default="questions.yaml")
    args = parser.parse_args(argv)
    with open(args.questions) as fh:
        questions = yaml.safe_load(fh)
    counts = {"PASS": 0, "UNCITED": 0, "FAIL": 0}
    with httpx.Client(base_url=args.base_url, timeout=300) as client:
        store_id = store_id_for(client, args.store)
        model = args.model or default_model(client)
        for q in questions:
            answer = ask(client, model, store_id, q["question"])
            result = grade(q, answer)
            counts[result] += 1
            print(f"{result}: {q['question']}")
            if result == "FAIL":
                print(f"  expected {q['keywords']} from {q['source']}")
                print(f"  cited {answer.citations}, searched {answer.retrieved}: {answer.text[:300]!r}")
    print(f"{counts['PASS']} passed, {counts['UNCITED']} uncited, {counts['FAIL']} failed, of {len(questions)}")
    return 1 if counts["FAIL"] else 0

if __name__ == "__main__":
    sys.exit(main())
