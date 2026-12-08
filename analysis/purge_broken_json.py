"""Scan results/raw for broken JSON files and delete them.

Truncated files (typically produced when a worker process is killed
mid-write) would break the coverage audit and suite runners; this script
removes them so the runners can re-execute those instances.

Module usage:
    python -I analysis/purge_broken_json.py

Input:
    results/raw/<family>/*.json (excluding _DONE* markers).

Output:
    Deletes every unparsable JSON file and prints its name plus the parse
    error; a final count is printed.

Exit code: 0 on success (a nonzero count of removed files is expected
behavior, not an error).
"""
import glob
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")

bad = []
for path in glob.glob(os.path.join(RAW, "*", "*.json")):
    if os.path.basename(path).startswith("_DONE"):
        continue
    try:
        with open(path, encoding="utf-8") as f:
            json.load(f)
    except (json.JSONDecodeError, UnicodeDecodeError) as exc:
        bad.append((path, str(exc)[:60]))

for path, err in bad:
    os.remove(path)
    print("removed", os.path.basename(path), "-", err)
print("total bad:", len(bad))
