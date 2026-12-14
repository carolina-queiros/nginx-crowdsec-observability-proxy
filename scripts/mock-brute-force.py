#!/usr/bin/env python3
"""Sends a burst of POSTs to /api/login and counts the answers, to check the
nginx rate limit (5 req/s, burst 10). Run it from another machine:
    python3 scripts/mock-brute-force.py http://<proxy-ip>/api/login
"""
import sys
import time
import urllib.error
import urllib.request
from collections import Counter

TARGET = sys.argv[1] if len(sys.argv) > 1 else "http://localhost/api/login"
REQUESTS = 30
PAUSE = 0.05  # ~20 req/s, well over the limit


def main():
    print(f"[*] {REQUESTS} POSTs to {TARGET}")
    seen = Counter()
    for i in range(1, REQUESTS + 1):
        try:
            req = urllib.request.Request(TARGET, data=b"user=admin&pass=x", method="POST")
            with urllib.request.urlopen(req, timeout=3) as resp:
                code = resp.status
        except urllib.error.HTTPError as e:
            code = e.code
        except OSError as e:
            code = f"no answer ({e.__class__.__name__})"
        seen[code] += 1
        print(f"[{i:02}] {code}")
        time.sleep(PAUSE)
    print("[+] summary: " + ", ".join(f"{code} x{n}" for code, n in seen.items()))


if __name__ == "__main__":
    main()
