// Security rules tests. Run from the firebase folder:  npm run test:rules
// (starts the Firestore emulator, then runs this file).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, increment, query, setDoc,
  updateDoc, where, writeBatch, runTransaction, arrayUnion,
} from 'firebase/firestore';

const setup = JSON.parse(readFileSync(new URL('../bootstrap.json', import.meta.url)));
const ORG = `orgs/${setup.orgId}`;
const DAY = 86400000;

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-societyos',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

// ── People ────────────────────────────────────────────────────────────────
const people = {
  president: { roleId: 'president' },
  eventHead: { roleId: 'event_head', department: 'nonTechnical' },
  techHead: { roleId: 'technical_head', department: 'technical' },
  webLead: { roleId: 'domain_lead', domainId: 'web', department: 'technical' },
  appLead: { roleId: 'domain_lead', domainId: 'app', department: 'technical' },
  webMember: { roleId: 'member', domainId: 'web' },
  appMember: { roleId: 'member', domainId: 'app' },
  applicant: { roleId: 'member', domainId: 'web', status: 'pending' },
  appApplicant: { roleId: 'member', domainId: 'app', status: 'pending' },
};
const emailOf = (uid) => `${uid.toLowerCase()}@kiit.ac.in`;
function member(uid, p) {
  return {
    id: uid, name: uid, email: emailOf(uid), roleId: p.roleId,
    status: p.status ?? 'active', joinedAt: new Date().toISOString(),
    domainId: p.domainId ?? null, department: p.department ?? null,
    phone: '', year: 2, branch: 'CSE', bio: '', skills: [], github: '',
    linkedin: '', history: [], needsPasswordReset: false,
  };
}
function event(id, extra = {}) {
  const starts = Date.now() + 2 * DAY;
  return {
    id, title: id, type: 'workshop', description: '', venue: 'Hall',
    startsAt: new Date(starts).toISOString(),
    endsAt: new Date(starts + 3600000).toISOString(),
    domainId: 'web', organizerIds: ['webLead'], budget: 0, capacity: null,
    teamMin: 1, teamMax: 1, rsvpIds: [], checkInSecret: 's', checkInOpen: false,
    cancelled: false, isPublic: true, outcome: '', galleryUrls: [],
    createdBy: 'webLead', createdAt: new Date().toISOString(), ...extra,
  };
}
function mirror(e, guests = 0) {
  const { budget, organizerIds, rsvpIds, checkInSecret, checkInOpen, ...rest } = e;
  return {
    ...rest, rsvps: rsvpIds.length, guests,
    startsAtMs: Date.parse(e.startsAt), endsAtMs: Date.parse(e.endsAt),
  };
}

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const b = writeBatch(db);
    b.set(doc(db, `${ORG}/meta/org`), setup.org);
    for (const d of setup.domains) b.set(doc(db, `${ORG}/domains/${d.id}`), d);
    for (const r of setup.roles) b.set(doc(db, `${ORG}/roles/${r.id}`), r);
    for (const [uid, p] of Object.entries(people)) b.set(doc(db, `${ORG}/members/${uid}`), member(uid, p));
    for (const uid of ['applicant', 'appApplicant']) {
      b.set(doc(db, `${ORG}/applications/${uid}`), {
        id: uid, memberId: uid, domainId: people[uid].domainId, stage: 'applied',
      });
    }
    b.set(doc(db, `${ORG}/expenses/e1`), {
      id: 'e1', title: 'Pizza', amount: 500, submittedBy: 'webMember',
      submittedAt: new Date().toISOString(), stage: 'leadReview', domainId: 'web', history: [],
    });
    b.set(doc(db, `${ORG}/expenses/e2`), {
      id: 'e2', title: 'Cables', amount: 300, submittedBy: 'webLead',
      submittedAt: new Date().toISOString(), stage: 'headVerification', domainId: 'web', history: [],
    });
    const ev = event('ev1', { capacity: 3, rsvpIds: ['webMember'] });
    b.set(doc(db, `${ORG}/events/ev1`), ev);
    b.set(doc(db, `${ORG}/publicEvents/ev1`), mirror(ev));
    const team = event('team', { teamMin: 2, teamMax: 3 });
    b.set(doc(db, `${ORG}/events/team`), team);
    b.set(doc(db, `${ORG}/publicEvents/team`), mirror(team));
    const old = event('old', { startsAt: new Date(Date.now() - 3 * DAY).toISOString(), endsAt: new Date(Date.now() - 2 * DAY).toISOString() });
    b.set(doc(db, `${ORG}/events/old`), old);
    b.set(doc(db, `${ORG}/publicEvents/old`), mirror(old));
    b.set(doc(db, `${ORG}/invites/newlead@kiit.ac.in`), {
      id: 'newlead@kiit.ac.in', name: 'New Lead', roleId: 'domain_lead', domainId: 'cloud', department: 'technical',
    });
    await b.commit();
  });
});

