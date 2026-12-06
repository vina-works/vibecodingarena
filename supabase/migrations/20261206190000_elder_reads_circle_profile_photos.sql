-- Le compte Aine lie a une personne aidee lit les portraits des membres ayant
-- rejoint son cercle (#278).
--
-- Pourquoi : l'app Aine affiche les visages des aidants autour de la personne.
-- La fonction can_read_profile_photo verifiait shares_circle_with, qui exige
-- d'etre membre ou createur du cercle. Le compte Aine lie (care_recipients.account_id)
-- n'etant pas membre, il ne voyait pas les portraits des membres du cercle.

create or replace function public.can_read_profile_photo(folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select folder = (select auth.uid())::text
    or exists (
      select 1 from public.profiles p
      where p.id::text = folder
        and (
          public.shares_circle_with(p.id)
          or exists (
            select 1
            from public.care_recipients cr
            join public.circle_members cm on cm.care_recipient_id = cr.id
            where cr.account_id = (select auth.uid())
              and cm.profile_id = p.id
              and cm.joined_at is not null
          )
        )
    )
    or exists (
      select 1 from public.care_recipients cr
      where cr.id::text = folder
        and (public.is_in_circle(cr.id) or cr.account_id = (select auth.uid()))
        -- Un id de personne aidee se choisit a l'insert : un dossier qui est
        -- l'id d'un profil reste celui du profil, jamais celui d'une fiche.
        and not exists (select 1 from public.profiles p where p.id = cr.id)
    );
$$;

revoke all on function public.can_read_profile_photo(text) from public, anon;
grant execute on function public.can_read_profile_photo(text) to authenticated;
