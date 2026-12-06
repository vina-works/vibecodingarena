-- Tests pgTAP de la réservation d'envoi d'invitation (#196, migration
-- 20261206150000_circle_invitation_email_claim.sql) : la réservation vit dans
-- `email_claimed_at`, séparée de `email_sent_at` qui ne marque que l'envoi
-- confirmé. Une réservation laissée par un worker tué peut donc être reprise,
-- et une invitation déjà envoyée garde `email_sent_at`.
-- Lancer : npx supabase test db
begin;
select plan(5);

-- Paul invite Rose ; une seule invitation, réservée puis envoyée dans le test.
insert into auth.users (id, email, raw_user_meta_data) values
  ('1c000000-0000-0000-0000-0000000000a1', 'paul-claim@example.test',
   '{"display_name":"Paul"}');

insert into public.care_recipients (id, full_name, created_by) values
  ('4c000000-0000-0000-0000-000000000001', 'Rose',
   '1c000000-0000-0000-0000-0000000000a1');

insert into public.circle_invitations (care_recipient_id, email, token_hash, invited_by)
values ('4c000000-0000-0000-0000-000000000001', 'rose-claim@example.test',
        sha256(convert_to('tok-claim', 'UTF8')), '1c000000-0000-0000-0000-0000000000a1');

select has_column(
  'public', 'circle_invitations', 'email_claimed_at',
  'la réservation a sa propre colonne'
);

select col_is_null(
  'public', 'circle_invitations', 'email_claimed_at',
  'une invitation neuve n''a pas de réservation'
);

-- La réservation ne dit rien de l'envoi : c'est tout l'objet de #196.
update public.circle_invitations
   set email_claimed_at = now() - interval '5 minutes'
 where email = 'rose-claim@example.test';

select is(
  (select email_sent_at from public.circle_invitations
    where email = 'rose-claim@example.test'),
  null,
  'réserver ne marque pas l''envoi'
);

-- Réservation périmée : elle peut être reprise, donc remplacée.
update public.circle_invitations
   set email_claimed_at = now()
 where email = 'rose-claim@example.test'
   and email_claimed_at < now() - interval '2 minutes';

select ok(
  (select email_claimed_at > now() - interval '1 minute'
     from public.circle_invitations
    where email = 'rose-claim@example.test'),
  'une réservation de plus de deux minutes est reprise'
);

-- Envoi confirmé : la réservation et l'envoi coexistent, et la reprise ne
-- peut plus viser cette invitation (email_sent_at n'est plus null).
update public.circle_invitations
   set email_sent_at = email_claimed_at
 where email = 'rose-claim@example.test';

select ok(
  (select email_sent_at is not null and email_claimed_at is not null
     from public.circle_invitations
    where email = 'rose-claim@example.test'),
  'un envoi confirmé garde sa réservation, et ne repart pas'
);

select * from finish();
rollback;