const as = (uid, email = emailOf(uid)) => env.authenticatedContext(uid, {
  email, email_verified: true, firebase: { sign_in_provider: 'google.com' },
}).firestore();
const guest = (uid) => env.authenticatedContext(uid, {
  firebase: { sign_in_provider: 'anonymous' },
}).firestore();
const nobody = () => env.unauthenticatedContext().firestore();
const col = (db, c) => collection(db, `${ORG}/${c}`);
const ref = (db, p) => doc(db, `${ORG}/${p}`);

// ── Tests ─────────────────────────────────────────────────────────────────
describe('sign-in gate', () => {
  test('visitors read the public event list and nothing else', async () => {
    await assertSucceeds(getDocs(col(nobody(), 'publicEvents')));
    await assertFails(getDocs(col(nobody(), 'events')));
    await assertFails(getDoc(ref(nobody(), 'meta/org')));
    await assertFails(getDocs(col(guest('g1'), 'members')));
  });
  test('only verified campus Google accounts get in', async () => {
    await assertSucceeds(getDoc(ref(as('stranger'), 'meta/org')));
    await assertFails(getDoc(ref(as('x', 'x@gmail.com'), 'meta/org')));
    await assertFails(getDoc(ref(as('y', 'y@notkiit.ac.in.evil.com'), 'meta/org')));
    const unverified = env.authenticatedContext('z', {
      email: 'z@kiit.ac.in', email_verified: false, firebase: { sign_in_provider: 'google.com' },
    }).firestore();
    await assertFails(getDoc(ref(unverified, 'meta/org')));
  });
});

