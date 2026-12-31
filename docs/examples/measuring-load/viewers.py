"""Acts like several people who have TableScope open, and measures how long the server takes to answer.

python viewers.py http://localhost:8840/tablescope/web load800 --viewers 20 --interval 3
"""
import argparse
import json
import statistics
import threading
import time
import urllib.request

parser = argparse.ArgumentParser()
parser.add_argument("base_url")
parser.add_argument("database")
parser.add_argument("--viewers", type=int, default=1)
parser.add_argument("--interval", type=float, default=5, help="seconds between refreshes")
parser.add_argument("--rounds", type=int, default=5, help="refreshes of each viewer")
parser.add_argument("--one-session", action="store_true", help="look at one session instead of all")
parser.add_argument("--together", action="store_true", help="refresh at the same moment instead of spread evenly")
options = parser.parse_args()

database_url = f"{options.base_url}/api/databases/{options.database}"
times = []
errors = []


def get(path):
    # The app gives up after 10 seconds too
    with urllib.request.urlopen(database_url + path, timeout=10) as response:
        return json.load(response)


def view(number, stats_path):
    if not options.together:
        time.sleep(options.interval * number / options.viewers)
    start = time.monotonic()
    for round_number in range(1, options.rounds + 1):
        try:
            # With a session selected, the app also checks that it is still the same one
            if options.one_session:
                get("/sessions")
            before = time.monotonic()
            get(stats_path)
            times.append((time.monotonic() - before) * 1000)
        except Exception as error:
            errors.append(error)
        if round_number < options.rounds:
            time.sleep(max(0, start + options.interval * round_number - time.monotonic()))


stats_path = "/stats"
if options.one_session:
    stats_path += f"?session_id={get('/sessions')['sessions'][-1]['session_id']}"
print(f"{len(get(stats_path)['tables'])} tables, {options.viewers} viewers, every {options.interval:g} seconds")

threads = [threading.Thread(target=view, args=(number, stats_path)) for number in range(options.viewers)]
for thread in threads:
    thread.start()
for thread in threads:
    thread.join()

if times:
    print(f"{len(times)} answers: median {statistics.median(times):.0f} ms, slowest {max(times):.0f} ms")
print(f"{len(errors)} errors", *set(map(str, errors)))
