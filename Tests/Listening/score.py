"""Offline listening benchmark. Print a blank packet or score JSON from stdin."""
import argparse
from decimal import Decimal
import json
import re
import sys

SOURCES = ("chapter", "lecture", "scan")
DIMENSIONS = ("accuracy", "conversation", "storytelling", "learning", "audio")
BLOCKERS = ("factual_error", "missing_conclusion", "inaudible_speech", "hidden_gap")


def blank():
    review = dict(listener="", ratings=dict.fromkeys(DIMENSIONS), concerns=None)
    edition = dict(audio_sha256="", requested_seconds=300, measured_seconds=None,
                   evidence="", omissions="", checks=dict.fromkeys(BLOCKERS),
                   reviews=[review] * 3)
    return dict(revision="", editions=dict.fromkeys(SOURCES, edition))


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def positive(value):
    return type(value) in (int, Decimal) and value > 0


def assess(edition, revision):
    requested = edition.get("requested_seconds")
    measured = edition.get("measured_seconds")
    audio = edition.get("audio_sha256")
    checks = edition.get("checks", {})
    failures = {key for key in BLOCKERS if checks.get(key) is True}
    if requested != 300:
        failures.add("benchmark requires a 300-second request")
    if positive(measured) and measured > 300:
        failures.add("overrun")

    lines = [f"Audio {audio or 'pending'}",
             f"Measured/requested seconds {measured}/{requested}",
             f"Evidence {edition.get('evidence')}", f"Omissions {edition.get('omissions')}"]
    ready = (re.fullmatch("[a-fA-F0-9]{40}", revision or "")
             and re.fullmatch("[a-fA-F0-9]{64}", audio or "")
             and positive(requested) and positive(measured)
             and filled(edition.get("evidence")) and filled(edition.get("omissions"))
             and all(type(checks.get(key)) is bool for key in BLOCKERS))

    values = []
    listeners = set()
    reviews = edition.get("reviews", [])
    for review in reviews:
        listener = (review.get("listener") or "").strip()
        if listener:
            listeners.add(listener.casefold())
        ratings = review.get("ratings", {})
        row = []
        for key in DIMENSIONS:
            value = ratings.get(key)
            if positive(value) and 1 <= value <= 10:
                values.append(value)
                row.append(f"{key}={value}")
            else:
                row.append(f"{key}=-")
        lines.append((listener or "Anonymous") + "  " + " ".join(row))
        concerns = review.get("concerns")
        if not isinstance(concerns, list):
            ready = False
            continue
        for concern in concerns:
            kind = concern.get("kind")
            at = concern.get("at")
            detail = concern.get("detail")
            lines.append(f"{at} {kind} {detail}")
            if kind in BLOCKERS:
                failures.add(kind)
            if (kind not in (*BLOCKERS, "note") or not filled(detail)
                    or not re.fullmatch(r"\d+:[0-5]\d", at or "")):
                ready = False

    complete = len(listeners) == len(reviews) == 3 and len(values) == 15
    mean = f"{sum(values)/15:.5f}" if complete else "pending"
    if complete and sum(values) < Decimal("142.5"):
        failures.add("mean below 9.5")
    if failures:
        lines.append("Blocked by " + ", ".join(sorted(failures)))
    status = 1 if failures else 0 if ready and complete else 2
    return status, f"{len(values)}/15  mean {mean}  listeners {len(listeners)}/3", lines


def report(packet):
    revision = packet.get("revision")
    print("Candidate", revision or "pending")
    statuses = []
    for source in SOURCES:
        code, score, lines = assess(packet["editions"].get(source, {}), revision)
        statuses.append(code)
        print(source, ("PASS", "FAIL", "PENDING")[code], score)
        for line in lines:
            print("  ", line)
    return 1 if 1 in statuses else max(statuses)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blank", action="store_true")
    if parser.parse_args().blank:
        print(json.dumps(blank(), indent=2))
    else:
        try:
            sys.exit(report(json.load(sys.stdin, parse_float=Decimal)))
        except (ValueError, KeyError, TypeError, AttributeError) as error:
            parser.error(f"Invalid review packet ({error}). Compare with --blank.")