describe('joining', () => {
  test('a newcomer can only ask to join as a pending member', async () => {
    const db = as('newbie');
    await assertFails(setDoc(ref(db, 'members/newbie'), member('newbie', { roleId: 'president' })));
    await assertFails(setDoc(ref(db, 'members/newbie'), member('newbie', { roleId: 'member', domainId: 'web' })));
    await assertSucceeds(setDoc(ref(db, 'members/newbie'), member('newbie', { roleId: 'member', domainId: 'web', status: 'pending' })));
    await assertSucceeds(setDoc(ref(db, 'applications/newbie'), { id: 'newbie', memberId: 'newbie', domainId: 'web', stage: 'applied' }));
    await assertFails(setDoc(ref(db, 'notices/n1'), { id: 'n1', recipientId: 'webLead', read: false }));
    await assertSucceeds(getDoc(ref(db, 'members/newbie')));
    await assertFails(getDocs(col(db, 'members')));
    await assertFails(getDocs(col(db, 'events')));
  });
  test('an invited lead claims exactly the invited role', async () => {
    const db = as('newlead', 'NewLead@kiit.ac.in');
    await assertSucceeds(getDoc(ref(db, 'invites/newlead@kiit.ac.in')));
    await assertFails(setDoc(ref(db, 'members/newlead'), member('newlead', { roleId: 'president', domainId: 'cloud' })));
    await assertSucceeds(setDoc(ref(db, 'members/newlead'), member('newlead', { roleId: 'domain_lead', domainId: 'cloud', department: 'technical' })));
    await assertSucceeds(deleteDoc(ref(db, 'invites/newlead@kiit.ac.in')));
    await assertFails(getDoc(ref(as('other'), 'invites/newlead@kiit.ac.in')));
  });
  test('a lead reviews own-domain requests; core reviews all', async () => {
    const lead = as('webLead');
    await assertSucceeds(getDocs(query(col(lead, 'applications'), where('domainId', '==', 'web'))));
    await assertFails(getDocs(col(lead, 'applications')));
    await assertSucceeds(updateDoc(ref(lead, 'members/applicant'), { status: 'active' }));
    await assertFails(updateDoc(ref(lead, 'members/appApplicant'), { status: 'active' }));
    const core = as('eventHead');
    await assertSucceeds(getDocs(col(core, 'applications')));
    await assertSucceeds(updateDoc(ref(core, 'members/appApplicant'), { status: 'active' }));
  });
  test('edits write only the fields they change, so older records still work', async () => {
    // Records made before a field existed (here leadOf) lack it. A full
    // rewrite would add it and be refused; the app patches instead.
    const full = { ...member('applicant', people.applicant), status: 'active', leadOf: [] };
    await assertFails(setDoc(ref(as('webLead'), 'members/applicant'), full));
    await assertSucceeds(updateDoc(ref(as('webLead'), 'members/applicant'), { status: 'active', domainId: 'web' }));
  });
  test('only the President/VP set who else leads a domain', async () => {
    await assertFails(setDoc(ref(as('faker'), 'members/faker'),
      { ...member('faker', { roleId: 'member', domainId: 'web', status: 'pending' }), leadOf: ['web'] }));
    await assertFails(updateDoc(ref(as('webLead'), 'members/webLead'), { leadOf: ['app'] }));
    await assertSucceeds(updateDoc(ref(as('techHead'), 'members/techHead'), { leadOf: ['app'] }));
    await assertSucceeds(updateDoc(ref(as('president'), 'members/techHead'), { leadOf: ['app'] }));
    await assertSucceeds(updateDoc(ref(as('president'), 'members/president'), { leadOf: ['cloud'] }));
  });
  test('nobody can promote themselves', async () => {
    await assertFails(updateDoc(ref(as('webMember'), 'members/webMember'), { roleId: 'president' }));
    await assertSucceeds(updateDoc(ref(as('webMember'), 'members/webMember'), { bio: 'Hi' }));
    await assertFails(updateDoc(ref(as('applicant'), 'members/applicant'), { status: 'active' }));
  });
});

