#!/usr/bin/env python3
"""Regression test for sign-on credential handling (COSGN00C, COUSR01C-03C, CBUSR01C).

Builds the original CICS programs under GnuCOBOL through cicspre.py and drives them the way a
terminal would. Verifies that USRSEC/USRPWD never hold a cleartext password, that sign-on compares
a salted hash, and that repeated wrong passwords lock the account.
usage: python3 signon_security_test.py   (needs cobc; exits non-zero on failure)"""
import collections, hashlib, os, secrets, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, *(['..'] * 6)))
APP = os.path.join(REPO, 'app')
MAX_FAILS = 5
ITERATIONS = 1000
BIN = {}
# Throwaway per-run passwords (8 uppercase hex chars) so no credential lives in the repo.
PW = collections.defaultdict(lambda: secrets.token_hex(4).upper())


def sha256i(salt, password):
    """Reference model of CSUTLPWH: D1 = SHA256(salt||pwd), Dn = SHA256(salt||Dn-1)."""
    salt_b = salt.encode('ascii')
    digest = hashlib.sha256(salt_b + password.upper().ljust(8).encode('ascii')).digest()
    for _ in range(ITERATIONS - 1):
        digest = hashlib.sha256(salt_b + digest).digest()
    return digest.hex().upper()


def usrsec(uid, utype, pwd=''):
    return uid.ljust(8) + 'TEST'.ljust(20) + 'USER'.ljust(20) + pwd.ljust(8) + utype + ' ' * 23


def usrpwd(uid, password, fails=0, salt='0123456789ABCDEF'):
    return (uid.ljust(8) + 'SHA256I1' + salt + sha256i(salt, password)
            + '%02d' % fails + ' ' * 30)


def read(path):
    with open(path) as f:
        return f.read()


def write(path, text, mode='w'):
    with open(path, mode) as f:
        f.write(text)


def build():
    work = tempfile.mkdtemp(prefix='signon-sec-')
    inc = ['-I', os.path.join(APP, 'cpy'), '-I', os.path.join(APP, 'cpy-bms'),
           '-I', os.path.join(HERE, 'cpy')]
    stubs = [os.path.join(HERE, 'hxstub.c'), os.path.join(HERE, 'icsfstub.c')]
    pwh = os.path.join(APP, 'cbl', 'CSUTLPWH.cbl')
    extra = [pwh] if os.path.exists(pwh) else []
    for pgm in ('COSGN00C', 'COUSR01C', 'COUSR02C', 'COUSR03C'):
        pre = os.path.join(work, pgm + '.cbl')
        subprocess.run([sys.executable, os.path.join(HERE, 'cicspre.py'),
                        os.path.join(APP, 'cbl', pgm + '.cbl'), pre,
                        os.path.join(APP, 'cpy-bms')], check=True)
        BIN[pgm] = os.path.join(work, pgm.lower())
        subprocess.run(['cobc', '-x', '-std=ibm', *inc, '-o', BIN[pgm], pre, *extra, *stubs],
                       check=True, cwd=work)
    batch = os.path.join(APP, 'cbl', 'CBUSR01C.cbl')
    if os.path.exists(batch):
        BIN['CBUSR01C'] = os.path.join(work, 'cbusr01c')
        subprocess.run(['cobc', '-x', '-std=ibm', *inc, '-o', BIN['CBUSR01C'], batch, *extra,
                        *stubs], check=True, cwd=work)
    BIN['HXKSDS'] = os.path.join(work, 'hxksds')
    subprocess.run(['cobc', '-x', '-std=ibm', '-o', BIN['HXKSDS'],
                    os.path.join(HERE, 'HXKSDS.cbl')], check=True, cwd=work)
    return work


