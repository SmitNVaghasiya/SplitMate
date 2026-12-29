"""Drives an app on the Android emulator with adb only. See README.md."""
import contextlib, os, re, shlex, sqlite3, subprocess, sys, time, traceback, xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(os.environ.get('OUT', 'emulator-out'))
OUT.mkdir(parents=True, exist_ok=True)
results, _shots = [], [0]
STOP_AT = time.time() + 60 * float(os.environ.get('MINUTES', 12))  # after this every step fails at once, so the report still comes


class Fail(Exception):
    pass


def adb(*args, timeout=90, check=True, binary=False):
    p = subprocess.run(['adb', *map(str, args)], capture_output=True, timeout=timeout)
    if check and p.returncode:
        raise Fail(f"adb {' '.join(map(str, args))[:200]}: {(p.stderr or p.stdout).decode(errors='replace')[:600]}")
    return p.stdout if binary else p.stdout.decode(errors='replace')


def sh(cmd, **kw):
    return adb('shell', cmd, **kw)


# ---------------------------------------------------------------- reading the screen
def nodes():
    """Everything on the screen as dicts: label (text, description and hint), cls, box, checked, enabled..."""
    if time.time() > STOP_AT:
        raise Fail('out of time')
    for _ in range(9):
        out = sh('uiautomator dump /sdcard/ui.xml 2>&1', check=False)
        if 'dumped' in out:
            xml = adb('exec-out', 'cat', '/sdcard/ui.xml', binary=True)
            with contextlib.suppress(ET.ParseError):
                ns = [_node(n) for n in ET.fromstring(xml).iter('node')]
                slow = next((n for n in ns if "isn't responding" in n['label']), None)
                if not slow:
                    return ns
                print('  the phone says:', slow['label'], flush=True)  # a small runner is slow: press Wait
                x, y = middle(next(n for n in ns if n['text'] == 'Wait'))
                sh(f'input tap {x} {y}')
        time.sleep(1)
    raise Fail(f'cannot read the screen: {out.strip()[:200]}')


def _node(n):
    a = n.attrib
    box = tuple(map(int, re.findall(r'-?\d+', a.get('bounds', '[0,0][0,0]'))))
    parts = [a.get(k, '') for k in ('text', 'content-desc', 'hint')]
    return dict(label='\n'.join(p for p in parts if p), text=parts[0], desc=parts[1], hint=parts[2], box=box,
                cls=a.get('class', '').split('.')[-1], id=a.get('resource-id', ''), pkg=a.get('package', ''),
                **{k: a.get(k) == 'true' for k in ('clickable', 'checked', 'checkable', 'enabled', 'selected', 'scrollable', 'password')})


def screen():
    """All words on the screen, one string."""
    return '\n'.join(n['label'] for n in nodes() if n['label'])


def _match(ns, want, exact, cls):
    rx = re.compile(want, re.I | re.S)
    hit = [n for n in ns if (cls is None or n['cls'] == cls) and n['label']
           and (any(rx.fullmatch(l) for l in [n['label'], *n['label'].split('\n')]) if exact else rx.search(n['label']))]
    area = lambda n: (n['box'][2] - n['box'][0]) * (n['box'][3] - n['box'][1])
    return [n for n in sorted(hit, key=area) if area(n) > 0]


def find(want, exact=False, cls=None, timeout=25, scroll=False, required=True):
    """The smallest element whose words match the regex. An exact line match wins.
    scroll=True also looks further down, and then back up to the top."""
    end, begin, move, last = time.time() + timeout, time.time(), swipe_up, None
    while True:
        ns = nodes()
        hit = _match(ns, want, True, cls) or ([] if exact else _match(ns, want, False, cls))
        if hit:
            return hit[0]
        if scroll and time.time() > begin + 4:
            now = [n['label'] for n in ns]
            if now == last:  # the end of the list
                if move is swipe_down:
                    break
                move, last = swipe_down, None
                continue
            last = now
            move()
        elif time.time() > end:
            break
        else:
            time.sleep(0.7)
    if required:
        raise Fail(f'not on the screen: {want!r}')