describe('core powers and handing over seats', () => {
  test('core members add and change people, but never touch core seats', async () => {
    const core = as('eventHead');
    // Anything non-core: change roles, appoint leads, add invites.
    await assertSucceeds(updateDoc(ref(core, 'members/webMember'),
      { roleId: 'domain_lead', domainId: 'web', department: 'technical' }));
    await assertSucceeds(updateDoc(ref(core, 'members/appLead'), { roleId: 'member', leadOf: [] }));
    await assertSucceeds(setDoc(ref(core, 'invites/x@kiit.ac.in'),
      { id: 'x@kiit.ac.in', name: 'X', roleId: 'member', domainId: 'web' }));
    // Core seats are the President's: no appointing, removing, or inviting.
    await assertFails(updateDoc(ref(core, 'members/appMember'), { roleId: 'president' }));
    await assertFails(updateDoc(ref(core, 'members/appMember'), { roleId: 'technical_head' }));
    await assertFails(updateDoc(ref(core, 'members/techHead'), { roleId: 'member' }));
    await assertFails(updateDoc(ref(core, 'members/president'), { roleId: 'member' }));
    await assertFails(setDoc(ref(core, 'invites/y@kiit.ac.in'),
      { id: 'y@kiit.ac.in', name: 'Y', roleId: 'president' }));
    await assertSucceeds(updateDoc(ref(as('president'), 'members/appMember'), { roleId: 'technical_head' }));
    // Whole-term reset stays with the President.
    await assertFails(updateDoc(ref(core, 'meta/org'), { currentTerm: '2099' }));
    await assertFails(setDoc(ref(core, 'roles/member'), { ...setup.roles.find((r) => r.id === 'member'), name: 'x' }));
    // They see and run everything the President does.
    await assertSucceeds(getDocs(col(core, 'income')));
    await assertSucceeds(getDocs(col(core, 'audit')));
  });
  test('the President can reset every office in a new term, including their own', async () => {
    const db = as('president');
    const b = writeBatch(db);
    const reset = { roleId: 'member', department: null, history: [{ term: '2026-27', roleId: 'x', domainId: null }], status: 'active', disabledAt: null, leadOf: [] };
    b.update(ref(db, 'members/president'), reset);
    b.update(ref(db, 'members/techHead'), reset);
    b.update(ref(db, 'members/webLead'), reset);
    b.update(ref(db, 'members/appMember'), { roleId: 'president', department: null, leadOf: [] });
    await assertFails(updateDoc(ref(as('eventHead'), 'members/techHead'), reset));
    await assertSucceeds(b.commit());
  });
  test('a core member hands their seat to any non-core member, in one batch', async () => {
    const db = as('eventHead');
    const b = writeBatch(db);
    b.update(ref(db, 'members/eventHead'), { roleId: 'member', department: null, leadOf: [], handedOverTo: 'appMember' });
    b.update(ref(db, 'members/appMember'), { roleId: 'event_head', department: 'nonTechnical', leadOf: [] });
    await assertSucceeds(b.commit());
    const got = (await getDoc(ref(as('president'), 'members/appMember'))).data();
    assert.equal(got.roleId, 'event_head');
    assert.equal(got.domainId, 'app');
  });
  test('a handover cannot be half done, faked, or aimed at a core member', async () => {
    const db = as('eventHead');
    // Stepping down without a successor in the same batch.
    await assertFails(updateDoc(ref(db, 'members/eventHead'), { roleId: 'member', handedOverTo: 'appMember' }));
    // Promoting someone without stepping down.
    await assertFails(updateDoc(ref(db, 'members/appMember'), { roleId: 'event_head' }));
    // Swapping seats with another core member.
    const swap = writeBatch(db);
    swap.update(ref(db, 'members/eventHead'), { roleId: 'member', handedOverTo: 'techHead' });
    swap.update(ref(db, 'members/techHead'), { roleId: 'event_head' });
    await assertFails(swap.commit());
    // Successor gets a bigger seat than the leaver held.
    const up = writeBatch(db);
    up.update(ref(db, 'members/eventHead'), { roleId: 'member', handedOverTo: 'appMember' });
    up.update(ref(db, 'members/appMember'), { roleId: 'president' });
    await assertFails(up.commit());
    // A plain member cannot play along.
    const wm = as('webMember');
    const fake = writeBatch(wm);
    fake.update(ref(wm, 'members/webMember'), { roleId: 'member', handedOverTo: 'appMember' });
    fake.update(ref(wm, 'members/appMember'), { roleId: 'member' });
    await assertFails(fake.commit());
  });
  test('a lead hands over to a plain member of their own domain only', async () => {
    const db = as('webLead');
    const ok = writeBatch(db);
    ok.update(ref(db, 'members/webLead'), { roleId: 'member', leadOf: [], handedOverTo: 'webMember' });
    ok.update(ref(db, 'members/webMember'), { roleId: 'domain_lead', department: 'technical', leadOf: [] });
    await assertSucceeds(ok.commit());
    assert.equal((await getDoc(ref(as('president'), 'members/webMember'))).data().domainId, 'web');
    const other = as('appLead');
    const bad = writeBatch(other);
    bad.update(ref(other, 'members/appLead'), { roleId: 'member', handedOverTo: 'webMember' });
    bad.update(ref(other, 'members/webMember'), { roleId: 'domain_lead' });
    await assertFails(bad.commit());
    const toLead = writeBatch(other);
    toLead.update(ref(other, 'members/appLead'), { roleId: 'member', handedOverTo: 'webLead' });
    toLead.update(ref(other, 'members/webLead'), { roleId: 'domain_lead' });
    await assertFails(toLead.commit());
    // A lead cannot hand over a core seat or move a member into another domain.
    const move = writeBatch(other);
    move.update(ref(other, 'members/appLead'), { roleId: 'member', handedOverTo: 'appMember' });
    move.update(ref(other, 'members/appMember'), { roleId: 'domain_lead', domainId: 'web' });
    await assertFails(move.commit());
  });
});

