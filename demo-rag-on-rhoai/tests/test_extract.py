import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import ingest  # noqa: E402

PAGE = """<html><head><title>x</title><script>var nav=1;</script></head><body>
<nav><a href="/a">Other topic</a></nav>
<main role="main"><section class="rhdocs" data-v-1>
<h1>Creating a machine pool</h1>
<p>Use the <code>rosa</code> CLI to add a pool.</p>
<div class="note__body"><p>Pools need a subnet.</p></div>
<pre>rosa create machinepool --cluster=mycluster</pre>
<ul><li>First item</li></ul>
</section></main>
<footer>Copyright</footer></body></html>"""


def test_extract_keeps_topic_text_only():
    text = ingest.extract_text(PAGE)
    assert text.startswith("# Creating a machine pool")
    assert "Use the rosa CLI to add a pool." in text
    assert "Pools need a subnet." in text
    assert "```\nrosa create machinepool --cluster=mycluster\n```" in text
    assert "- First item" in text
    for junk in ("Other topic", "Copyright", "var nav"):
        assert junk not in text


def test_extract_without_topic_section_fails():
    with pytest.raises(ValueError):
        ingest.extract_text("<html><body><p>Page not found</p></body></html>")


def test_download_names_files_from_url(tmp_path, monkeypatch):
    monkeypatch.setattr(ingest, "fetch", lambda url: PAGE)
    paths, failed = ingest.download_all(["https://docs.redhat.com/en/documentation/rosa/current/administer-creating_a_machine_pool_cli"], tmp_path)
    assert [p.name for p in paths] == ["administer-creating_a_machine_pool_cli.md"]
    assert failed == []


def test_download_reports_page_without_content(tmp_path, monkeypatch):
    monkeypatch.setattr(ingest, "fetch", lambda url: "<html>not found</html>")
    paths, failed = ingest.download_all(["https://docs.redhat.com/x/missing"], tmp_path)
    assert paths == [] and failed == ["missing.md"]
