// La base est la vraie barrière (AGENTS.md, règle 7) : chaque refus est vérifié
// par l'API, avec le jeton d'un compte qui n'a pas le droit.
import { expect, test } from '@playwright/test';
import { freshAccount, seedData } from '../support/flutter';
import { rest, rpc, signIn } from '../support/supabase';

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
    expect(ins.status).toBe(403);

    const asso = await signIn(s.association.email, s.association.password);
    const still = await rest(asso, 'GET', `activities?id=eq.${id}&select=title`);
    expect(still.body).toEqual([{ title: s.activities.upcoming.title }]);
  });

  test("une association ne lit ni n'écrit le journal d'un EHPAD", async () => {
    const s = seedData();
    const asso = await signIn(s.association.email, s.association.password);
    const residents = await rest(asso, 'GET', `care_recipients?ehpad_id=eq.${s.ehpad.orgId}&select=id`);
    expect(residents.body).toEqual([]);

    const ins = await rest(asso, 'POST', 'journal_entries', {
      ehpad_id: s.ehpad.orgId, care_recipient_id: s.resident.id, author_id: asso.userId, content: 'Fausse nouvelle',
    });
    expect(ins.status).toBe(403);

    const entries = await rest(asso, 'GET', `journal_entries?care_recipient_id=eq.${s.resident.id}`);
    expect(entries.body).toEqual([]);
  });

  test('un compte sans structure ne modifie aucune structure et ne se donne pas de rôle', async () => {
    const s = seedData();
    const me = (await freshAccount('Intrus')).session;

    const upd = await rest(me, 'PATCH', `organizations?id=eq.${s.association.orgId}`, { name: 'Prise de contrôle' });
    expect(upd.status < 300 ? upd.body : []).toEqual([]);

    const add = await rpc(me, 'add_organization_staff_by_email', { p_email: s.family.email });
    expect(add.status).toBeGreaterThanOrEqual(400);

    const role = await rpc(me, 'set_user_role', { target: me.userId, new_role: 'admin' });
    expect(role.status).toBeGreaterThanOrEqual(400);

    const asso = await signIn(s.association.email, s.association.password);
    const org = await rest(asso, 'GET', `organizations?id=eq.${s.association.orgId}&select=name`);
    expect(org.body).toEqual([{ name: s.association.orgName }]);
  });

  test("une structure ne pointe pas les inscrits d'une autre", async () => {
    const s = seedData();
    const ehpad = await signIn(s.ehpad.email, s.ehpad.password);
    const family = await signIn(s.family.email, s.family.password);
    const regs = await rest(family, 'GET', `registrations?activity_id=eq.${s.activities.upcoming.id}&select=id`);
    expect(regs.body.length).toBeGreaterThan(0);
    const res = await rpc(ehpad, 'mark_registration_attendance', {
      p_registration_id: regs.body[0].id, p_attendance: 'venu', p_note: null,
    });
    expect(res.status).toBeGreaterThanOrEqual(400);
  });
});
