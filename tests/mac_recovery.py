"""Exercise the exact inline trusted workflow script with synthetic API responses."""
import json
import textwrap
from pathlib import Path
from unittest.mock import patch

src=Path(".github/workflows/prune-recovered.yml").read_text().split("        run: |\n",1)[1]
ns={"__name__":"test"}
exec(textwrap.dedent(src),ns)
repo={"id":1}
red=dict(repository=repo,head_repository=repo,head_branch="main",path=ns["MAC"],event="push",
         workflow_id=4,head_sha="A",status="completed",conclusion="failure",id=15,run_number=15,run_attempt=1,updated_at="01")
green=dict(red,conclusion="success",id=16,run_number=16,event="workflow_dispatch",updated_at="02")
job=dict(name="mac",conclusion="cancelled",check_run_url="checks/111",steps=[],runner_name=None)
notes=[{"message":"The job was not acquired by Runner of type hosted even after multiple attempts"}]
calls=[]
def pages(endpoint,field):
    if field=="workflow_runs":return [red,green]
    return [job] if endpoint.startswith("runs/15/") else [dict(name="mac",conclusion="success")]
def api(endpoint,method="GET"):
    if method!="GET":calls.append((endpoint,method))
    return red if endpoint=="runs/15" else green
ns.update(api=api,pages=pages)
def trigger(run):
    calls.clear()
    ns["clean"](dict(repository=repo,workflow_run=run))
    return calls
with patch("subprocess.check_output",side_effect=lambda cmd:json.dumps(notes if "annotations" in cmd[-1] else {"sha":"A"})):
    assert trigger(red)==[("runs/15/rerun","POST")]
    for extra in [{"run_attempt":4},{"conclusion":"cancelled"},{"event":"pull_request"},{"head_repository":{"id":2}},
                  {"head_branch":"dev"},{"path":"windows.yml"},{"head_sha":"B"}]:
        assert not trigger(dict(red,**extra))
    job["steps"]=[{"name":"compile"}]
    assert not trigger(red)
    job["steps"]=[]
    assert trigger(green)==[("runs/15","DELETE")]
    green["head_sha"]="B"
    assert not trigger(green)
    green["head_sha"]="A"
    notes.clear()
    assert not trigger(red) and not trigger(green)
    job["conclusion"]="failure"
    assert not trigger(red)
    assert trigger(green)==[("runs/15","DELETE")]
    print("PASS capacity-only retries, attempt cap, SHA, branch, fork, event and verified cleanup")
