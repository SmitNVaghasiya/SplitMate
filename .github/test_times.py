"""Prints how long each test took, slowest first, from `flutter test --file-reporter json`."""
import collections
import json
import sys

starts, suites, rows = {}, {}, []
for line in open(sys.argv[1], encoding="utf-8"):
    e = json.loads(line)
    if e["type"] == "suite":
        suites[e["suite"]["id"]] = e["suite"]["path"].replace("\\", "/").split("splitmate_flutter/")[-1]
    elif e["type"] == "testStart":
        t = e["test"]
        starts[t["id"]] = (e["time"], t["suiteID"], t["name"])
    elif e["type"] == "testDone" and not e["hidden"]:
        began, suite, name = starts[e["testID"]]
        rows.append((e["time"] - began, suites[suite], name, e["result"]))

files = collections.defaultdict(lambda: [0, 0])
for ms, path, _, _ in rows:
    files[path][0] += 1
    files[path][1] += ms
print(f"{len(rows)} tests, {sum(r[0] for r in rows) / 1000:.1f} s of test time, "
      f"{sum(1 for r in rows if r[3] != 'success')} not passing")
for path, (count, ms) in sorted(files.items(), key=lambda f: -f[1][1]):
    print(f"FILE {ms / 1000:7.2f} s  {count:4d}  {path}")
# The screen matrix has hundreds of near-equal entries; only its slowest ten are listed.
screens = 0
for ms, path, name, result in sorted(rows, reverse=True):
    if path.endswith("screenshots_test.dart") and result == "success":
        screens += 1
        if screens > 10:
            continue
    print(f"TEST {ms:6d} ms  {result:7s}  {path}  {name}")
