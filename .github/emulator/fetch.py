"""python3 fetch.py <owner/repo> <run id or commit> <folder>: waits for the run, prints the test part of its log, saves the pictures."""
import base64, json, re, subprocess, sys, time
from pathlib import Path


def gh(path):
    return subprocess.run(['gh', 'api', path], capture_output=True, text=True, errors='replace').stdout


repo, run, out = sys.argv[1], sys.argv[2], Path(sys.argv[3])
out.mkdir(parents=True, exist_ok=True)
if not run.isdigit():
    for _ in range(12):
        ids = [r['id'] for r in json.loads(gh(f'repos/{repo}/actions/runs?head_sha={run}'))['workflow_runs'] if r['name'] == 'Emulator']
        if ids:
            break
        time.sleep(5)
    run = str(ids[0])
while True:
    r = json.loads(gh(f'repos/{repo}/actions/runs/{run}'))
    if r['status'] == 'completed':
        break
    time.sleep(5)
job = json.loads(gh(f'repos/{repo}/actions/runs/{run}/jobs'))['jobs'][0]
log = re.sub(r'(?m)^\ufeff?\S+Z ', '', gh(f"repos/{repo}/actions/jobs/{job['id']}/logs"))
for name, data in re.findall(r'===SHEET (sheet-\d+\.jpg)\n(.*?)\n===SHEETEND', log, re.S):
    (out / name).write_bytes(base64.b64decode(data.replace('\n', '')))
text = re.sub(r'===SHEET .*?===SHEETEND\n', '', log, flags=re.S)
(out / 'log.txt').write_text(text)
print('run', run, r['conclusion'], job['started_at'], job['completed_at'])
print('\n'.join(l for l in text.split('\n') if re.match(r'package:|  signed with|Android \d', l)))
report = re.search(r'===REPORT===.*?===END===', text, re.S)
print(report[0] if report else text.split('##[group]Run bash .github/emulator/sheets.sh')[0][-3500:])
print('pictures:', *sorted(p.name for p in out.glob('sheet-*.jpg')))
