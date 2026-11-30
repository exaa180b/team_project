"""Concurrency test: two transactions update the same song at the same time

each reads song's popularity, waits, then writes what it read + 1. 2 updates -> score should bump by 2.
postgres default READ COMMITTED means both commit but score only goes up by 1. One update is lost
REPEATABLE READ means transaction fails w serialization error so nothings lost

run from the repo root (uses DATABASE_URL from .env): python tests/concurrency_test.py
puts the song's popularity back how it was at the end
"""
import os
import threading
import time

import psycopg
from dotenv import load_dotenv

load_dotenv()
URL = os.environ["DATABASE_URL"]
SONG_ID = 3012


def bump_popularity(isolation, name, results):
    with psycopg.connect(URL, autocommit=True) as conn:
        try:
            conn.execute(f"BEGIN ISOLATION LEVEL {isolation}")
            old = conn.execute("SELECT popularity FROM song WHERE song_id = %s", (SONG_ID,)).fetchone()[0]
            time.sleep(2)   # other transaction runs while this one waits
            conn.execute("UPDATE song SET popularity = %s WHERE song_id = %s", (old + 1, SONG_ID))
            conn.execute("COMMIT")
            results[name] = f"read {old}, wrote {old + 1}, committed"
        except psycopg.errors.SerializationFailure:
            conn.execute("ROLLBACK")
            results[name] = f"read {old}, then failed: could not serialize access due to concurrent update"


def run(isolation, start):
    with psycopg.connect(URL, autocommit=True) as conn:
        conn.execute("UPDATE song SET popularity = %s WHERE song_id = %s", (start, SONG_ID))

    results = {}
    a = threading.Thread(target=bump_popularity, args=(isolation, "A", results))
    b = threading.Thread(target=bump_popularity, args=(isolation, "B", results))
    a.start()
    time.sleep(0.5)   # B starts while A still waiting
    b.start()
    a.join()
    b.join()

    with psycopg.connect(URL) as conn:
        final = conn.execute("SELECT popularity FROM song WHERE song_id = %s", (SONG_ID,)).fetchone()[0]
    print(f"{isolation}:")
    print(f"  transaction A: {results['A']}")
    print(f"  transaction B: {results['B']}")
    print(f"  popularity went from {start} to {final} after two updates")
    return results, final


with psycopg.connect(URL) as conn:
    original = conn.execute("SELECT popularity FROM song WHERE song_id = %s", (SONG_ID,)).fetchone()[0]
start = 70

results, final = run("READ COMMITTED", start)
lost = "failed" not in results["B"] and final == start + 1
print("  PASS: the lost update happened, as expected" if lost else "  FAIL: expected a lost update")
print()

results, final = run("REPEATABLE READ", start)
blocked = "failed" in results["B"] and final == start + 1
print("  PASS: the second update was rejected, so nothing was lost" if blocked else "  FAIL: expected B to be rejected")

with psycopg.connect(URL, autocommit=True) as conn:
    conn.execute("UPDATE song SET popularity = %s WHERE song_id = %s", (original, SONG_ID))
