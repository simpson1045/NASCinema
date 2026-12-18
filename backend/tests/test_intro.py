"""Detected intros ride along in /api/play (data/intros/<file_id>.json)."""
import json

from app.api.stream import intro_for


def test_reads_the_detected_intro(tmp_path):
    (tmp_path / "intros").mkdir()
    (tmp_path / "intros" / "3239.json").write_text(json.dumps(
        {"start": 88.15, "end": 108.08, "method": "chromaprint", "pair": 3240}))
    assert intro_for(3239, str(tmp_path)) == {"start": 88.15, "end": 108.08}


def test_no_file_or_junk_means_no_intro(tmp_path):
    assert intro_for(1, str(tmp_path)) is None
    (tmp_path / "intros").mkdir()
    (tmp_path / "intros" / "2.json").write_text("not json")
    (tmp_path / "intros" / "3.json").write_text(json.dumps({"start": 50, "end": 40}))
    assert intro_for(2, str(tmp_path)) is None
    assert intro_for(3, str(tmp_path)) is None
