-- Borne la longueur des colonnes texte restées sans plafond dans le schéma
-- métier (tasks.note, activities.description) et formalise les bornes
-- nommées sur organizations (name, address) pour prévenir les abus de stockage.

-- Troncature préalable avec WHERE explicite si une ligne existante dépasse.
update public.tasks
   set note = left(note, 2000)
 where char_length(note) > 2000;

update public.activities
   set description = left(description, 5000)
 where char_length(description) > 5000;

update public.organizations
   set name = left(name, 200)
 where char_length(name) > 200;

update public.organizations
   set address = left(address, 500)
 where char_length(address) > 500;

-- Les tables sont petites et la migration passe hors trafic sur tenkko
-- (voir .squawk.toml) : validation directe sans phase NOT VALID.
alter table public.tasks
  -- squawk-ignore constraint-missing-not-valid
  add constraint tasks_note_length_check
  check (char_length(note) <= 2000);

alter table public.activities
  -- squawk-ignore constraint-missing-not-valid
  add constraint activities_description_length_check
  check (char_length(description) <= 5000);

alter table public.organizations
  -- squawk-ignore constraint-missing-not-valid
  add constraint organizations_name_length_check
  check (char_length(name) between 2 and 200);

alter table public.organizations
  -- squawk-ignore constraint-missing-not-valid
  add constraint organizations_address_length_check
  check (char_length(address) <= 500);
