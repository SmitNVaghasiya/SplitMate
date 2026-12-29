"""SplitMate: old APK with made-up data, update, compare, then the walk of the test list."""
import random, uuid
import lib
from lib import *

PKG = 'com.splitmate.splitmate_flutter'
DATA = f'/data/data/{PKG}'
DB = f'{DATA}/app_flutter/splitmate_db.sqlite'
ASHA, ZOYA, RAVI = "Asha D'Souza", 'Khan, Zoya', 'Ravi Kumar'
GROUP = "Mum's flat, Thane"


# ---------------------------------------------------------------- this app's screens
def swipe_up(part=0.4):
    hide_keyboard()  # a swipe over the keyboard types words
    w, h = size()
    sh(f'input swipe {w // 2} {int(h * .75)} {w // 2} {int(h * (.75 - part))} 1200')  # slow, so the list doesn't run on
    time.sleep(0.8)


lib.swipe_up = swipe_up


def words(want, exact=True, timeout=15, scroll=False, required=True):
    """Like find, but plain words instead of a regex, and never a text field that holds them."""
    rx, end, swipes = re.escape(want), time.time() + timeout, 0
    while True:
        ns = [n for n in nodes() if n['cls'] != 'EditText']
        hit = lib._match(ns, rx, True, None) or ([] if exact else lib._match(ns, rx, False, None))
        if hit:
            return hit[0]
        if scroll and swipes < 14:
            swipe_up()
            swipes += 1
        elif time.time() > end:
            break
        else:
            time.sleep(0.5)
    if required:
        raise Fail(f'not on the screen: {want!r}')


def press(want, times=1, **kw):
    return tap(words(want, **kw), times=times)


def bar(i):
    """Icons in the top bar have no words for adb (only a tooltip), so by place: -1 is the last one."""
    icons = [n for n in nodes() if n['pkg'] == PKG and n['clickable'] and middle(n)[1] < 260 and n['box'][3] - n['box'][1] < 220]
    check(icons, 'no icons in the top bar')
    tap(sorted(icons, key=lambda n: n['box'][0])[i])


def home(tab):
    """0 Groups, 1 Friends, 2 Activity, 3 Account."""
    hide_keyboard()
    for _ in range(8):
        n = words(f'Tab {tab + 1} of 4', timeout=1, required=False)
        if n:
            tap(n)
            return
        d = words('Discard', timeout=0, required=False)
        tap(d) if d else back()
    raise Fail('no way back to the tabs')


def field(i):
    f = sorted(fields(), key=lambda n: (n['box'][1], n['box'][0]))
    check(len(f) > i, f'only {len(f)} text fields')
    return f[i]


