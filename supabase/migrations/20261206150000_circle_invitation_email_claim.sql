-- #196 : séparation de la réservation et de l'envoi confirmé de l'e-mail d'invitation.
--
-- Évite qu'une invitation reste bloquée en « déjà envoyée » si le worker est
-- interrompu entre la réservation et le retour du serveur SMTP.

alter table public.circle_invitations
  add column if not exists email_claimed_at timestamptz;

comment on column public.circle_invitations.email_claimed_at is
  'Date de réservation de l''envoi par l''Edge Function avant appel SMTP. L''envoi confirmé est marqué dans email_sent_at après succès SMTP. Une réservation de plus de 2 minutes peut être reprise.';