describe('suspending', () => {
  test('a lead suspends only plain members of their domain', async () => {
    const lead = as('webLead');
    await assertSucceeds(updateDoc(ref(lead, 'members/webMember'), { status: 'disabled', disabledAt: new Date().toISOString() }));
    await assertFails(updateDoc(ref(lead, 'members/appMember'), { status: 'disabled' }));
    await assertFails(updateDoc(ref(lead, 'members/appLead'), { status: 'disabled' }));
    await assertFails(updateDoc(ref(lead, 'members/president'), { status: 'disabled' }));
  });
  test('core suspends anyone but themselves; suspended people lose access', async () => {
    const core = as('eventHead');
    await assertSucceeds(updateDoc(ref(core, 'members/appLead'), { status: 'disabled' }));
    await assertFails(updateDoc(ref(core, 'members/eventHead'), { status: 'disabled' }));
    // Only the President suspends core members.
    await assertFails(updateDoc(ref(core, 'members/president'), { status: 'disabled' }));
    await assertFails(updateDoc(ref(core, 'members/techHead'), { status: 'disabled' }));
    await assertSucceeds(updateDoc(ref(as('president'), 'members/techHead'), { status: 'disabled' }));
    await assertFails(getDocs(col(as('appLead'), 'tasks')));
  });
});

describe('reading what the app asks for', () => {
  test('every active member reads the shared collections', async () => {
    const db = as('webMember');
    for (const c of ['members', 'tasks', 'events', 'attendance', 'announcements', 'meetings', 'vault', 'comments']) {
      await assertSucceeds(getDocs(col(db, c)));
    }
  });
  test('money and audit are limited', async () => {
    const m = as('webMember');
    await assertFails(getDocs(col(m, 'expenses')));
    await assertSucceeds(getDocs(query(col(m, 'expenses'), where('submittedBy', '==', 'webMember'))));
    await assertFails(getDocs(col(m, 'income')));
    await assertFails(getDocs(col(m, 'audit')));
    await assertSucceeds(getDocs(query(col(m, 'notices'), where('recipientId', '==', 'webMember'))));
    await assertFails(getDocs(col(m, 'notices')));
    await assertSucceeds(getDocs(col(as('eventHead'), 'expenses')));
    await assertSucceeds(getDocs(col(as('eventHead'), 'income')));
    await assertSucceeds(getDocs(col(as('webLead'), 'expenses')));
    await assertSucceeds(getDocs(col(as('president'), 'audit')));
    await assertSucceeds(getDocs(col(as('president'), 'invites')));
    await assertFails(getDocs(col(as('webLead'), 'invites')));
  });
});

