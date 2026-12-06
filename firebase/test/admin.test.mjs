// The admin page end to end against the local emulators: a phone registers → the owner signs in, makes a password →
// the phone joins with it → its drive shows on the page → switch off / delete. Run (from firebase/):
//   npx firebase emulators:exec --only auth,firestore --project minhajur-rukhsah "node test/admin.test.mjs"
// The game side runs as real REST calls (the same ones godot/scripts/cloud.gd makes).
import { chromium } from 'playwright';
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

const OWNER = 'owner@example.com', STRANGER = 'nephew@example.com';
const page_html = readFileSync(new URL('../../admin/index.html', import.meta.url), 'utf8');
const srv = createServer((q, r) => { r.writeHead(200, { 'content-type': 'text/html' }); r.end(page_html); }).listen(5077);
let pass = 0, fail = 0;
const ok = (c, what) => { c ? pass++ : fail++; console.log(c ? 'PASS ' : 'FAIL ', what); };
const FS = 'http://127.0.0.1:8080/v1/projects/minhajur-rukhsah/databases/(default)/documents/';
const KEY = 'AIzaSyDlCRhPCLSBH0kNp3iYRIdg2N6e-cl8-N0';
const j = (r) => r.json();
// the phone (what cloud.gd does)
const su = await fetch(`http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=${KEY}`, { method: 'POST', body: '{"returnSecureToken":true}', headers: { 'content-type': 'application/json' } }).then(j);
const H = { 'content-type': 'application/json', authorization: 'Bearer ' + su.idToken };
const pid = 'K7Q2M9';
let r = await fetch(FS + 'phones?documentId=' + pid, { method: 'POST', headers: H, body: JSON.stringify({ fields: { uid: { stringValue: su.localId }, at: { integerValue: '1765000000' }, build: { stringValue: 'g7-a' } } }) });
ok(r.status === 200, 'phone registered its Phone ID');

const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox'] });
const pg = await browser.newPage({ viewport: { width: 390, height: 844 } });
pg.on('pageerror', e => console.log('  page error:', e.message));
// a stranger signs in: refused
await pg.goto(`http://127.0.0.1:5077/?emu=${STRANGER}`);
await pg.click('#google');
await pg.waitForSelector('#signmsg:not(:empty)', { timeout: 20000 });
ok((await pg.textContent('#signmsg')).includes('not the admin'), 'a Google account that is not the owner gets "not the admin"');
await pg.click('#out');
// the owner
await pg.goto(`http://127.0.0.1:5077/?emu=${OWNER}`);
await pg.click('#google');
await pg.waitForSelector('#app:not(.hidden)', { timeout: 20000 });
await pg.waitForFunction(() => document.querySelector('#waiting').textContent.includes('K7Q 2M9'), null, { timeout: 15000 });
ok(true, 'owner signs in; the waiting list shows phone K7Q 2M9');
await pg.click('.pick');
ok(await pg.inputValue('#pid') === pid, '"Make password" fills in the Phone ID');
await pg.fill('#pname', 'Ahmad');
await pg.click('#make');
await pg.waitForSelector('#result:not(.hidden)', { timeout: 15000 });
const pw = (await pg.textContent('#pw')).trim();
ok(/^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(pw), 'password made: ' + pw);
ok((await pg.getAttribute('#wa', 'href')).includes(encodeURIComponent(pw)), 'WhatsApp link carries the password');
await pg.screenshot({ path: '/tmp/admin-1.png', fullPage: true });
// the phone types it
const hash = createHash('sha256').update(pw.replace('-', '')).digest('hex');
const inv = await fetch(FS + 'invites/' + hash, { headers: H }).then(j);
ok(inv.fields?.name?.stringValue === 'Ahmad', 'the phone reads its password (same fingerprint as the game makes)');
const now = '1765000100';
r = await fetch(FS + 'players?documentId=' + su.localId, { method: 'POST', headers: H, body: JSON.stringify({ fields: {
  name: { stringValue: 'Ahmad' }, pid: { stringValue: pid }, invite: { stringValue: hash }, active: { booleanValue: true },
  joined: { integerValue: now }, seen: { integerValue: now }, build: { stringValue: 'g7-a' } } }) });
ok(r.status === 200, 'the phone joins');
r = await fetch(FS + `players/${su.localId}/drives?documentId=d1765000100abcde`, { method: 'POST', headers: H, body: JSON.stringify({ fields: {
  at: { integerValue: now }, secs: { integerValue: '900' }, km: { doubleValue: 6.4 }, sar: { integerValue: '300' },
  fines: { arrayValue: { values: [{ mapValue: { fields: { k: { stringValue: 'redlight' }, sar: { integerValue: '300' } } } }] } },
  mistakes: { arrayValue: { values: [{ stringValue: 'signal' }] } }, good: { integerValue: '4' }, crashes: { integerValue: '1' },
  map: { stringValue: 'real' }, mode: { stringValue: 'free' }, build: { stringValue: 'g7-a' } } }) });
ok(r.status === 200, 'a drive uploads');
// the page shows the player + record
await pg.click('#reload');
await pg.waitForFunction(() => document.querySelector('#players').textContent.includes('Ahmad') && document.querySelector('#players').textContent.includes('6.4 km'), null, { timeout: 15000 });
const txt = await pg.textContent('#players');
ok(txt.includes('playing') && txt.includes('SAR 300') && txt.includes('1') , 'Players: Ahmad, playing, 6.4 km, SAR 300');
ok((await pg.textContent('#waiting')).includes('None'), 'the phone left the waiting list');
await pg.click('details summary');
await pg.screenshot({ path: '/tmp/admin-2.png', fullPage: true });
ok((await pg.textContent('#players')).includes('redlight'), 'Last drives lists the fine');
// fines off → the phone sees it
await pg.click('.rxb');
await pg.waitForFunction(() => document.querySelector('#players').textContent.includes('fines off'), null, { timeout: 15000 });
const rx = await fetch(FS + 'players/' + su.localId, { headers: H }).then(j);
ok(rx.fields.relaxed?.booleanValue === true, 'Fines off → the phone reads relaxed = true');
await pg.screenshot({ path: '/tmp/admin-3.png', fullPage: true });
// switch off → the phone sees it
await pg.click('.tog');
await pg.waitForFunction(() => document.querySelector('#players').textContent.includes('switched off'), null, { timeout: 15000 });
const me = await fetch(FS + 'players/' + su.localId, { headers: H }).then(j);
ok(me.fields.active.booleanValue === false, 'Switch off → the phone reads active = false');
// a new password for the same phone replaces the old one
await pg.fill('#pid', 'k7q 2m9'); await pg.fill('#pname', 'Ahmad'); await pg.click('#make');
await pg.waitForFunction((old) => document.querySelector('#pw').textContent.trim() !== old, pw, { timeout: 15000 });
const old = await fetch(FS + 'invites/' + hash, { headers: H });
ok(old.status === 404 || old.status === 403, 'making a new password removes the old one');
// delete
pg.on('dialog', d => d.accept());
await pg.click('.del');
await pg.waitForFunction(() => document.querySelector('#players').textContent.includes('No players'), null, { timeout: 15000 });
const gone = await fetch(FS + 'players/' + su.localId, { headers: H });
ok(gone.status === 404, 'Delete player removes the account');
await browser.close(); srv.close();
console.log(`RESULT: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
