"""Collect the license files of the locked third-party sources, without build paths."""
import json, subprocess
from pathlib import Path
metadata = json.loads(subprocess.check_output(["cargo","metadata","--format-version","1","--locked"]))
lines = ["Office reader · Third-party notices\n"]
for p in sorted(metadata["packages"],key=lambda p:p["id"]):
    if not p["source"]: continue
    lines.append('\n'+p['name']+' '+p['version']+' · '+str(p['license']))
    lines.append('https://crates.io/crates/'+p['name']+'/'+p['version'])
    root = Path(p['manifest_path']).parent
    for path in sorted(root.iterdir(),key=lambda f:f.name):
        if path.name.upper().startswith(('LICENCE','LICENSE','NOTICE','COPYING','COPYRIGHT')) and path.is_file():
            lines.append(path.read_text(encoding='utf-8',errors='replace'))
Path('target/Office-Licenses.txt').write_bytes('\n'.join(lines).encode())