describe('money', () => {
  test('submit as yourself; nobody approves their own claim', async () => {
    const m = as('webMember');
    await assertSucceeds(setDoc(ref(m, 'expenses/e3'), { id: 'e3', submittedBy: 'webMember', stage: 'leadReview', amount: 10 }));
    await assertFails(setDoc(ref(m, 'expenses/e4'), { id: 'e4', submittedBy: 'webMember', stage: 'approved', amount: 10 }));
    await assertFails(updateDoc(ref(m, 'expenses/e1'), { stage: 'approved' }));
    await assertSucceeds(updateDoc(ref(as('webLead'), 'expenses/e1'), { stage: 'headVerification' }));
    await assertFails(updateDoc(ref(as('webLead'), 'expenses/e2'), { stage: 'finalApproval' }));
    await assertFails(updateDoc(ref(as('webLead'), 'expenses/e1'), { amount: 99999 }));
  });
  test('files: members attach small files only', async () => {
    const m = as('webMember');
    await assertSucceeds(setDoc(ref(m, 'files/f1'), { id: 'f1', ownerId: 'webMember', size: 1000, data: 'AA==' }));
    await assertFails(setDoc(ref(m, 'files/f2'), { id: 'f2', ownerId: 'webMember', size: 900000, data: 'AA==' }));
    await assertFails(setDoc(ref(m, 'files/f3'), { id: 'f3', ownerId: 'someoneElse', size: 10, data: 'AA==' }));
  });
});

describe('events and RSVPs', () => {
  test('a member RSVPs only themselves and keeps the visitor count true', async () => {
    const m = as('appMember');
    await assertFails(updateDoc(ref(m, 'events/ev1'), { rsvpIds: ['webMember', 'appMember', 'president'] }));
    await assertSucceeds(updateDoc(ref(m, 'events/ev1'), { rsvpIds: ['webMember', 'appMember'] }));
    await assertSucceeds(updateDoc(ref(m, 'publicEvents/ev1'), { rsvps: 2 }));
    await assertFails(updateDoc(ref(m, 'publicEvents/ev1'), { rsvps: 0 }));
    await assertFails(updateDoc(ref(m, 'publicEvents/ev1'), { title: 'Hacked' }));
  });
  test('RSVP as the app does it: one transaction, latest list, count in step', async () => {
    const m = as('appMember');
    const rsvp = (db, going) => runTransaction(db, async (tx) => {
      const evRef = ref(db, 'events/ev1');
      const data = (await tx.get(evRef)).data();
      const ids = [...data.rsvpIds];
      const i = ids.indexOf('appMember');
      if ((i >= 0) === going) return;
      if (going) ids.push('appMember'); else ids.splice(i, 1);
      tx.update(evRef, { rsvpIds: ids });
      tx.update(ref(db, 'publicEvents/ev1'), { rsvps: ids.length });
    });
    await assertSucceeds(rsvp(m, true));
    // Someone else RSVPs in between: the next transaction reads their id too.
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(ref(ctx.firestore(), 'events/ev1'), { rsvpIds: ['webMember', 'appMember', 'webLead'] });
      await updateDoc(ref(ctx.firestore(), 'publicEvents/ev1'), { rsvps: 3 });
    });
    await assertSucceeds(rsvp(m, false));
    const left = (await getDoc(ref(m, 'events/ev1'))).data().rsvpIds;
    assert.deepEqual(left.sort(), ['webLead', 'webMember']);
    assert.equal((await getDoc(ref(m, 'publicEvents/ev1'))).data().rsvps, 2);
  });
  test('read receipts: arrayUnion of your own id only', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(ref(ctx.firestore(), 'announcements/a1'), {
        id: 'a1', title: 'Hi', body: '', audience: 'society', authorId: 'president',
        createdAt: new Date().toISOString(), pinned: false, readBy: ['president', 'webLead'],
      });
    });
    await assertSucceeds(updateDoc(ref(as('appMember'), 'announcements/a1'), { readBy: arrayUnion('appMember') }));
    await assertSucceeds(updateDoc(ref(as('webMember'), 'announcements/a1'), { readBy: arrayUnion('webMember') }));
    const got = (await getDoc(ref(as('webMember'), 'announcements/a1'))).data().readBy;
    assert.deepEqual(got.sort(), ['appMember', 'president', 'webLead', 'webMember']);
    await assertFails(updateDoc(ref(as('appMember'), 'announcements/a1'), { readBy: arrayUnion('webLead2') }));
  });
  test('a term handover can clear "also leads"', async () => {
    await assertSucceeds(updateDoc(ref(as('president'), 'members/appLead'), { roleId: 'member', leadOf: [] }));
    await assertFails(updateDoc(ref(as('webLead'), 'members/appLead'), { leadOf: [] }));
  });
  test('organisers keep the visitor copy in step but cannot touch seat counts', async () => {
    const lead = as('webLead');
    const e = event('ev2', { createdBy: 'webLead' });
    await assertSucceeds(setDoc(ref(lead, 'events/ev2'), e));
    await assertSucceeds(setDoc(ref(lead, 'publicEvents/ev2'), mirror(e)));
    await assertSucceeds(setDoc(ref(lead, 'publicEvents/ev2'), { title: 'Renamed' }, { merge: true }));
    await assertFails(updateDoc(ref(lead, 'publicEvents/ev2'), { guests: 50 }));
    await assertFails(setDoc(ref(as('appLead'), 'events/ev3'), event('ev3', { createdBy: 'appLead' })));
  });
});

