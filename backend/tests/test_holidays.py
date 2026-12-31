"""Holiday trailers on the home screen: the right movies on the right days."""
import random
from collections import Counter
from datetime import date, timedelta
from types import SimpleNamespace as NS

import pytest

from app import holidays as h

LISTED = sorted({i for x in h.HOLIDAYS for i in x.movies})
XMAS = [NS(tmdb_id=990000 + i, universes=["christmas"]) for i in range(30)]
OTHERS = [NS(tmdb_id=800000 + i, universes=None) for i in range(100)]
# Two that are on a list and Christmas movies too, as in the real library
POOL = [NS(tmdb_id=i, universes=["christmas"] if i in (13485, 927, 9479) else []) for i in LISTED] + XMAS + OTHERS


def ids(d, pool=POOL, seed=1):
    return [m.tmdb_id for m in h.featured(pool, d, random.Random(seed))]


def names(d):
    return [x.name for x in h.HOLIDAYS if x.on(d)]


@pytest.mark.parametrize("d, want", [
    (date(2026, 12, 30), ["Christmas"]), (date(2026, 12, 31), ["New Year's", "Christmas"]),
    (date(2027, 1, 1), ["New Year's", "Christmas"]), (date(2027, 1, 6), ["Christmas"]),
    (date(2027, 1, 7), []), (date(2027, 2, 1), []), (date(2027, 2, 2), ["Groundhog Day"]),
    (date(2027, 2, 14), ["Valentine's Day"]), (date(2027, 4, 1), ["April Fools' Day"]),
    (date(2027, 5, 4), ["May the 4th"]), (date(2027, 6, 11), ["Jurassic Park"]),
    (date(2027, 6, 30), []), (date(2027, 7, 1), ["Independence Day"]),
    (date(2027, 7, 4), ["Independence Day"]), (date(2027, 7, 5), []),
    (date(2027, 7, 20), ["Moon landing"]), (date(2027, 10, 14), []),
    (date(2027, 10, 21), ["Back to the Future Day", "Halloween"]), (date(2027, 10, 31), ["Halloween"]),
    (date(2027, 11, 21), []), (date(2027, 11, 22), ["Thanksgiving"]),
    (date(2027, 11, 28), ["Thanksgiving"]), (date(2027, 11, 29), []), (date(2027, 11, 30), []),
])
def test_the_calendar(d, want):
    assert names(d) == want


def test_thanksgiving_is_the_fourth_thursday():
    assert [h.thanksgiving(y) for y in (2026, 2027, 2028, 2029)] == [
        date(2026, 11, 26), date(2027, 11, 25), date(2028, 11, 23), date(2029, 11, 22)]


def test_groundhog_day_again_and_again():
    assert ids(date(2027, 2, 2)) == [137] * 8


def test_jurassic_day_is_only_jurassic():
    assert sorted(ids(date(2027, 6, 11))) == sorted((329, 330, 331, 135397, 351286, 507086))


def test_half_of_christmas_is_something_else():
    for seed in range(30):
        got = ids(date(2026, 12, 20), seed=seed)
        tagged = [i for i in got if i >= 990000 or i in (13485, 927, 9479)]
        assert (len(got), len(tagged)) == (8, 4)


def test_new_years_goes_first_then_christmas():
    for seed in range(30):
        got = ids(date(2026, 12, 31), seed=seed)
        assert {2978, 13485} <= set(got) and len(set(got)) == 8
        assert sum(i >= 990000 or i in (927, 9479) for i in got) == 2


def test_a_short_list_is_filled_up_and_never_doubled():
    for d in (date(2027, 7, 20), date(2027, 7, 4), date(2027, 11, 25), date(2027, 5, 4)):
        got = ids(d)
        assert len(got) == 8 and max(Counter(got).values()) == 1
    assert {105, 165, 196} <= set(ids(date(2027, 10, 21)))


def test_today_is_where_the_people_are():
    assert abs((h.today() - date.today()).days) <= 1


def test_missing_movies_change_nothing():
    """No Groundhog Day on the shelf: an ordinary day, not an empty screen."""
    for d in (date(2027, 2, 2), date(2027, 6, 11), date(2027, 12, 25)):
        assert len(ids(d, OTHERS)) == 8
    assert ids(date(2027, 2, 2), []) == []


def test_every_day_of_the_year_has_trailers():
    d = date(2027, 1, 1)
    while d.year == 2027:
        assert len(ids(d)) == (6 if names(d) == ["Jurassic Park"] else 8), d
        d += timedelta(days=1)