def see(*wants, timeout=25, scroll=False):
    for w in wants:
        find(w, timeout=timeout, scroll=scroll)


def not_see(*wants):
    text = screen()
    for w in wants:
        if re.search(w, text, re.I | re.S):
            raise Fail(f'should not be on the screen: {w!r}')


def gone(want, timeout=15):
    end = time.time() + timeout
    while re.search(want, screen(), re.I | re.S):
        if time.time() > end:
            raise Fail(f'still on the screen: {want!r}')
        time.sleep(0.7)


def check(ok, message):
    if not ok:
        raise Fail(message)


# ---------------------------------------------------------------- touching the screen
def middle(n):
    x1, y1, x2, y2 = n['box']
    return (x1 + x2) // 2, (y1 + y2) // 2


def tap(want, times=1, wait=1.0, **kw):
    """times=2 is a quick double press, to look for things saved twice."""
    n = want if isinstance(want, dict) else find(want, **kw)
    tap_xy(*middle(n), times=times, wait=wait)
    return n


def tap_xy(x, y, times=1, wait=1.0):
    sh(' & '.join([f'input tap {x} {y}'] * times) + '; wait')
    time.sleep(wait)


def long_press(want, **kw):
    x, y = middle(find(want, **kw))
    sh(f'input swipe {x} {y} {x} {y} 900')
    time.sleep(1)


def size():
    s = re.findall(r'(\d+)x(\d+)', sh('wm size'))[-1]
    w, h = map(int, s)
    land = 'SurfaceOrientation: 1' in sh('dumpsys input', check=False) or 'mCurrentRotation=ROTATION_90' in sh('dumpsys window displays', check=False)
    return (h, w) if land else (w, h)


def swipe_up(part=0.45):
    w, h = size()
    sh(f'input swipe {w // 2} {int(h * .72)} {w // 2} {int(h * (.72 - part))} 350')
    time.sleep(0.8)


def swipe_down(part=0.45):
    w, h = size()
    sh(f'input swipe {w // 2} {int(h * .30)} {w // 2} {int(h * (.30 + part))} 350')
    time.sleep(0.8)


def key(name, wait=0.8):
    sh(f'input keyevent {name}')
    time.sleep(wait)


def back(wait=1.0):
    key('KEYCODE_BACK', wait)


def type_text(text):
    """ASCII only: that is all `adb input text` can type."""
    sh('input text ' + shlex.quote(text.replace(' ', '%s')))
    time.sleep(0.6)


def fields():
    return [n for n in nodes() if n['cls'] == 'EditText']


def type_in(want, text, clear=True, **kw):
    """want: words of the field (its hint or label), or its place on the screen (0 is the first)."""
    n = fields()[want] if isinstance(want, int) else find(want, cls='EditText', **kw)
    tap(n)
    if clear:
        sh('input keyevent KEYCODE_MOVE_END; input keyevent ' + ' '.join(['KEYCODE_DEL'] * 40))
    type_text(text)


def hide_keyboard():
    if 'mInputShown=true' in sh('dumpsys input_method'):
        back()


def rotate(landscape=True):
    sh(f'settings put system accelerometer_rotation 0; settings put system user_rotation {1 if landscape else 0}')
    time.sleep(2)


def internet(on):
    sh(f'svc wifi {"enable" if on else "disable"}; svc data {"enable" if on else "disable"}')
    time.sleep(3)


def shot(name):
    _shots[0] += 1
    f = OUT / f"{_shots[0]:02d}-{re.sub(r'[^A-Za-z0-9]+', '-', name)[:50]}.png"
    f.write_bytes(adb('exec-out', 'screencap', '-p', binary=True))
    return f


# ---------------------------------------------------------------- the app
def install(apk, update=False):
    """update=True installs over the app that is there and keeps its data, like a tap on the APK does."""
    # Our APKs hold the app for arm64 only; a small library for x86_64 inside makes the emulator pick the wrong half.
    out = adb('install', '--abi', 'arm64-v8a', *(['-r'] if update else []), apk, timeout=300)
    check('Success' in out, out[-400:])


