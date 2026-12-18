"""Play from a finished spot starts over (episodes saved at their last second)."""
from app.api.stream import effective_resume


def test_saved_at_the_very_end_starts_over():
    # B99 S1E8 after an overnight auto-play: position == duration.
    assert effective_resume(1299.39, 1299.39) == 0.0


def test_last_two_minutes_starts_over():
    assert effective_resume(1290.0, 1300.0) == 0.0     # end credits
    assert effective_resume(6000.0, 6100.0) == 0.0     # movie, 100 s left


def test_past_95_percent_starts_over_even_if_more_than_two_minutes_left():
    assert effective_resume(9600.0, 10000.0) == 0.0    # 96 %, 400 s left


def test_mid_title_resumes():
    assert effective_resume(908.74, 1299.925) == 908.74  # B99 S2E1 at 15:08
    assert effective_resume(6818.27, 7200.0) == 6818.27  # 6 min left of a movie


def test_nothing_saved_or_unknown_duration():
    assert effective_resume(None, 1300.0) == 0.0
    assert effective_resume(0.0, None) == 0.0
    assert effective_resume(500.0, None) == 500.0       # can't tell — keep it
