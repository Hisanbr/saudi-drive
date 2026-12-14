// Security-rule tests for firebase/firestore.rules (Firestore emulator).
// Run: cd firebase && OWNER=you@gmail.com npx firebase emulators:exec --only firestore --project demo-rukhsah "node test/rules.test.mjs"
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, collection, getDocs } from 'firebase/firestore';

const OWNER = process.env.OWNER || 'owner@example.com';
const rules = readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8').replace('minhajbr513@gmail.com', OWNER);
const env = await initializeTestEnvironment({ projectId: 'demo-rukhsah', firestore: { rules, host: '127.0.0.1', port: 8080 } });

let pass = 0, fail = 0;
async function t(name, p) {
  try { await p; pass++; console.log('PASS ', name); } catch (e) { fail++; console.log('FAIL ', name, '—', e.message); }
}
const gtoken = (email) => ({ email, email_verified: true, firebase: { sign_in_provider: 'google.com' } });
const admin = env.authenticatedContext('owneruid', gtoken(OWNER)).firestore();
const stranger = env.authenticatedContext('stranger', gtoken('someone@gmail.com')).firestore();
const anonTok = { firebase: { sign_in_provider: 'anonymous' } };
const A = env.authenticatedContext('uidA', anonTok).firestore();   // nephew A's phone
const B = env.authenticatedContext('uidB', anonTok).firestore();   // another phone (no password)
const nobody = env.unauthenticatedContext().firestore();
const now = 1765000000;
const H = 'a'.repeat(64), H2 = 'b'.repeat(64);
const drive = (o = {}) => ({ at: now, secs: 600, km: 4.2, sar: 300, fines: [{ k: 'speed', sar: 300 }], mistakes: ['signal'], good: 3, crashes: 0, map: 'real', mode: 'free', build: 'g7-a', ...o });
const player = (o = {}) => ({ name: 'Ahmad', pid: 'K7Q2M9', invite: H, active: true, joined: now, seen: now, build: 'g7-a', ...o });

// phones
await t('phone registers its own ID', assertSucceeds(setDoc(doc(A, 'phones/K7Q2M9'), { uid: 'uidA', at: now, build: 'g7-a' })));
await t('phone ID must look right', assertFails(setDoc(doc(B, 'phones/k7q'), { uid: 'uidB', at: now, build: 'g7-a' })));
await t('cannot register for another uid', assertFails(setDoc(doc(B, 'phones/BBBBBB'), { uid: 'uidA', at: now, build: 'g7-a' })));
await t('cannot take over a phone ID', assertFails(setDoc(doc(B, 'phones/K7Q2M9'), { uid: 'uidB', at: now, build: 'g7-a' })));
await t('no extra fields', assertFails(setDoc(doc(B, 'phones/BBBBBB'), { uid: 'uidB', at: now, build: 'g7-a', x: 1 })));
await t('signed-out cannot register', assertFails(setDoc(doc(nobody, 'phones/CCCCCC'), { uid: 'x', at: now, build: 'g7-a' })));
await t('phone reads its own ID', assertSucceeds(getDoc(doc(A, 'phones/K7Q2M9'))));
await t('other phone cannot read it', assertFails(getDoc(doc(B, 'phones/K7Q2M9'))));
await t('only admin lists phones', assertFails(getDocs(collection(A, 'phones'))));
await t('admin lists phones', assertSucceeds(getDocs(collection(admin, 'phones'))));
await t('a stranger with Google is not admin', assertFails(getDocs(collection(stranger, 'phones'))));

// invites
await t('phone cannot make itself a password', assertFails(setDoc(doc(A, 'invites/' + H), { uid: 'uidA', name: 'Ahmad', pid: 'K7Q2M9', at: now })));
await t('admin makes a password', assertSucceeds(setDoc(doc(admin, 'invites/' + H), { uid: 'uidA', name: 'Ahmad', pid: 'K7Q2M9', at: now })));
await t('the right phone reads its password', assertSucceeds(getDoc(doc(A, 'invites/' + H))));
await t('another phone cannot use it', assertFails(getDoc(doc(B, 'invites/' + H))));
await t('nobody can list passwords', assertFails(getDocs(collection(A, 'invites'))));

