// La base est la vraie barrière (AGENTS.md, règle 7) : chaque refus est vérifié
// par l'API, avec le jeton d'un compte qui n'a pas le droit.
import { expect, test } from '@playwright/test';
import { freshAccount, seedData } from '../support/flutter';
import { must, rest, rpc, signIn } from '../support/supabase';

type Reply = { status: number; body: any };

/**
 * Refus de la base, et pour la bonne raison : un 403 vient aussi d'un droit de
 * table manquant ou d'un jeton expiré. On vérifie donc le code et le message.
 */
function expectDenied(res: Reply, message: string | RegExp) {
  expect(res.status, JSON.stringify(res.body)).toBe(403);
  expect(res.body.code).toBe('42501');
  expect(res.body.message).toMatch(message);
}

const rls = /row-level security/;

test.describe('Droits vérifiés par la base (RLS)', () => {
  test("un EHPAD ne touche pas aux activités d'une autre structure", async () => {
    const s = seedData();
    const ehpad = await signIn(s.ehpad.email, s.ehpad.password);
    const id = s.activities.upcoming.id;

    const upd = await rest(ehpad, 'PATCH', `activities?id=eq.${id}`, { title: 'Piratée' });
    expect(upd.status < 300 ? upd.body : []).toEqual([]);

    const del = await rest(ehpad, 'DELETE', `activities?id=eq.${id}`);
    expect(del.status < 300 ? del.body : []).toEqual([]);

    const ins = await rest(ehpad, 'POST', 'activities', {
      organization_id: s.association.orgId, title: 'Intruse', starts_at: new Date().toISOString(),
      ends_at: new Date().toISOString(), location: 'Ailleurs', capacity: 5, theme: 'Musique',
    });
    expectDenied(ins, rls);

    const asso = await signIn(s.association.email, s.association.password);
    const still = await rest(asso, 'GET', `activities?id=eq.${id}&select=title`);
    expect(still.body).toEqual([{ title: s.activities.upcoming.title }]);
  });

  test("une association ne lit ni n'écrit le journal d'un EHPAD", async () => {
    const s = seedData();
    const ehpad = await signIn(s.ehpad.email, s.ehpad.password);
    const asso = await signIn(s.association.email, s.association.password);

    // Témoin : une nouvelle existe et l'EHPAD la lit. Sans elle, une lecture vide
    // ne prouverait rien.
    const [entry] = await must(
      rest(ehpad, 'POST', 'journal_entries', {
        ehpad_id: s.ehpad.orgId, care_recipient_id: s.resident.id, author_id: ehpad.userId, content: 'Nouvelle témoin des droits.',
      }),
      'Nouvelle témoin',
    );
    const own = await rest(ehpad, 'GET', `journal_entries?id=eq.${entry.id}&select=id`);
    expect(own.body).toEqual([{ id: entry.id }]);

    const residents = await rest(asso, 'GET', `care_recipients?id=eq.${s.resident.id}&select=id`);
    expect(residents.body).toEqual([]);

    const read = await rest(asso, 'GET', `journal_entries?id=eq.${entry.id}&select=id`);
    expect(read.body).toEqual([]);

    const ins = await rest(asso, 'POST', 'journal_entries', {
      ehpad_id: s.ehpad.orgId, care_recipient_id: s.resident.id, author_id: asso.userId, content: 'Fausse nouvelle',
    });
    expectDenied(ins, rls);
  });

  test('un compte sans structure ne modifie aucune structure et ne donne aucun rôle', async () => {
    const s = seedData();
    const me = (await freshAccount('Intrus')).session;

    const upd = await rest(me, 'PATCH', `organizations?id=eq.${s.association.orgId}`, { name: 'Prise de contrôle' });
    expect(upd.status < 300 ? upd.body : []).toEqual([]);

    const add = await rpc(me, 'add_organization_staff_by_email', { p_email: s.family.email });
    expectDenied(add, 'not attached to an organization');

    // Un autre compte que le sien : changer son propre rôle est refusé à tous, admin
    // compris. Un compte jetable : si la garde cédait, aucun autre scénario n'en pâtirait.
    const target = (await freshAccount('Cible')).session;
    const role = await rpc(me, 'set_user_role', { target: target.userId, new_role: 'admin' });
    expectDenied(role, 'forbidden');

    const asso = await signIn(s.association.email, s.association.password);
    const org = await rest(asso, 'GET', `organizations?id=eq.${s.association.orgId}&select=name`);
    expect(org.body).toEqual([{ name: s.association.orgName }]);
  });

  test("une structure ne pointe pas les inscrits d'une autre", async () => {
    const s = seedData();
    const ehpad = await signIn(s.ehpad.email, s.ehpad.password);
    const family = await signIn(s.family.email, s.family.password);
    const query = `registrations?activity_id=eq.${s.activities.upcoming.id}&select=id,attendance,attendance_note&order=id`;
    const before = await rest(family, 'GET', query);
    expect(before.body.length).toBeGreaterThan(0);
    const target = before.body[0];

    const res = await rpc(ehpad, 'mark_registration_attendance', {
      p_registration_id: target.id, p_attendance: target.attendance === 'venu' ? 'pas_venu' : 'venu', p_note: 'Pointage intrus',
    });
    expectDenied(res, 'not allowed to mark attendance for this registration');

    const after = await rest(family, 'GET', query);
    expect(after.body).toEqual(before.body);
  });
});