class Terminal:
    """One CardDemo terminal: data files plus the COMMAREA passed between pseudo-conversations."""

    def __init__(self, data):
        self.data = data
        self.commarea = os.path.join(data, 'commarea.bin')

    def run(self, pgm, aid='ENTER', fields=None, first=False, env=None):
        e = dict(os.environ, HX_DATA=self.data, HX_AID=aid, HX_COMMAREA_OUT=self.commarea + '.out')
        if first or not os.path.exists(self.commarea):
            write(self.commarea, b' ', 'wb')
        e['HX_EIBCALEN'] = str(os.path.getsize(self.commarea))
        e['HX_COMMAREA_IN'] = self.commarea
        for k, v in (fields or {}).items():
            e['HX_IN_' + k] = v
        e.update(env or {})
        p = subprocess.run([BIN[pgm]], env=e, capture_output=True, timeout=60)
        if os.path.exists(self.commarea + '.out'):
            os.replace(self.commarea + '.out', self.commarea)
        out = p.stdout.decode('latin-1').replace('\x00', ' ')
        screen, events = {}, []
        for line in out.splitlines():
            parts = line.split('|')
            if parts[0] != 'HX':
                continue
            if parts[1] == 'SEND':
                screen = {}
            if parts[1] == 'MAP':
                screen[parts[2]] = '|'.join(parts[3:]).rstrip()
            else:
                events.append(parts[1:])
        return screen, events, p.returncode, out


