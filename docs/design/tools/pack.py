"""Repack edited screen templates into the single-file bundle.

usage: pack.py <original bundle> <screens dir> <root_extra.html> <out bundle> [Name1,Name2 ...]

The original bundle ("SplitMate — full app UI (1).html") is a nested bundle:
root manifest -> one gzipped HTML page per screen -> each page has its own
manifest (React runtime, fonts) + a template. We swap each page's template
for docs/design/screens/<Name>.html and swap the Lato font bytes for Inter.
"""
import base64
import gzip
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
orig, sdir, extra, out = (os.path.abspath(a) for a in sys.argv[1:5])
only = set(sys.argv[5].split(',')) if len(sys.argv) > 5 and sys.argv[5] else None
os.chdir(HERE)

H = open(orig, encoding='utf-8').read()


def find(src, t):
    return re.search(r'(<script type="__bundler/%s">)(.*?)(</script>)' % t, src, re.S)


def setblk(src, t, val):
    m = find(src, t)
    return src[:m.start(2)] + val + src[m.end(2):]


def dec(e):
    b = base64.b64decode(e['data'])
    return gzip.decompress(b) if e.get('compressed') else b


def enc(b, e):
    e = dict(e)
    e['data'] = base64.b64encode(gzip.compress(b, 9) if e.get('compressed') else b).decode()
    return e


def jdump(o):
    return json.dumps(o, ensure_ascii=False).replace('</', r'<\/')


# Lato 400/700/900 slots -> Inter 400/600/700 (softer, cleaner weights)
INTER = {}
for w_old, w_new in (('400', '400'), ('700', '600'), ('900', '700')):
    for sub in ('latin', 'latin-ext'):
        INTER[(w_old, sub)] = open(f'inter/inter-{sub}-{w_new}.woff2', 'rb').read()

TOKENS = open(os.path.join(os.path.dirname(HERE), 'tokens.css'), encoding='utf-8').read()
man = json.loads(find(H, 'manifest').group(2))
tpl = json.loads(find(H, 'template').group(2))
names = re.findall(r'<h2>(\w+)</h2><iframe src="about:blank#([0-9a-f-]+)"', tpl)

if only:
    missing = only - {n for n, _ in names}
    if missing:
        sys.exit('unknown screens: %s' % sorted(missing))
    tpl = re.sub(r'<section class="board"><h2>(\w+)</h2>.*?</section>\n?',
                 lambda m: m.group(0) if m.group(1) in only else '', tpl, flags=re.S)
    names = [(n, u) for n, u in names if n in only]

for name, u in names:
    page = dec(man[u]).decode('utf-8')
    pman = json.loads(find(page, 'manifest').group(2))
    ptpl = json.loads(find(page, 'template').group(2))
    for sub, w, fu in re.findall(
            r'/\* (latin(?:-ext)?) \*/\s*@font-face \{[^}]*?font-weight: (\d+);[^}]*?url\("([0-9a-f-]+)"\)', ptpl, re.S):
        pman[fu] = enc(INTER[(w, sub)], pman[fu])
    new = open(os.path.join(sdir, name + '.html'), encoding='utf-8').read()
    # always inject the live tokens.css (replaces the copy baked in at retheme time)
    new = re.sub(r'<style>/\* SplitMate design tokens.*?</style>', lambda m: '<style>' + TOKENS + '</style>', new, count=1, flags=re.S)
    page = setblk(page, 'template', jdump(new))
    page = setblk(page, 'manifest', jdump(pman))
    man[u] = enc(page.encode('utf-8'), man[u])

tpl = re.sub(r'<style>.*?</style>', lambda m: open(extra, encoding='utf-8').read(), tpl, count=1, flags=re.S)
tpl = tpl.replace('<body>', '<body>\n' + open('toolbar.html', encoding='utf-8').read(), 1)
H = setblk(H, 'template', jdump(tpl))
H = setblk(H, 'manifest', jdump(man))
H = H.replace('background: #faf9f5', 'background: #F7F6F2')
open(out, 'w', encoding='utf-8').write(H)
print('packed', len(names), 'screens ->', out, len(H) // 1024, 'KB')
