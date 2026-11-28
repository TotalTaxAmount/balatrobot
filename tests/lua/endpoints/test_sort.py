"""Tests for src/lua/endpoints/sort.lua"""

import httpx
import pytest

from tests.lua.conftest import (
    api,
    assert_error_response,
    assert_gamestate_response,
    load_fixture,
)

# The client's `Card:get_nominal` ordering, mirrored here so the test checks
# the real comparator instead of only checking that the order changed.
NOMINAL = {
    "2": 2,
    "3": 3,
    "4": 4,
    "5": 5,
    "6": 6,
    "7": 7,
    "8": 8,
    "9": 9,
    "T": 10,
    "J": 10,
    "Q": 10,
    "K": 10,
    "A": 11,
}
FACE = {"J": 0.1, "Q": 0.2, "K": 0.3, "A": 0.4}
SUIT = {"D": 0.01, "C": 0.02, "H": 0.03, "S": 0.04}
SUIT_ORIGINAL = {"D": 0.001, "C": 0.002, "H": 0.003, "S": 0.004}


def modifier(card: dict, field: str) -> str | None:
    value = card["modifier"]
    return value.get(field) if isinstance(value, dict) else None


def client_nominal(card: dict, suit_sort: bool) -> float:
    mult = 1000.0 if suit_sort else 1.0
    if modifier(card, "enhancement") == "STONE":
        mult = -1000.0
    suit = card["key"][0]
    rank = card["key"][2]
    return (
        NOMINAL[rank]
        + SUIT[suit] * mult
        + SUIT_ORIGINAL[suit] * 0.0001 * mult
        + FACE.get(rank, 0.0)
        + 0.000001 * (1.0 - card["id"] / 1603301.0)
    )


def expected_ids(cards: list[dict], suit_sort: bool) -> list[int]:
    return [
        card["id"]
        for card in sorted(
            cards, key=lambda card: client_nominal(card, suit_sort), reverse=True
        )
    ]


class TestSortInSelectingHandState:
    """Test sorting the hand in SELECTING_HAND state."""

    @pytest.mark.parametrize("by,suit_sort", [("rank", False), ("suit", True)])
    def test_sort_hand(self, client: httpx.Client, by: str, suit_sort: bool) -> None:
        before = load_fixture(client, "rearrange", "state-SELECTING_HAND--hand.count-8")
        assert before["state"] == "SELECTING_HAND"
        cards = before["hand"]["cards"]
        assert len(cards) == 8

        response = api(client, "sort", {"by": by})
        after = assert_gamestate_response(response)
        assert after["state"] == "SELECTING_HAND"

        ids = [card["id"] for card in after["hand"]["cards"]]
        assert ids == expected_ids(cards, suit_sort)
        assert sorted(ids) == sorted(card["id"] for card in cards)

        # Sorting an already sorted hand is a no-op.
        repeat = assert_gamestate_response(api(client, "sort", {"by": by}))
        assert [card["id"] for card in repeat["hand"]["cards"]] == ids

    def test_sort_invalid_by(self, client: httpx.Client) -> None:
        load_fixture(client, "rearrange", "state-SELECTING_HAND--hand.count-8")
        assert_error_response(
            api(client, "sort", {"by": "value"}),
            "BAD_REQUEST",
            'sort by must be "rank" or "suit"',
        )


class TestSortOutsideSelectingHand:
    """The endpoint only applies while the hand is playable."""

    def test_sort_in_shop_fails(self, client: httpx.Client) -> None:
        load_fixture(
            client, "rearrange", "state-SHOP--jokers.count-4--consumables.count-2"
        )
        assert_error_response(
            api(client, "sort", {"by": "rank"}),
            "INVALID_STATE",
            "requires one of these states",
        )
