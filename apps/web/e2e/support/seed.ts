// Données de la recette, créées à chaque lancement avec un suffixe unique :
// la suite ne vide jamais la base locale, qu'un autre agent peut utiliser.
import { writeFileSync } from 'node:fs';
import { SEED_FILE } from './env';
import { must, rest, rpc, signUp, type Session } from './supabase';

export type Account = { email: string; password: string; name: string; userId: string };

export type Seed = {
  run: string;
  password: string;
  association: Account & { orgId: string; orgName: string };
  ehpad: Account & { orgId: string; orgName: string };
  family: Account;
  colleague: Account;
  outsider: Account;
  resident: { id: string; name: string };
  registeredResident: { id: string; name: string };
  activities: {
    upcoming: { id: string; title: string };
    past: { id: string; title: string };
    toDelete: { id: string; title: string };
  };
};

const day = 24 * 60 * 60 * 1000;

function slot(offsetDays: number, hour: number, hours = 2) {
  const start = new Date(Date.now() + offsetDays * day);
  start.setHours(hour, 0, 0, 0);
  const end = new Date(start.getTime() + hours * 60 * 60 * 1000);
  return { starts_at: start.toISOString(), ends_at: end.toISOString() };
}

export async function seed(): Promise<Seed> {
  const run = Date.now().toString(36);
  const password = `Recette-${run}-pw`;
  const mail = (who: string) => `recette-web-${who}-${run}@example.test`;

  async function account(who: string, name: string): Promise<[Account, Session]> {
    const s = await signUp(mail(who), password, name);
    return [{ email: s.email, password, name, userId: s.userId }, s];
  }

  const [asso, assoS] = await account('asso', `Camille Asso ${run}`);
  const [ehpad, ehpadS] = await account('ehpad', `Dominique Ehpad ${run}`);
  const [family, familyS] = await account('famille', `Sacha Famille ${run}`);
  const [colleague] = await account('collegue', `Alix Collegue ${run}`);
  const [outsider] = await account('externe', `Noa Externe ${run}`);

  const assoOrgName = `Les Amis du Quartier ${run}`;
  const ehpadOrgName = `EHPAD Les Tilleuls ${run}`;
  const assoOrgId = await must(
    rpc(assoS, 'create_organization', { p_name: assoOrgName, p_type: 'association', p_address: '12 rue des Lilas, Lille' }),
    'Structure association',
  );
  const ehpadOrgId = await must(
    rpc(ehpadS, 'create_organization', { p_name: ehpadOrgName, p_type: 'ehpad', p_address: '3 avenue du Parc, Roubaix' }),
    'Structure EHPAD',
  );

  // Deux proches de la famille, tous deux résidents de l'EHPAD (journal) et inscrits
  // aux activités de l'association (pointage).
  async function careRecipient(fullName: string, ehpadId: string | null) {
    const id = crypto.randomUUID();
    await must(
      rest(familyS, 'POST', 'care_recipients', { id, full_name: fullName, created_by: familyS.userId, ehpad_id: ehpadId }, 'return=minimal'),
      `Proche ${fullName}`,
    );
    await must(
      rest(familyS, 'POST', 'circle_members', {
        care_recipient_id: id, profile_id: familyS.userId, role: 'principal', joined_at: new Date().toISOString(),
      }, 'return=minimal'),
      `Cercle de ${fullName}`,
    );
    return { id, name: fullName };
  }
  const resident = await careRecipient(`Jeanne Martin ${run}`, ehpadOrgId);
  const registeredResident = await careRecipient(`Paul Durand ${run}`, ehpadOrgId);

  async function activity(title: string, offsetDays: number) {
    const rows = await must(
      rest(assoS, 'POST', 'activities', {
        organization_id: assoOrgId, title, description: 'Activité de la recette web.',
        ...slot(offsetDays, 14), location: 'Salle des fêtes', capacity: 10, theme: 'Musique',
        step_free: true, companion_welcome: true,
      }),
      `Activité ${title}`,
    );
    return { id: rows[0].id as string, title };
  }
  const upcoming = await activity(`Chorale du jeudi ${run}`, 3);
  const past = await activity(`Loto de novembre ${run}`, -10);
  // Activité supprimée par un scénario alors qu'elle a un inscrit.
  const toDelete = await activity(`Visite du musée ${run}`, 5);

  const register = (activityId: string, cr: { id: string; name: string }) =>
    must(
      rest(familyS, 'POST', 'registrations', {
        activity_id: activityId, care_recipient_id: cr.id, registered_by: familyS.userId, status: 'proposee',
      }, 'return=minimal'),
      `Inscription de ${cr.name}`,
    );
  await register(upcoming.id, registeredResident);
  await register(upcoming.id, resident);
  await register(toDelete.id, registeredResident);

  const data: Seed = {
    run, password,
    association: { ...asso, orgId: assoOrgId, orgName: assoOrgName },
    ehpad: { ...ehpad, orgId: ehpadOrgId, orgName: ehpadOrgName },
    family, colleague, outsider, resident, registeredResident,
    activities: { upcoming, past, toDelete },
  };
  writeFileSync(SEED_FILE, JSON.stringify(data, null, 2));
  return data;
}