def fill(n, text):
    x1, y1, x2, y2 = n['box']
    # in a row of the split pages adb sees the whole row as the field, the field itself is at the right
    tap_xy(x2 - 130 if x2 - x1 > 1050 else (x1 + x2) // 2, (y1 + y2) // 2, wait=0.6)
    sh('input keyevent KEYCODE_MOVE_END; input keyevent ' + ' '.join(['KEYCODE_DEL'] * 30))
    type_text(text)
    hide_keyboard()


def order(names, before=''):
    """The names from top to bottom. The split pages give adb no name beside a field, so fields go by this order."""
    ns = nodes()
    y = {n: min(middle(m)[1] for m in lib._match(ns, re.escape(before + n), False, None) if middle(m)[1] > 300) for n in names}
    return sorted(names, key=y.get)


def tab(name):
    for t in ('Equally', 'Unequally', 'By percentages', 'By shares', 'By adjustment'):
        n = words(t, timeout=0, required=False)
        if n:
            tap(n)
        if t == name:
            see({'Equally': 'Split equally'}.get(t, 'Split ' + t.lower()))
            return


def split(kind, values, people):
    pill = next(p for p in ('equally', 'unequally', 'by percentages', 'by shares', 'by adjustment')
                if words(p, timeout=0, required=False))
    press(pill)
    see('Adjust split')
    tab('Equally')
    rows = order(people)
    tab(kind)
    for name, v in values.items():
        fill(field(rows.index(name)), v)


def with_person(name):
    fill_keep = field(0)
    tap(fill_keep, wait=0.6)
    type_text(name)
    n = words(name, timeout=3, required=False) or words(f'Add "{name}" as a new person')
    tap(n)
    hide_keyboard()


def open_form(people=()):
    press('Add expense')
    see('Add expense')
    for p in people:
        with_person(p)
    see('and split')


def save_form():
    bar(-1)
    gone('and split')


def expense(desc, amount, kind='Equally', values=None, payer=None, paid=None, people=(), all_of=()):
    open_form(people)
    fill(field(1), desc)
    fill(field(2), amount)
    if payer or paid:
        press('you')
        see('Choose payer')
        if payer:
            press(f'Paid by {payer}', exact=False)
        else:
            rows = order(all_of, 'Paid by ')
            press('Multiple people')
            see('Enter paid amounts')
            for name, v in paid.items():
                fill(field(rows.index(name)), v)
            shot('paid by ' + desc)
            bar(-1)
        see('and split')
    if kind != 'Equally':
        split(kind, values, all_of)
        shot('split ' + desc)
        bar(-1)
    see('and split')
    save_form()


def open_expense(desc):
    home(2)
    press(desc, scroll=True)
    see('Expense Details')
    words(desc)


def open_friend(name):
    home(1)
    press(name, scroll=True)
    see('Add Money')


def open_group(name):
    home(0)
    press(name, scroll=True)
    see('Group settings')


def new_group(name, people, kind='Trip'):
    home(0)
    bar(-1)
    see('Create a Group')
    fill(field(0), name)
    press(kind)
    for p in people:
        press('Add Person')
        see("Enter person's name")
        type_in(0, p)
        find("Enter person's name")
        hit = [n for n in lib._match(nodes(), 'Add Person', True, None) if n['clickable'] and n['enabled']]
        tap(max(hit, key=lambda n: middle(n)[1]))
        gone("Enter person's name")
        hide_keyboard()  # it comes back for the group's name
        words(p, scroll=True)
    press('Create Group', scroll=True)
    see('Group settings')


def share(name):
    """The amounts in the row of a person on the expense page."""
    y, ns = middle(words(name, scroll=True)), nodes()
    return ' '.join(n['label'] for n in ns if n['label'] and abs(middle(n)[1] - y[1]) < 45)


def shares(**want):
    for name, amount in want.items():
        name = name.replace('_', ' ')
        got = share(name)
        check(money(amount) in got, f'{name}: {money(amount)} expected, on the screen: {got!r}')


def money(paise):
    whole, frac = divmod(abs(paise), 100)
    s, out = str(whole), ''
    out, s = s[-3:], s[:-3]
    while s:
        out, s = s[-2:] + ',' + out, s[:-2]
    return f'₹{out}.{frac:02d}'


def balances(tab_no):
    """{name: its words} of every row with an amount on the Groups or Friends tab."""
    home(tab_no)
    time.sleep(1)
    seen = {}
    for _ in range(25):
        old = len(seen)
        for n in nodes():
            # the old version wrote whole amounts without paise: ₹7,907 is now ₹7,907.00
            lines = re.sub(r'(₹[\d,]*\d)(?![\d,.])', r'\1.00', n['label']).split('\n')
            if len(lines) > 1 and len(lines[0]) <= 2:
                lines = lines[1:]  # the letters in the round picture
            if '₹' in n['label'] and n['pkg'] == PKG:
                key = 'total' if re.match('Overall|You are owed|You owe', lines[0]) else lines[0]
                seen.setdefault(key, set()).update(lines[1:] if key != 'total' else lines)
        if len(seen) == old and _:
            break
        swipe_up()
    return {k: sorted(v) for k, v in seen.items()}


def friend_paise(row):
    a = [x for x in row if re.fullmatch(r'₹[\d,]+\.\d\d', x)]
    v = int(re.sub(r'\D', '', a[0])) if a else 0
    return -v if 'you owe' in row else v


def copy(name):
    stop(PKG)
    return database(DB, name), {f: m for f, m in files(DATA).items() if 'cache' not in f and 'splitmate_db.sqlite' not in f}


def prefs():
    return dict(re.findall(r'name="([^"]+)"[^>]*?(?:value="([^"]*)"|>)', sh(f'cat {DATA}/shared_prefs/*.xml', check=False)))


def counts(d):
    return {t: len(r) for t, r in d.items() if r}


def alive(rows):
    return [r for r in rows if r['deleted_at'] is None]


# ---------------------------------------------------------------- many rows
def bulk(con):
    rnd, now = random.Random(7), int(time.time() * 1000)
    day = 86400000
    me = con.execute('select id from people where is_current_user=1').fetchone()[0]

    def put(table, **row):
        t = row.pop('at', now)
        row |= dict(created_at=t, updated_at=t)
        con.execute(f"insert into {table} ({','.join(row)}) values ({','.join('?' * len(row))})", list(row.values()))

    names = ["Priya N'Diaye", 'Shah, Mehul', 'José', 'Kiran', 'Farhan', 'Neha', 'Omkar', 'Tanvi', 'Vikram', 'Leela', 'Imran', 'Divya']
    friends = []
    for i, n in enumerate(names):
        friends.append(f'bulk_p{i:02d}')
        put('people', id=friends[-1], display_name=n, avatar_color_hex='#38BDF8')
    for g in range(8):
        gid = f'bulk_g{g}'
        people = [me, *friends[g:g + 4]]
        put('groups', id=gid, name=f'Trip {2018 + g}, part {g + 1}', type='Trip', icon_name='beach', invite_code=f'BULK{g:04d}')
        for p in people:
            put('group_members', group_id=gid, person_id=p)
        for e in range(50):
            eid, at = f'bulk_e{g}_{e:02d}', now - day * rnd.randint(2, 900)
            amount, payer = rnd.randint(1001, 999999), rnd.choice(people)
            put('expenses', id=eid, group_id=gid, payer_person_id=payer, description=f"Day {e + 1}, Smit's list {g + 1}", amount=amount,
                split_type='EQUAL', category=rnd.choice(['Food', 'Travel', 'Stay', 'General']), date_millis=at, at=at)
            each, odd = divmod(amount, len(people))
            other = rnd.choice([p for p in people if p != payer])
            # only the last group has expenses with two payers: the new version splits their odd paisa another way on purpose
            paid = {payer: amount - amount // 3, other: amount // 3} if g == 7 and e % 5 == 0 else {payer: amount}
            for i, p in enumerate(people):
                put('expense_participants', id=f'{eid}_{i}', expense_id=eid, person_id=p, share_amount=each + (i < odd), paid_amount=paid.get(p, 0), at=at)
            put('expense_history', id=f'{eid}_h', expense_id=eid, person_id=me, action='created', summary='', at=at)
            if e % 4 == 0:
                put('expense_comments', id=f'{eid}_c', expense_id=eid, person_id=me, body="It's paid, thanks", at=at)
        for s in range(6):
            a, b = rnd.sample(people, 2)
            at = now - day * rnd.randint(1, 300)
            put('settlements', id=f'bulk_s{g}_{s}', group_id=gid, from_person_id=a, to_person_id=b, amount=rnd.randint(100, 99999),
                payment_method='UPI', date_millis=at, at=at)
    return [names[i] for i in range(7, 11)]


def bulk_into_phone():
    stop(PKG)
    database(DB, 'small')
    f = OUT / 'data' / 'small' / 'db'
    con = sqlite3.connect(f)
    two_payers = bulk(con)
    con.commit()
    con.execute('pragma wal_checkpoint(truncate)')
    check(con.execute('pragma integrity_check').fetchone()[0] == 'ok', 'bulk database is broken')
    con.close()
    adb('push', f, '/data/local/tmp/new.db')
    sh(f'cat /data/local/tmp/new.db > {DB}; rm -f {DB}-wal {DB}-shm')
    return two_payers


def expected(d):
    """Friend -> paise they owe the user, worked out here from the rows, not by the app. Several payers: shared by what each lent."""
    me = next(p['id'] for p in d['people'] if p['is_current_user'])
    name = {p['id']: p['display_name'] for p in d['people']}
    net, parts = {n: 0 for i, n in name.items() if i != me}, {}
    for p in alive(d['expense_participants']):
        parts.setdefault(p['expense_id'], []).append(p)
    for e in alive(d['expenses']):
        lent = {p['person_id']: p['paid_amount'] - p['share_amount'] for p in parts[e['id']]}
        if not any(p['paid_amount'] for p in parts[e['id']]):
            lent[e['payer_person_id']] = lent.get(e['payer_person_id'], 0) + e['amount']
        up = sum(v for v in lent.values() if v > 0)
        for p, v in lent.items():
            if p != me and up:
                mine = lent.get(me, 0)
                net[name[p]] += -v * mine / up if v < 0 < mine else (v * mine / up if mine < 0 < v else 0)
    for s in alive(d['settlements']):
        if s['to_person_id'] == me:
            net[name[s['from_person_id']]] -= s['amount']
        if s['from_person_id'] == me:
            net[name[s['to_person_id']]] += s['amount']
    return net


# ================================================================ the old version
old = {}
install('apk/old.apk')
grant(PKG, 'READ_CONTACTS')
start(PKG, 10)
with step('old: first start'):
    see('Tab 1 of 4')
    print('  version', version(PKG), '| sample data:', bool(re.search('Goa Trip', screen())))
if results[-1][1] == 'FAIL':
    done(PKG)  # nothing below can work
with step('old: group with three new friends'):
    new_group(GROUP, [ASHA, ZOYA, RAVI], 'Home')
    see('Add expense')
for args in [
    dict(desc="Ganesh sweets, 2 kg", amount='1200'),
    dict(desc="Chacha's taxi", amount='999.99', kind='Unequally', values={'You': '333.33', ASHA: '500.01', ZOYA: '0', RAVI: '166.65'}, payer=ASHA),
    dict(desc='Broadband bill', amount='1499.5', kind='By percentages', values={'You': '33.5', ASHA: '33.5', ZOYA: '18', RAVI: '15'}),
    dict(desc='Rent, July', amount='24567.89', kind='By shares', values={'You': '1', ASHA: '2', ZOYA: '1', RAVI: '3'}),
    dict(desc='Gas cylinder', amount='903.25', kind='By adjustment', values={ASHA: '50.5', RAVI: '20'}, payer=RAVI),
    dict(desc='Party snacks', amount='800.1', paid={'You': '300.1', ZOYA: '500'}),
    dict(desc='Wrong entry', amount='55.55'),
]:
    with step(f"old: expense {args['desc']}"):
        open_group(GROUP)
        expense(**args, all_of=['You', ASHA, ZOYA, RAVI])
        open_group(GROUP)
        words(args['desc'], scroll=True)
with step('old: expense outside a group'):
    home(1)
    expense("Tea & samosa, O'Neil", '141.41', people=[ASHA, 'Bhavik'])
with step('old: edit an expense, comment on it'):
    open_expense('Ganesh sweets, 2 kg')
    bar(-2)
    see('Edit expense')
    fill(field(2), '1234.56')
    save_form()
    see(re.escape('₹1,234.56'))
    if not fields():
        swipe_up()
    tap(field(0))
    type_text("Don't forget, Mum's half")
    press('Send comment')
    hide_keyboard()
    words("Don't forget, Mum's half", exact=False, scroll=True)
with step('old: delete an expense'):
    open_expense('Wrong entry')
    bar(-1)
    see('Delete this expense')
    press('Delete')
    gone('Delete this expense')
with step('old: two payments'):
    open_friend(ASHA)
    press('Add Money')
    see('Record payment received')
    fill(field(0), '100.25')
    fill(field(1), "GPay, Mum's phone")
    press('Record ₹100.25 Received')
    see('Settle Up')
    open_friend(RAVI)
    press('Settle Up')
    see('Payment method')
    fill(field(0), '250.5')
    press('Payment method & note')
    press('Cash', scroll=True)
    press('Record payment', scroll=True)
    see('Settle Up')
with step('old: theme set to light'):
    home(3)
    press('Theme', exact=False)
    time.sleep(1)
    press('Light', exact=False)
    time.sleep(1)
old['small'], _ = copy('typed')
print('  rows typed in:', counts(old['small']))
with step('old: the splits are saved as typed'):
    d = old['small']
    who = {p['id']: p['display_name'] for p in d['people']}
    eid = {e['description']: e['id'] for e in alive(d['expenses'])}

    def saved(desc, col='share_amount'):
        return {who[p['person_id']]: p[col] for p in alive(d['expense_participants']) if p['expense_id'] == eid[desc]}
    taxi, wifi, rent, gas = (saved(x) for x in ("Chacha's taxi", 'Broadband bill', 'Rent, July', 'Gas cylinder'))
    print('  ', taxi, wifi, rent, gas, saved('Party snacks', 'paid_amount'))
    check(taxi[ASHA] == 50001 and taxi['You'] == 33333 and taxi[RAVI] == 16665, f'taxi {taxi}')
    check(abs(wifi[ASHA] - 50233) <= 1 and abs(wifi[RAVI] - 22492) <= 1 and sum(wifi.values()) == 149950, f'broadband {wifi}')
    check(abs(rent[ASHA] - 701940) <= 1 and abs(rent[RAVI] - 1052910) <= 1 and sum(rent.values()) == 2456789, f'rent {rent}')
    check(abs(gas[ASHA] - gas['You'] - 5050) <= 1 and abs(gas[RAVI] - gas['You'] - 2000) <= 1 and sum(gas.values()) == 90325, f'gas {gas}')
    check(saved('Party snacks', 'paid_amount')[ZOYA] == 50000, 'two payers')
two_payers = []
with step('old: 400 more expenses in 8 more groups, straight into the database'):
    two_payers = bulk_into_phone()
    start(PKG, 8)
    old['friends'], old['groups'] = balances(1), balances(0)
    print('  friends:', len(old['friends']), 'groups:', len(old['groups']))
    check(len(old['friends']) >= 16 and len(old['groups']) >= 9, f"{sorted(old['friends'])} {sorted(old['groups'])}")
old['db'], old['files'] = copy('before')
old['prefs'] = prefs()
print('  rows before the update:', counts(old['db']))

# ================================================================ the update
with step('walk 1: the new version installs over the old one and is called SplitMate'):
    install('apk/new.apk', update=True)
    v = version(PKG)
    print('  version now', v)
    check(int(v[0]) >= 10014, f'version is {v}')
    aapt = sorted(Path(os.environ['ANDROID_HOME'], 'build-tools').glob('*/aapt2'))[-1]
    badge = subprocess.run([aapt, 'dump', 'badging', 'apk/new.apk'], capture_output=True, text=True).stdout
    check("application-label:'SplitMate'" in badge, 'the app has another name')
    start(PKG, 10)
    see('Tab 1 of 4')
    words(GROUP, scroll=True)
with step('update: every row, setting and file is still there'):
    db, fs = copy('after')
    lost = lost_rows(old['db'], db)
    print('  rows after the update:', counts(db), '| compared', sum(len(r) for r in old['db'].values()), '| lost or changed', len(lost))
    check(not lost, f'{len(lost)} rows lost or changed: {lost[:3]}')
    check(counts(db) == counts(old['db']), 'the number of rows changed')
    new = prefs()
    print('  settings:', new)
    check(all(new.get(k) == v for k, v in old['prefs'].items()), f"settings changed: {old['prefs']} -> {new}")
    gone_files = [f for f in old['files'] if f not in fs]
    print('  files:', len(old['files']), '->', len(fs), '| missing:', gone_files)
    check(not [f for f in gone_files if 'app_flutter/' in f and 'flutter_assets' not in f], f'files gone: {gone_files}')
start(PKG, 8)
new_friends = {}
with step('update: the balance of every friend is the same as before'):
    new_friends = balances(1)
    changed = {k: (v, new_friends.get(k)) for k, v in old['friends'].items() if new_friends.get(k) != v}
    print('  friends:', len(old['friends']), '| changed:', changed)
    odd = {k for k in changed if k == 'total' or (k in two_payers + [RAVI, ASHA, ZOYA]
           and abs(friend_paise(old['friends'][k]) - friend_paise(new_friends.get(k, []))) <= 10)}
    check(set(old['friends']) == set(new_friends) and set(changed) <= odd, f'changed: {changed}')
with step('update: the balance of every group is the same as before'):
    after = balances(0)
    changed = {k: (v, after.get(k)) for k, v in old['groups'].items() if after.get(k) != v}
    print('  groups:', len(old['groups']), '| changed:', changed)
    check(set(old['groups']) == set(after) and set(changed) <= {'Trip 2025, part 8', GROUP, 'total'}, f'changed: {changed}')
with step('update: balances on screen are what the rows add up to'):
    want, bad = expected(db), []
    for n, v in want.items():
        got = friend_paise(new_friends.get(n, []))
        if abs(got - v) > (10 if n in two_payers + [RAVI, ASHA, ZOYA] else 0.5):
            bad.append((n, got, v))
    print('  friends worked out from the rows:', len(want), '| different:', bad)
    check(not bad, f'(friend, on screen, from the rows) in paise: {bad}')
with step('update: expenses show their old amounts, comment and history'):
    open_expense('Ganesh sweets, 2 kg')
    see(re.escape('₹1,234.56'))
    check(money(30864) in share(ASHA), share(ASHA))
    words("Don't forget, Mum's half", exact=False, scroll=True)
    see('Edited by you', scroll=True)
    shot('comment and history')
    open_expense('Rent, July')
    check(money(701940) in share(ASHA) or money(701939) in share(ASHA) or money(701941) in share(ASHA), share(ASHA))
    open_expense("Tea & samosa, O'Neil")
    home(2)
    not_see('Wrong entry')

# ================================================================ the walk
readable = False
with step("walk 2: Account has only Export under Data"):
    home(3)
    find('Export', scroll=True)
    not_see('Reset to sample')
    swipe_up()
    not_see('Reset to sample', 'testing')
with step('walk 3: Test trip, saving with nothing typed is refused'):
    new_group('Test trip', ['Test Asha', 'Test Bob'])
    n = len(copy('w3')[0]['expenses'])
    start(PKG)
    open_group('Test trip')
    open_form()
    bar(-1)
    see('Enter a description and an amount', 'and split')
    shot('nothing typed')
    home(0)
    check(len(copy('w3')[0]['expenses']) == n, 'an empty expense was saved')
    start(PKG)
with step('walk 4: Test taxi survives back and a turned phone, 30 each'):
    open_group('Test trip')
    open_form()
    fill(field(1), 'Test taxi')
    back()
    see('Discard this expense', 'What you typed will be lost')
    shot('asks before leaving')
    press('Keep editing')
    rotate(True)
    tap(field(1)) if len(fields()) > 1 else None
    shot('turned, keyboard open')
    readable = 'Test taxi' in ' '.join(f['label'] for f in fields())
    hide_keyboard()
    shot('turned, keyboard closed')
    check('Test taxi' in ' '.join(f['label'] for f in fields()), 'the text is gone after turning the phone')
    rotate(False)
    check('Test taxi' in ' '.join(f['label'] for f in fields()), 'the text is gone after turning back')
    fill(field(2), '90')
    save_form()
    open_expense('Test taxi')
    for who in ('You', 'Test Asha', 'Test Bob'):
        check('₹30.00' in share(who), f'{who}: {share(who)}')
with step('turned phone with the keyboard open: what you type can be read'):
    check(readable, 'the keyboard and the "With you" line leave no room for the form')
with step('walk 5: Record pressed twice gives one payment of 10, 20 left'):
    open_friend('Test Asha')
    press('Add Money')
    fill(field(0), '10')
    press('Record ₹10.00 Received', times=2)
    time.sleep(2)
    d = copy('w5')[0]
    asha = next(p['id'] for p in d['people'] if p['display_name'] == 'Test Asha')
    paid = [s['amount'] for s in alive(d['settlements']) if s['from_person_id'] == asha]
    check(paid == [1000], f'payments saved: {paid}')
    start(PKG)
    open_group('Test trip')
    see(re.escape('₹20.00'))
    find('Test Asha paid You', scroll=True)
with step('walk 6: Remind has her name and 20'):
    open_friend('Test Asha')
    press('Remind Test Asha')
    time.sleep(3)
    shot('share sheet')
    see('Hey Test Asha, a friendly reminder: you owe me ₹20')
    back()
    see('Remind Test Asha')
with step('walk 7: Test food without a group, Bob taken out, 45 each'):
    home(1)
    expense('Test food', '90', people=['Test Asha', 'Test Bob'])
    open_expense('Test food')
    check('₹30.00' in share('Test Bob'), share('Test Bob'))
    bar(-2)
    see('Edit expense')
    b = words('Test Bob')
    small = [n for n in nodes() if n['clickable'] and abs(middle(n)[1] - middle(b)[1]) < 40 and n['box'][0] > middle(b)[0] and n['cls'] != 'EditText']
    tap(min(small, key=lambda n: n['box'][0])) if small else tap_xy(b['box'][2] - 35, middle(b)[1])
    check(not words('Test Bob', timeout=0, required=False), 'Bob is still in the form')
    save_form()
    see('Expense Details')
    for who in ('You', 'Test Asha'):
        check('₹45.00' in share(who), f'{who}: {share(who)}')
    check(not words('Test Bob', timeout=0, required=False), 'Bob is still in the split')
with step('walk 8: 33,5 and 66,5 percent, then -20 for Asha gives 35 and 55'):
    open_expense('Test food')
    bar(-2)
    see('Edit expense')
    split('By percentages', {'You': '33,5', 'Test Asha': '66,5'}, ['You', 'Test Asha'])
    see('100% of 100%')
    shot('comma percentages')
    bar(-1)
    see('and split')
    save_form()
    see('Expense Details')
    check('₹59.85' in share('Test Asha') and '₹30.15' in share('You'), f"{share('Test Asha')} / {share('You')}")
    bar(-2)
    see('Edit expense')
    split('By adjustment', {'Test Asha': '-20'}, ['You', 'Test Asha'])
    shot('adjustment')
    bar(-1)
    see('and split')
    save_form()
    see('Expense Details')
    check('₹35.00' in share('Test Asha') and '₹55.00' in share('You'), f"{share('Test Asha')} / {share('You')}")
with step('walk 9: delete Test food, Undo brings it back'):
    before = balances(1)['Test Asha']
    open_expense('Test food')
    bar(-1)
    see('Delete this expense')
    press('Delete')
    n = words('Undo', timeout=8)
    shot('undo')
    tap(n)
    time.sleep(1)
    after = balances(1)['Test Asha']
    print('  Test Asha before and after:', before, after)
    check(before == after and friend_paise(after) == 5500, f'{before} -> {after}')
    open_expense('Test food')
with step('Undo goes away by itself, the expense stays deleted'):
    home(0)
    open_expense('Test food')
    bar(-1)
    press('Delete')
    words('Undo', timeout=8)
    time.sleep(9)
    not_see('Undo')
    check(friend_paise(balances(1)['Test Asha']) == 2000, 'Asha should owe 20 again')

# ================================================================ rough handling
with step('killed in the middle of an entry: nothing saved is lost'):
    n = counts(copy('k1')[0])
    start(PKG)
    open_group('Test trip')
    open_form()
    fill(field(1), 'Half typed')
    fill(field(2), '77')
    k = copy('k2')[0]
    check(counts(k) == n, f'{n} -> {counts(k)}')
    start(PKG)
    see('Tab 1 of 4')
with step('no internet: adding an expense works and stays'):
    internet(False)
    stop(PKG)
    start(PKG)
    open_group('Test trip')
    expense('Offline chai', '33.33', payer='Test Bob')
    stop(PKG)
    start(PKG)
    open_expense('Offline chai')
    check('₹11.11' in share('Test Asha'), share('Test Asha'))
internet(True)
with step('turned screen: group, friend and list stay usable'):
    open_group('Test trip')
    rotate(True)
    find('Group settings')
    shot('group turned')
    home(1)
    see('Overall')
rotate(False)

# ================================================================ second walk: an empty app
stop(PKG)
sh(f'pm clear {PKG}')
grant(PKG, 'READ_CONTACTS')
start(PKG, 10)
with step('walk2 1: first start has no sample data, the card shows 0 of 3'):
    see('Start splitting', '0 of 3')
    not_see('Alice', 'Bob', 'Goa Trip')
with step('walk2 2: a group with one friend, 1 of 3'):
    new_group('Flatmates', ['Nina'], 'Home')
    home(0)
    see('1 of 3')
with step('walk2 3: expense of 100, she owes 50, 2 of 3'):
    open_group('Flatmates')
    expense('Milk', '100')
    see(re.escape('₹50.00'))
    home(1)
    check(friend_paise(balances(1)['Nina']) == 5000, 'Nina should owe 50')
    home(0)
    see('2 of 3')
with step('walk2 4: after the invite QR the card is gone and stays gone'):
    press('Show friends the invite QR', exact=False)
    see('Invite to group', 'scan this code')
    shot('invite')
    home(0)
    see('Flatmates')
    not_see('Start splitting')
    stop(PKG)
    start(PKG)
    see('Flatmates')
    not_see('Start splitting')
done(PKG)
