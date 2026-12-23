"""Smoke test the packaged application, never issue an authorized library search."""
import json
import subprocess
import sys

requests = [
    ("initialize", {"protocolVersion": "2025-06-18","clientInfo":{"name":"test","version":"1"},"capabilities":{}}),
    ("notifications/initialized", {}),
    ("tools/list", {}),
    ("tools/call", {"name":"glimmer_search","arguments":{"query":"SENTINEL","path":".."}}),
    ("tools/call", {"name":"read_file","arguments":{"query":"SENTINEL"}}),
    ("tools/call", {"name":"glimmer_search","arguments":{"query":"x"*81}}),
    ("ping", {}),
]
lines = []
for i,(method,params) in enumerate(requests):
    req = {"jsonrpc":"2.0","method":method,"params":params}
    if i != 1:
        req["id"] = str(i)
    lines.append(json.dumps(req))
res = subprocess.run([sys.argv[1],"--mcp"],input=("\n".join(lines)+"\n").encode(),
                     capture_output=True,check=True,timeout=25)
assert b"SENTINEL" not in res.stdout+res.stderr
rows = [json.loads(s) for s in res.stdout.splitlines()]
assert [r["id"] for r in rows] == ["0","2","3","4","5","6"]
assert rows[0]["result"]["protocolVersion"] == "2025-06-18"
assert [t["name"] for t in rows[1]["result"]["tools"]] == ["glimmer_search"]
assert all(r["error"]["code"] == -32602 for r in rows[2:5])
assert rows[-1]["result"] == {}
print("PASS MCP stdio, single read-only tool, no path, no echo and no unknown tools")