def version(pkg):
    d = sh(f'dumpsys package {pkg}')
    return re.search(r'versionCode=(\d+)', d)[1], re.search(r'versionName=(\S+)', d)[1]


def start(pkg, wait=6):
    sh(f'monkey -p {pkg} -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1')
    time.sleep(wait)


def stop(pkg):
    """Kills the app at once, as when the phone needs the memory."""
    sh(f'am force-stop {pkg}')
    time.sleep(1)


def grant(pkg, *permissions):
    for p in permissions:
        sh(f'pm grant {pkg} android.permission.{p}', check=False)


def push(local, remote):
    adb('push', local, remote)
    sh(f'content call --uri content://media --method scan_volume --arg external_primary >/dev/null 2>&1', check=False)


def files(folder):
    """{path: md5} of every file below a folder on the phone."""
    out = sh(f"cd {shlex.quote(folder)} 2>/dev/null && find . -type f -exec md5sum {{}} +", check=False)
    return {p[2:]: m for m, p in re.findall(r'^([0-9a-f]{32})\s+(.+?)\r?$', out, re.M)}


def database(path, name):
    """Copies a SQLite file (with its -wal) from the phone and gives {table: rows}."""
    d = OUT / 'data' / name
    d.mkdir(parents=True, exist_ok=True)
    for end in ('', '-wal', '-shm'):
        adb('pull', path + end, d / ('db' + end), check=False)
    con = sqlite3.connect(d / 'db')
    con.row_factory = sqlite3.Row
    tables = [r[0] for r in con.execute("select name from sqlite_master where type='table' and name not like 'sqlite_%'")]
    return {t: [dict(r) for r in con.execute(f'select * from "{t}"')] for t in tables}


def lost_rows(before, after):
    """What the update changed: a row that is gone, or an old column with another value. New columns are fine."""
    bad = []
    for t, rows in before.items():
        if t in ('android_metadata',):
            continue
        new = [dict(r) for r in after.get(t, [])]
        for r in rows:
            hit = next((n for n in new if all(k not in n or n[k] == v for k, v in r.items())), None)
            if hit is None:
                bad.append(f'{t}: {r}')
            else:
                new.remove(hit)
    return bad


# ---------------------------------------------------------------- steps and report
@contextlib.contextmanager
def step(name):
    """One line in the report. A failed step gets a picture and the words on the screen, and the next step still runs."""
    print(f'>>> {name} ({(time.time() - STOP_AT) / 60 + float(os.environ.get("MINUTES", 12)):.1f} min)', flush=True)
    try:
        yield
        results.append((name, 'PASS', ''))
        with contextlib.suppress(Exception):
            shot(name)
    except Exception as e:
        results.append((name, 'FAIL', str(e)[:500]))
        if not isinstance(e, (Fail, subprocess.TimeoutExpired)):
            traceback.print_exc()
        with contextlib.suppress(Exception):
            shot('FAIL ' + name)
            print('--- on the screen:')
            for n in nodes():
                if n['label'] or n['cls'] == 'EditText':
                    print(f"  {n['cls']:12.12} {n['box']} {n['label']!r}"[:260])
    print(f'<<< {results[-1][1]} {results[-1][2]}', flush=True)


def done(pkg):
    """Crashes, report, exit code. Call it last."""
    log = adb('logcat', '-d', timeout=120)
    (OUT / 'logcat.txt').write_text(log)
    bad = re.findall(r'^.*(?:FATAL EXCEPTION|ANR in|E flutter\s*:|AndroidRuntime: (?:java|Caused)).*$', log, re.M)
    print(f'===REPORT=== {pkg} {version(pkg)}')
    for name, r, why in results:
        print(f'{r} | {name}' + (f' | {why}' if why else ''))
    print(f'crash or error lines in the phone log: {len(bad)}')
    for line in bad[:25]:
        print('  ' + line[:300])
    print('===END===', flush=True)
    sys.exit(any(r == 'FAIL' for _, r, _ in results))
