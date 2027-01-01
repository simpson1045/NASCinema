"""After the last episode: which show comes on next (2027-01-01)."""
from app.api.shows import _next_up
from app.similar import best


def show(name, *genres, tmdb=None, rating=7.0):
    return {"name": name, "tmdb_id": tmdb if tmdb is not None else hash(name) % 9999 + 1, "genres": list(genres), "rating": rating}


SHOWS = [
    show("Police Squad!", "Comedy", "Crime", tmdb=1),
    show("The Office", "Comedy", tmdb=2, rating=8.6),
    show("Home Improvement", "Comedy", tmdb=3, rating=7.2),
    show("Family Guy", "Animation", "Comedy", tmdb=4),
    show("Andor", "Sci-Fi & Fantasy", "Action & Adventure", "Drama", tmdb=5),
    show("The Mandalorian", "Sci-Fi & Fantasy", "Action & Adventure", tmdb=6),
    show("Cosmos", "Documentary", tmdb=7),
]


def name(genres, shows=SHOWS, related=None):
    hit = best(genres, shows, related)
    return hit and hit["name"]


def test_the_closest_one():
    assert name(["Comedy", "Crime"]) == "Police Squad!"
    assert name(["Comedy"]) == "The Office"  # as close as Home Improvement, better liked


def test_what_tmdb_names_goes_first():
    assert name(["Comedy"], related=[3]) == "Home Improvement"
    assert name(["Sci-Fi & Fantasy", "Action & Adventure"], related=[5, 6]) == "The Mandalorian"


def test_a_cartoon_does_not_follow_a_live_show():
    assert name(["Comedy"], [SHOWS[3]]) is None


def test_nothing_alike_means_nothing():
    assert name(["Reality"]) is None
    assert name(None) is None
    assert name(["Comedy"], []) is None


def test_shows_tmdb_does_not_know_never_start_by_themselves():
    assert name(["Comedy"], [show("Home videos", "Comedy", tmdb=0)]) is None


def ep(n, pos=0.0, watched=False, at=None):
    return {"id": n, "position": pos, "watched": watched, "updated_at": at}


def test_an_episode_put_back_to_the_start_is_the_next_one():
    """Asleep: E2 and E3 rolled by and were set back. The next one is E2, not E4."""
    eps = [ep(1, 1290, True, "2027-01-01T01"), ep(2, 0, False, "2027-01-01T03"), ep(3, 0, False, "2027-01-01T04"), ep(4)]
    assert _next_up(eps)["id"] == 2


def test_next_up_as_before():
    assert _next_up([ep(1, 1290, True, "a"), ep(2)])["id"] == 2
    assert _next_up([ep(1, 1290, True, "a"), ep(2, 400, False, "b"), ep(3)])["id"] == 2
    assert _next_up([ep(1), ep(2)])["id"] == 1
    assert _next_up([ep(1, 1290, True, "a")]) is None
