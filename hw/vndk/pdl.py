#!/usr/bin/env python3
"""Download a byte range of a remote file with parallel Range requests.

Usage: pdl.py OUT URL OFFSET LENGTH [THREADS]

Writes OUT (sparse, LENGTH bytes) from URL[OFFSET : OFFSET+LENGTH], 4 MiB per
request, THREADS connections at a time (default 8). Each finished 4 MiB slice
is appended to OUT.state, so a second run resumes where the first stopped.

Exit 0 when every slice is on disk, 1 otherwise. A server that answers 403
after a burst is normal here: the script backs off and keeps the slices it has.
Run 49456056860 lost the VNDK APEX on a 403 at slice 865 of 1095, after six
minutes of retries; the waits are longer now, one slow slice no longer kills
the others, and hw/vndk/fetch.sh calls this script again on the same state.
"""
import os
import queue
import sys
import threading
import time
import urllib.request

OUT, URL = sys.argv[1], sys.argv[2]
OFFSET, LENGTH = int(sys.argv[3]), int(sys.argv[4])
THREADS = int(sys.argv[5]) if len(sys.argv) > 5 else 8
CHUNK = 4 << 20
PART = OUT + ".part"
STATE = OUT + ".state"
NCH = (LENGTH + CHUNK - 1) // CHUNK

if not os.path.exists(PART):
    with open(PART, "wb") as f:
        f.truncate(LENGTH)
done = set()
if os.path.exists(STATE):
    done = {int(x) for x in open(STATE).read().split() if x.strip()}

q = queue.Queue()
for i in range(NCH):
    if i not in done:
        q.put(i)
state_lock = threading.Lock()
sf = open(STATE, "a")
counter = [0]
failed = []
start_time = time.time()


def worker():
    fd = os.open(PART, os.O_WRONLY)
    while True:
        try:
            i = q.get_nowait()
        except queue.Empty:
            os.close(fd)
            return
        a = i * CHUNK
        b = min(a + CHUNK, LENGTH) - 1
        ok = False
        for attempt in range(18):
            try:
                req = urllib.request.Request(
                    URL, headers={"Range": f"bytes={OFFSET + a}-{OFFSET + b}"})
                data = urllib.request.urlopen(req, timeout=180).read()
                if len(data) != b - a + 1:
                    raise IOError(f"short read {len(data)}")
                os.pwrite(fd, data, a)
                with state_lock:
                    sf.write(f"{i}\n")
                    sf.flush()
                    counter[0] += len(data)
                ok = True
                break
            except Exception as exc:                      # noqa: BLE001
                # 403 after a burst: wait longer each time, up to 3 minutes.
                print(f"slice {i} try {attempt + 1}: {exc}", file=sys.stderr,
                      flush=True)
                time.sleep(min(20 * (attempt + 1), 180))
        if not ok:
            with state_lock:
                failed.append(i)
            print(f"slice {i} failed after 18 tries, kept for the next run",
                  file=sys.stderr, flush=True)


threads = [threading.Thread(target=worker) for _ in range(THREADS)]
for t in threads:
    t.start()
while any(t.is_alive() for t in threads):
    time.sleep(20)
    print(f"{counter[0] / 1048576:8.1f} MiB  {time.time() - start_time:5.0f} s",
          flush=True)
for t in threads:
    t.join()
sf.close()

have = len(open(STATE).read().split())
if failed or have != NCH:
    print(f"INCOMPLETE: {len(failed)} slice(s) failed, {have} of {NCH} on disk, "
          f"run again to resume", file=sys.stderr)
    sys.exit(1)
os.replace(PART, OUT)
os.remove(STATE)
print(f"ok: {OUT} {LENGTH} bytes in {time.time() - start_time:.0f} s")
