"""Two consecutive allocation failures must not terminate the Swift index service."""
import json
import pathlib
import subprocess
import sys
import threading

root = pathlib.Path(sys.argv[1]).resolve()
args = [root / "digup.exe", "index-service", "--backfill", "--new-limit", "0",
        "--index", root / "index", "--linger", "0", root / "fixtures"]
with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                      stderr=subprocess.PIPE, text=True) as proc:
    timer = threading.Timer(45, proc.kill)
    timer.start()
    try:
        events = [json.loads(line) for line in proc.stdout]
        log = proc.stderr.read()
        assert proc.wait() == 0, log
        assert log.count("ZE_RESULT_ERROR_OUT_OF_HOST_MEMORY") == 2, log
        assert not any(e.get("fatal") for e in events), events
        assert [e["state"] for e in events if e["event"] == "file"] == ["done"], events
        print("Recovered and committed the pending file exactly once")
    finally:
        timer.cancel()