// players
await t('B cannot join with A\'s password', assertFails(setDoc(doc(B, 'players/uidB'), player({ pid: 'BBBBBB' }))));
await t('A cannot join with a made-up password', assertFails(setDoc(doc(A, 'players/uidA'), player({ invite: H2 }))));
await t('A cannot change the name', assertFails(setDoc(doc(A, 'players/uidA'), player({ name: 'Boss' }))));
await t('A cannot join switched off… or with extra fields', assertFails(setDoc(doc(A, 'players/uidA'), player({ money: 99999 }))));
await t('A joins with the password', assertSucceeds(setDoc(doc(A, 'players/uidA'), player())));
await t('A cannot join twice (overwrite)', assertFails(setDoc(doc(A, 'players/uidA'), player({ joined: now + 5 }))));
await t('A updates last seen', assertSucceeds(updateDoc(doc(A, 'players/uidA'), { seen: now + 60, build: 'g7-b' })));
await t('A cannot switch itself off', assertFails(updateDoc(doc(A, 'players/uidA'), { active: false })));
await t('A cannot rename itself', assertFails(updateDoc(doc(A, 'players/uidA'), { name: 'X' })));
await t('A reads itself', assertSucceeds(getDoc(doc(A, 'players/uidA'))));
await t('B cannot read A', assertFails(getDoc(doc(B, 'players/uidA'))));
await t('A cannot delete itself', assertFails(deleteDoc(doc(A, 'players/uidA'))));

// drives
await t('A uploads a drive', assertSucceeds(setDoc(doc(A, 'players/uidA/drives/d1765000000abc'), drive())));
await t('double upload counts once (no overwrite)', assertFails(setDoc(doc(A, 'players/uidA/drives/d1765000000abc'), drive({ sar: 0 }))));
await t('A cannot delete a drive', assertFails(deleteDoc(doc(A, 'players/uidA/drives/d1765000000abc'))));
await t('cap: 700 km in one drive', assertFails(setDoc(doc(A, 'players/uidA/drives/d2xxxxxxxx'), drive({ km: 700 }))));
await t('cap: 7 h drive', assertFails(setDoc(doc(A, 'players/uidA/drives/d3xxxxxxxx'), drive({ secs: 25200 }))));
await t('cap: negative fines', assertFails(setDoc(doc(A, 'players/uidA/drives/d4xxxxxxxx'), drive({ sar: -5 }))));
await t('cap: extra fields (money)', assertFails(setDoc(doc(A, 'players/uidA/drives/d5xxxxxxxx'), drive({ money: 5 }))));
await t('B cannot write into A\'s record', assertFails(setDoc(doc(B, 'players/uidA/drives/d6xxxxxxxx'), drive())));
await t('B (no account) cannot upload', assertFails(setDoc(doc(B, 'players/uidB/drives/d7xxxxxxxx'), drive())));
await t('B cannot read A\'s drives', assertFails(getDocs(collection(B, 'players/uidA/drives'))));
await t('admin reads A\'s drives', assertSucceeds(getDocs(collection(admin, 'players/uidA/drives'))));

// M9: the licence application
const lic = (o = {}) => ({ state: 'applied', name: 'Ahmad Khan', at: now, sum: { km: 120.5, theory: 18, fines: 2 }, ...o });
await t('A applies for the licence', assertSucceeds(updateDoc(doc(A, 'players/uidA'), { licence: lic() })));
await t('A cannot apply twice while waiting', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic({ at: now + 5 }) })));
await t('A cannot approve itself', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic({ state: 'approved' }) })));
await t('admin asks for more practice', assertSucceeds(updateDoc(doc(admin, 'players/uidA'), { licence: { ...lic(), state: 'practice', note: 'More km', dec_at: now + 9 } })));
await t('A cannot write a licence number', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic({ no: 'MR-SA-000009' }) })));
await t('A cannot send a huge record', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic({ sum: Object.fromEntries([...Array(30)].map((_, i) => ['k' + i, i])) }) })));
await t('A cannot apply and change the name field together', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic(), name: 'Boss' })));
await t('A applies again after the practice', assertSucceeds(updateDoc(doc(A, 'players/uidA'), { licence: lic({ dec_at: now + 9 }) })));
await t('admin approves with a number', assertSucceeds(updateDoc(doc(admin, 'players/uidA'), { licence: { ...lic(), state: 'approved', no: 'MR-SA-000001', dec_at: now + 20 } })));
await t('A cannot overwrite an approved licence', assertFails(updateDoc(doc(A, 'players/uidA'), { licence: lic() })));
await t('B cannot apply for A', assertFails(updateDoc(doc(B, 'players/uidA'), { licence: lic() })));

// switch off
await t('admin switches A off', assertSucceeds(updateDoc(doc(admin, 'players/uidA'), { active: false })));
await t('switched-off A cannot upload', assertFails(setDoc(doc(A, 'players/uidA/drives/d8xxxxxxxx'), drive())));
await t('switched-off A cannot switch itself back on', assertFails(updateDoc(doc(A, 'players/uidA'), { active: true })));
await t('A sees it is switched off', getDoc(doc(A, 'players/uidA')).then(s => { if (s.data().active !== false) throw new Error('still on'); }));
await t('admin deletes A completely', assertSucceeds(deleteDoc(doc(admin, 'players/uidA'))));

await env.cleanup();
console.log(`RESULT: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