describe('visitor registration', () => {
  const idOf = (eventId, emails) => `r-${eventId}-${emails[0].replace(/[^a-z0-9]/gi, '')}`;
  function register(db, owner, eventId, emails, extra = {}, locks = emails) {
    const id = idOf(eventId, emails);
    const b = writeBatch(db);
    b.set(ref(db, `registrations/${id}`), {
      eventId, ownerId: owner, name: 'Asha', id, email: emails[0], emails,
      createdAt: new Date().toISOString(), members: [], ...extra,
    });
    for (const e of locks) b.set(ref(db, `registrationEmails/${eventId}_${e}`), { email: e, regId: id, ownerId: owner });
    b.update(ref(db, `publicEvents/${eventId}`), { guests: increment(1), lastReg: id });
    return b.commit();
  }
  function cancel(db, eventId, emails, alsoBump = []) {
    const id = idOf(eventId, emails);
    const b = writeBatch(db);
    b.delete(ref(db, `registrations/${id}`));
    for (const e of emails) b.delete(ref(db, `registrationEmails/${eventId}_${e}`));
    b.update(ref(db, `publicEvents/${eventId}`), { guests: increment(-1), lastReg: id });
    for (const other of alsoBump) b.update(ref(db, `publicEvents/${other}`), { guests: increment(-1), lastReg: id });
    return b.commit();
  }

  test('a visitor registers, sees only their own, and cancels', async () => {
    const g = guest('g1');
    await assertSucceeds(register(g, 'g1', 'ev1', ['asha@gmail.com']));
    await assertSucceeds(getDocs(query(col(g, 'registrations'), where('ownerId', '==', 'g1'))));
    await assertFails(getDocs(col(g, 'registrations')));
    await assertFails(getDocs(query(col(guest('g2'), 'registrations'), where('ownerId', '==', 'g1'))));
    await assertSucceeds(getDocs(col(as('webLead'), 'registrations')));
    await assertFails(cancel(guest('g2'), 'ev1', ['asha@gmail.com']));
    await assertSucceeds(cancel(g, 'ev1', ['asha@gmail.com']));
    let guests;
    await env.withSecurityRulesDisabled(async (ctx) => {
      guests = (await getDoc(doc(ctx.firestore(), `${ORG}/publicEvents/ev1`))).get('guests');
    });
    if (guests !== 0) throw new Error(`guests is ${guests}`);
  });
  test('one place per email, and nobody on two teams', async () => {
    await assertSucceeds(register(guest('g1'), 'g1', 'team', ['a@x.com', 'b@x.com']));
    await assertFails(register(guest('g2'), 'g2', 'team', ['a@x.com', 'c@x.com']));
    await assertFails(register(guest('g2'), 'g2', 'team', ['c@x.com', 'b@x.com']));
    await assertSucceeds(register(guest('g2'), 'g2', 'team', ['c@x.com', 'd@x.com']));
  });
  test('team size, capacity, closed events and forged counts are refused', async () => {
    await assertFails(register(guest('g1'), 'g1', 'team', ['solo@x.com']));
    await assertFails(register(guest('g1'), 'g1', 'team', ['1@x.com', '2@x.com', '3@x.com', '4@x.com']));
    await assertFails(register(guest('g1'), 'g1', 'old', ['late@x.com']));
    // ev1: capacity 3, one member RSVP → two guest places.
    await assertSucceeds(register(guest('g1'), 'g1', 'ev1', ['p1@x.com']));
    await assertSucceeds(register(guest('g2'), 'g2', 'ev1', ['p2@x.com']));
    await assertFails(register(guest('g3'), 'g3', 'ev1', ['p3@x.com']));
    // Registering without bumping the count, or as someone else.
    const g = guest('g4');
    await assertFails(setDoc(ref(g, 'registrations/rz'), { id: 'rz', eventId: 'team', ownerId: 'g4', email: 'z@x.com', emails: ['z@x.com', 'y@x.com'] }));
    await assertFails(register(g, 'g5', 'team', ['z@x.com', 'y@x.com']));
    await assertFails(updateDoc(ref(g, 'publicEvents/team'), { guests: 0 }));
  });

  test('a cancellation cannot lower another event\'s seat count', async () => {
    const g = guest('g1');
    await assertSucceeds(register(g, 'g1', 'team', ['a@x.com', 'b@x.com']));
    await assertFails(cancel(g, 'team', ['a@x.com', 'b@x.com'], ['ev1']));
  });
  test('every teammate needs a lock; no repeats, no mixed case', async () => {
    await assertSucceeds(register(guest('g1'), 'g1', 'team', ['a@x.com', 'b@x.com']));
    await assertFails(register(guest('g2'), 'g2', 'team', ['c@x.com', 'b@x.com'], {}, ['c@x.com']));
    await assertFails(register(guest('g3'), 'g3', 'team', ['solo@x.com', 'solo@x.com']));
    await assertFails(register(guest('g4'), 'g4', 'team', ['A@x.com', 'q@x.com']));
  });
  test('the public copy never shows who registered', async () => {
    await assertSucceeds(register(guest('g1'), 'g1', 'ev1', ['asha@gmail.com']));
    const s = await getDoc(ref(nobody(), 'publicEvents/ev1'));
    if (JSON.stringify(s.data()).includes('@')) throw new Error('email leaked');
  });
});

describe('members cannot game shared records', () => {
  test('duplicate RSVPs are refused', async () => {
    await assertFails(updateDoc(ref(as('appMember'), 'events/ev1'), { rsvpIds: ['webMember', 'appMember', 'appMember'] }));
  });
  test('a lead cannot act on another domain\'s expense or touch payout fields', async () => {
    await assertFails(updateDoc(ref(as('appLead'), 'expenses/e1'), { stage: 'headVerification' }));
    await assertFails(updateDoc(ref(as('webLead'), 'expenses/e1'), { paymentRef: 'X' }));
  });
  test('tasks stay in domains the lead runs', async () => {
    const lead = as('webLead');
    await assertSucceeds(setDoc(ref(lead, 'tasks/t1'), { id: 't1', domainId: 'web', createdBy: 'webLead', assigneeIds: [] }));
    await assertFails(updateDoc(ref(lead, 'tasks/t1'), { domainId: 'app' }));
  });
  test('suspended members cannot send notices', async () => {
    await env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), `${ORG}/members/appMember`), { status: 'disabled' }));
    await assertFails(setDoc(ref(as('appMember'), 'notices/n9'), { id: 'n9', recipientId: 'president', read: false }));
  });
});
