-- Journal des visites : à lancer une fois dans Supabase > SQL Editor
-- Une ligne par personne et par heure au plus. À consulter dans Table Editor > visites (ou SQL : select * from visites;)
create table if not exists visits (
  id         bigint generated always as identity primary key,
  bucque_key text not null references users(bucque_key) on delete cascade on update cascade,
  at         timestamptz not null default now()
);
create index if not exists visits_who on visits (bucque_key, at desc);
alter table visits enable row level security;
revoke all on visits from anon, authenticated;

create or replace function log_visit(p_token text) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  if not exists (select 1 from visits where bucque_key = me and at > now() - interval '1 hour') then
    insert into visits (bucque_key) values (me);
  end if;
end $$;
grant execute on function log_visit(text) to anon;

-- Vue lisible, heure de Paris, plus récentes en premier
create or replace view visites as
  select concat_ws(' ', u.bucque, u.fams, u.proms) as grimpeur,
         to_char(v.at at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI') as quand
    from visits v join users u on u.bucque_key = v.bucque_key
    order by v.at desc;
revoke all on visites from anon, authenticated;