class SignonSecurityTest(unittest.TestCase):

    def setUp(self):
        self.data = tempfile.mkdtemp(prefix='signon-data-')
        self.term = Terminal(self.data)

    def tearDown(self):
        shutil.rmtree(self.data, ignore_errors=True)

    def seed(self, sec, pwd):
        write(os.path.join(self.data, 'USRSEC.dat'), ''.join(r + '\n' for r in sec))
        write(os.path.join(self.data, 'USRPWD.dat'), ''.join(r + '\n' for r in pwd))

    def records(self, ds):
        path = os.path.join(self.data, ds + '.dat')
        if not os.path.exists(path):
            return {}
        return {l[:8].strip(): l for l in read(path).splitlines() if l}

    def signon(self, uid, pwd):
        screen, events, _, out = self.term.run('COSGN00C', fields={'USERID': uid, 'PASSWD': pwd})
        xctl = [e[1].strip() for e in events if e[0] == 'XCTL']
        return (xctl[0] if xctl else None), screen.get('ERRMSG', ''), out

    def fail_count(self, uid):
        return int(self.records('USRPWD')[uid][96:98])

    def assert_no_cleartext(self, *passwords):
        for ds in ('USRSEC', 'USRPWD'):
            path = os.path.join(self.data, ds + '.dat')
            blob = read(path).upper() if os.path.exists(path) else ''
            for p in passwords:
                self.assertNotIn(p.upper(), blob, f'cleartext password found in {ds}')
        for uid, rec in self.records('USRSEC').items():
            self.assertEqual(rec[48:56], ' ' * 8, f'SEC-USR-PWD not blank for {uid}')

    def test_correct_password_signs_on_by_salted_hash(self):
        self.seed([usrsec('ADMIN001', 'A'), usrsec('USER0001', 'U')],
                  [usrpwd('ADMIN001', PW['admin1']), usrpwd('USER0001', PW['user1'], fails=2)])
        self.assertEqual(self.signon('ADMIN001', PW['admin1'].lower())[0], 'COADM01C')
        self.assertEqual(self.signon('USER0001', PW['user1'])[0], 'COMEN01C')
        self.assertEqual(self.fail_count('USER0001'), 0)

    def test_cleartext_usrsec_password_is_not_accepted(self):
        self.seed([usrsec('USER0002', 'U', pwd=PW['legacy2'])], [])
        pgm, msg, _ = self.signon('USER0002', PW['legacy2'])
        self.assertIsNone(pgm, 'sign-on accepted a cleartext USRSEC password')
        self.assertEqual(msg, 'Unable to verify the User ...')

    def test_hash_value_itself_is_not_a_password(self):
        rec = usrpwd('USER0003', PW['user3'])
        self.seed([usrsec('USER0003', 'U')], [rec])
        self.assertIsNone(self.signon('USER0003', rec[32:40])[0])

    def test_wrong_passwords_lock_account_after_limit(self):
        self.seed([usrsec('USER0004', 'U')], [usrpwd('USER0004', PW['user4'])])
        for attempt in range(1, MAX_FAILS):
            pgm, msg, _ = self.signon('USER0004', PW['guess%d' % attempt])
            self.assertIsNone(pgm)
            self.assertEqual(msg, 'Wrong Password. Try again ...')
            self.assertEqual(self.fail_count('USER0004'), attempt)
        pgm, msg, _ = self.signon('USER0004', PW['guess-last'])
        self.assertIsNone(pgm)
        self.assertEqual(msg, 'User is locked. Contact your administrator ...')
        self.assertEqual(self.fail_count('USER0004'), MAX_FAILS)
        pgm, msg, _ = self.signon('USER0004', PW['user4'])
        self.assertIsNone(pgm, 'locked account accepted the correct password')
        self.assertEqual(msg, 'User is locked. Contact your administrator ...')
        self.assertEqual(self.fail_count('USER0004'), MAX_FAILS)

    def test_successful_signon_resets_failed_attempts(self):
        self.seed([usrsec('USER0005', 'U')], [usrpwd('USER0005', PW['user5'])])
        for _ in range(MAX_FAILS - 1):
            self.signon('USER0005', PW['wrong'])
        self.assertEqual(self.signon('USER0005', PW['user5'])[0], 'COMEN01C')
        self.assertEqual(self.fail_count('USER0005'), 0)
        self.assertEqual(self.signon('USER0005', PW['wrong'])[1], 'Wrong Password. Try again ...')

    def add_user(self, uid, pwd, utype='U', env=None):
        self.term.run('COUSR01C', first=True)
        return self.term.run('COUSR01C', fields={'FNAME': 'TEST', 'LNAME': 'USER', 'USERID': uid,
                                                 'PASSWD': pwd, 'USRTYPE': utype}, env=env)[0]

    def test_user_add_stores_only_a_salted_hash(self):
        self.seed([], [])
        for uid in ('NEWUSR01', 'NEWUSR02'):
            screen = self.add_user(uid, PW['new1'].lower())
            self.assertIn('has been added', screen.get('ERRMSG', ''))
        self.assert_no_cleartext(PW['new1'].lower())
        cred = self.records('USRPWD')
        a, b = cred['NEWUSR01'], cred['NEWUSR02']
        self.assertEqual(a[8:16], 'SHA256I1')
        self.assertNotEqual(a[16:32], b[16:32], 'salt must differ per user')
        self.assertNotEqual(a[32:96], b[32:96], 'equal passwords must not give equal hashes')
        self.assertEqual(a[32:96], sha256i(a[16:32], PW['new1']))
        self.assertEqual(a[96:98], '00')
        self.assertEqual(self.signon('NEWUSR01', PW['new1'].lower())[0], 'COMEN01C')

    def test_user_add_fails_closed_when_hashing_fails(self):
        self.seed([], [])
        screen = self.add_user('NEWUSR03', PW['new3'].lower(), env={'HX_RNG_FAIL': '1'})
        self.assertEqual(screen.get('ERRMSG'), 'Unable to Add User...')
        self.assertNotIn('NEWUSR03', self.records('USRSEC'))
        self.assertNotIn('NEWUSR03', self.records('USRPWD'))

    def test_admin_password_reset_hides_password_and_unlocks(self):
        self.seed([usrsec('USER0006', 'U', pwd=PW['legacy6'])],
                  [usrpwd('USER0006', PW['user6'], fails=MAX_FAILS)])
        self.term.run('COUSR02C', first=True)
        screen = self.term.run('COUSR02C', fields={'USRIDIN': 'USER0006'})[0]
        self.assertEqual(screen.get('PASSWD', '').strip(), '', 'update screen shows a password')
        screen = self.term.run('COUSR02C', aid='PF5', fields={
            'USRIDIN': 'USER0006', 'FNAME': 'TEST', 'LNAME': 'USER', 'PASSWD': PW['new6'].lower(),
            'USRTYPE': 'U'})[0]
        self.assertIn('has been updated', screen.get('ERRMSG', ''))
        self.assertEqual(screen.get('PASSWD', '').strip(), '')
        self.assert_no_cleartext(PW['new6'].lower(), PW['legacy6'])
        self.assertEqual(self.fail_count('USER0006'), 0)
        self.assertIsNone(self.signon('USER0006', PW['user6'])[0])
        self.assertEqual(self.signon('USER0006', PW['new6'])[0], 'COMEN01C')

    def test_admin_update_without_password_keeps_credential(self):
        rec = usrpwd('USER0007', PW['user7'], fails=1)
        self.seed([usrsec('USER0007', 'U')], [rec])
        self.term.run('COUSR02C', first=True)
        screen = self.term.run('COUSR02C', aid='PF5', fields={
            'USRIDIN': 'USER0007', 'FNAME': 'RENAMED', 'LNAME': 'USER', 'PASSWD': '',
            'USRTYPE': 'U'})[0]
        self.assertIn('has been updated', screen.get('ERRMSG', ''))
        self.assertEqual(self.records('USRPWD')['USER0007'], rec)

    def test_admin_update_migrates_unconverted_legacy_password(self):
        self.seed([usrsec('USER0011', 'U', pwd=PW['legacy11'])], [])
        self.term.run('COUSR02C', first=True)
        screen = self.term.run('COUSR02C', aid='PF5', fields={
            'USRIDIN': 'USER0011', 'FNAME': 'RENAMED', 'LNAME': 'USER', 'PASSWD': '',
            'USRTYPE': 'U'})[0]
        self.assertIn('has been updated', screen.get('ERRMSG', ''))
        self.assert_no_cleartext(PW['legacy11'])
        cred = self.records('USRPWD')['USER0011']
        self.assertEqual(cred[32:96], sha256i(cred[16:32], PW['legacy11']))
        self.assertEqual(self.signon('USER0011', PW['legacy11'])[0], 'COMEN01C')

    def test_failed_password_reset_leaves_profile_unchanged(self):
        sec, cred = usrsec('USER0012', 'U'), usrpwd('USER0012', PW['user12'])
        self.seed([sec], [cred])
        self.term.run('COUSR02C', first=True)
        screen = self.term.run('COUSR02C', aid='PF5', fields={
            'USRIDIN': 'USER0012', 'FNAME': 'RENAMED', 'LNAME': 'USER', 'PASSWD': PW['new12'],
            'USRTYPE': 'A'}, env={'HX_RNG_FAIL': '1'})[0]
        self.assertEqual(screen.get('ERRMSG'), 'Unable to Update User...')
        self.assertEqual(self.records('USRSEC')['USER0012'], sec)
        self.assertEqual(self.records('USRPWD')['USER0012'], cred)

    def test_user_delete_removes_credential(self):
        self.seed([usrsec('USER0008', 'U')], [usrpwd('USER0008', PW['user8'])])
        self.term.run('COUSR03C', first=True)
        screen = self.term.run('COUSR03C', aid='PF5', fields={'USRIDIN': 'USER0008'})[0]
        self.assertIn('has been deleted', screen.get('ERRMSG', ''))
        self.assertNotIn('USER0008', self.records('USRSEC'))
        self.assertNotIn('USER0008', self.records('USRPWD'))

    def test_batch_migration_hashes_and_blanks_seed_passwords(self):
        self.assertIn('CBUSR01C', BIN, 'CBUSR01C migration program is missing')
        write(os.path.join(self.data, 'usrsec.txt'),
              usrsec('ADMIN009', 'A', pwd=PW['seed-admin']) + '\n'
              + usrsec('USER0009', 'U', PW['seed-user'][:7].lower())
              + '\n' + usrsec('USER0010', 'U') + '\n')
        env = dict(os.environ, DD_USRSEC=os.path.join(self.data, 'usrsec.idx'),
                   DD_USRPWD=os.path.join(self.data, 'usrpwd.idx'))
        subprocess.run([BIN['HXKSDS']], env=dict(env, HX_MODE='LOAD'), cwd=self.data, check=True)
        for expected in ('USERS CONVERTED : 0000002', 'USERS CONVERTED : 0000000'):
            p = subprocess.run([BIN['CBUSR01C']], env=env, cwd=self.data, capture_output=True,
                               text=True)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            self.assertIn(expected, p.stdout)
            self.assertNotIn(PW['seed-admin'], p.stdout.upper())
        subprocess.run([BIN['HXKSDS']], env=dict(env, HX_MODE='UNLOAD'), cwd=self.data, check=True)
        sec = read(os.path.join(self.data, 'usrsec.txt')).splitlines()
        cred = {l[:8].strip(): l
                for l in read(os.path.join(self.data, 'usrpwd.txt')).splitlines()}
        self.assertTrue(all(l[48:56].strip() == '' for l in sec))
        self.assertEqual(sorted(cred), ['ADMIN009', 'USER0009'])
        for uid, pwd in (('ADMIN009', PW['seed-admin']), ('USER0009', PW['seed-user'][:7])):
            self.assertEqual(cred[uid][32:96], sha256i(cred[uid][16:32], pwd))


if __name__ == '__main__':
    work = build()
    try:
        result = unittest.main(exit=False, verbosity=2).result
    finally:
        shutil.rmtree(work, ignore_errors=True)
    sys.exit(0 if result.wasSuccessful() else 1)
