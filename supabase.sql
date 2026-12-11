-- Appli Blocs : base de données Supabase
-- À coller dans Supabase > SQL Editor > New query, puis "Run". On peut le relancer sans risque.
-- Connexion : chacun entre sa bucque, qui est son compte (pas de mot de passe, pas de code de salle).

create extension if not exists pgcrypto with schema extensions;

-- Comptes (une bucque = un compte) et sessions de connexion
create table if not exists users (
  bucque_key text primary key,
  bucque text not null,
  created_at timestamptz not null default now()
);
create table if not exists sessions (
  token text primary key,
  bucque_key text not null references users(bucque_key) on delete cascade,
  created_at timestamptz not null default now()
);

-- Les murs de la salle, placés sur le plan (x, y entre 0 et 1)
create table if not exists walls (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  x real not null default 0.5,
  y real not null default 0.5,
  created_at timestamptz not null default now()
);

-- Les voies. Les photos sont stockées en JPEG compressé (base64).
create table if not exists routes (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  sit_start boolean not null default false,
  wall_id uuid references walls(id) on delete set null,
  owner_key text not null references users(bucque_key),
  marks jsonb not null default '[]',
  thumb text not null,
  photo text not null,
  comment text,
  no_shoes boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Qui a fait quelle voie, avec sa note de difficulté (1 à 5). Une note par compte et par voie.
create table if not exists ascents (
  route_id uuid not null references routes(id) on delete cascade,
  bucque_key text not null references users(bucque_key) on delete cascade,
  grade int not null check (grade between 1 and 5),
  flash boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (route_id, bucque_key)
);

-- Les murs de la salle (noms définitifs, mêmes identifiants que dans l'appli)
insert into walls (id, name, x, y) values
  ('00000000-0000-4000-8000-000000000001', 'Mur 1', 0.6065, 0.1404),
  ('00000000-0000-4000-8000-000000000002', 'Mur 2', 0.9032, 0.3667),
  ('00000000-0000-4000-8000-000000000003', 'Mur 3', 0.6935, 0.9333),
  ('00000000-0000-4000-8000-000000000005', 'Mur 5', 0.229, 0.7368),
  ('00000000-0000-4000-8000-000000000006', 'Mur 6', 0.0968, 0.4035)
on conflict (id) do nothing;

-- Plan de la salle (inutilisé pour l'instant : le plan est dessiné dans l'appli)
create table if not exists app_config (id int primary key default 1 check (id = 1), plan text);
insert into app_config (id) values (1) on conflict do nothing;

-- Personne ne lit les tables directement : tout passe par les fonctions ci-dessous.
alter table users enable row level security;
alter table sessions enable row level security;
alter table walls enable row level security;
alter table routes enable row level security;
alter table ascents enable row level security;
alter table app_config enable row level security;
revoke all on users, sessions, walls, routes, ascents, app_config from anon, authenticated;

-- Retrouve le compte d'une session, ou refuse
create or replace function _me(p_token text) returns text
language plpgsql stable security definer set search_path = public as $$
declare k text;
begin
  select bucque_key into k from sessions where token = p_token;
  if k is null then raise exception 'session invalide'; end if;
  return k;
end $$;

-- Connexion
create or replace function user_exists(p_token text, p_bucque text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from users where bucque_key = lower(trim(p_bucque)));
$$;

create or replace function login(p_token text, p_bucque text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare k text := lower(trim(coalesce(p_bucque, ''))); b text; t text;
begin
  if k = '' then return json_build_object('error', 'Indique ta bucque'); end if;
  insert into users (bucque_key, bucque) values (k, trim(p_bucque)) on conflict (bucque_key) do nothing;
  select bucque into b from users where bucque_key = k;
  t := encode(gen_random_bytes(24), 'hex');
  insert into sessions (token, bucque_key) values (t, k);
  return json_build_object('token', t, 'bucque', b);
end $$;

create or replace function logout(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from sessions where token = p_token;
$$;

-- Voies
-- Commentaire de l'ouvreur (ajout du 11/12) : colonne + fonctions qui le renvoient
alter table routes add column if not exists comment text;
drop function if exists list_routes(text);
drop function if exists get_route(text, uuid);
drop function if exists save_route(text, uuid, text, boolean, uuid, jsonb, text, text);
-- Flash (ajout du 11/12) : case « Flash » quand on note une voie
alter table ascents add column if not exists flash boolean not null default false;
drop function if exists rate_route(text, uuid, int);
-- Sans chaussons (ajout du 11/12) : case cochée par l'ouvreur
alter table routes add column if not exists no_shoes boolean not null default false;
drop function if exists save_route(text, uuid, text, boolean, uuid, jsonb, text, text, text);

create or replace function list_routes(p_token text)
returns table (id uuid, name text, comment text, no_shoes boolean, sit_start boolean, wall_id uuid, opener text, mine boolean, marks jsonb, thumb text,
  created_at timestamptz, updated_at timestamptz, avg_grade numeric, n_ascents int, n_flash int)
language plpgsql stable security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  return query select r.id, r.name, r.comment, r.no_shoes, r.sit_start, r.wall_id, u.bucque, r.owner_key = me, r.marks, r.thumb, r.created_at, r.updated_at,
      (select round(avg(a.grade), 2) from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id and a.flash)
    from routes r join users u on u.bucque_key = r.owner_key order by r.created_at desc;
end $$;

create or replace function get_route(p_token text, p_id uuid)
returns table (id uuid, name text, comment text, no_shoes boolean, sit_start boolean, wall_id uuid, opener text, mine boolean, marks jsonb, thumb text, photo text,
  created_at timestamptz, updated_at timestamptz, avg_grade numeric, n_ascents int, ascents jsonb)
language plpgsql stable security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  return query select r.id, r.name, r.comment, r.no_shoes, r.sit_start, r.wall_id, u.bucque, r.owner_key = me, r.marks, r.thumb, r.photo, r.created_at, r.updated_at,
      (select round(avg(a.grade), 2) from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id),
      coalesce((select jsonb_agg(jsonb_build_object('bucque', au.bucque, 'grade', a.grade, 'flash', a.flash, 'at', a.created_at) order by a.created_at desc)
        from ascents a join users au on au.bucque_key = a.bucque_key where a.route_id = r.id), '[]'::jsonb)
    from routes r join users u on u.bucque_key = r.owner_key where r.id = p_id;
end $$;

create or replace function save_route(p_token text, p_id uuid, p_name text, p_sit_start boolean,
  p_wall_id uuid, p_marks jsonb, p_thumb text, p_photo text, p_comment text default null, p_no_shoes boolean default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token); v_id uuid;
begin
  if p_wall_id is null then raise exception 'Choisissez un mur'; end if;
  if p_id is null then
    insert into routes (name, sit_start, wall_id, owner_key, marks, thumb, photo, comment, no_shoes)
      values (p_name, p_sit_start, p_wall_id, me, p_marks, p_thumb, p_photo, nullif(btrim(left(p_comment, 500)), ''), coalesce(p_no_shoes, false)) returning id into v_id;
  else
    update routes set name = p_name, sit_start = p_sit_start, wall_id = p_wall_id, marks = p_marks,
      thumb = coalesce(p_thumb, thumb), photo = coalesce(p_photo, photo), updated_at = now(),
      comment = case when p_comment is null then comment else nullif(btrim(left(p_comment, 500)), '') end,
      no_shoes = coalesce(p_no_shoes, no_shoes)
      where id = p_id and owner_key = me returning id into v_id;
    if v_id is null then raise exception 'Seul l''ouvreur peut modifier cette voie'; end if;
  end if;
  return v_id;
end $$;

create or replace function delete_route(p_token text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  delete from routes where id = p_id and owner_key = me;
  if not found then raise exception 'Seul l''ouvreur peut supprimer cette voie'; end if;
end $$;

-- Murs : un mur nommé est définitif, on peut seulement en ajouter
create or replace function list_walls(p_token text)
returns table (id uuid, name text, x real, y real)
language plpgsql stable security definer set search_path = public as $$
begin
  perform _me(p_token);
  return query select w.id, w.name, w.x, w.y from walls w order by w.created_at;
end $$;

create or replace function add_wall(p_token text, p_name text, p_x real, p_y real) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  perform _me(p_token);
  if coalesce(trim(p_name), '') = '' then raise exception 'nom manquant'; end if;
  insert into walls (name, x, y) values (trim(p_name), p_x, p_y) returning id into v_id;
  return v_id;
end $$;

create or replace function get_plan(p_token text) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  perform _me(p_token);
  return (select plan from app_config where id = 1);
end $$;

-- Notes de difficulté (au nom du compte connecté)
create or replace function rate_route(p_token text, p_route uuid, p_grade int, p_flash boolean default null) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  insert into ascents (route_id, bucque_key, grade, flash) values (p_route, me, p_grade, coalesce(p_flash, false))
    on conflict (route_id, bucque_key) do update set grade = excluded.grade, flash = coalesce(p_flash, ascents.flash), created_at = now();
end $$;

create or replace function unrate_route(p_token text, p_route uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  delete from ascents where route_id = p_route and bucque_key = me;
end $$;

revoke execute on function _me(text) from public, anon, authenticated;
grant execute on function user_exists(text, text), login(text, text), logout(text),
  list_routes(text), get_route(text, uuid), save_route(text, uuid, text, boolean, uuid, jsonb, text, text, text, boolean),
  delete_route(text, uuid), list_walls(text), add_wall(text, text, real, real), get_plan(text),
  rate_route(text, uuid, int, boolean), unrate_route(text, uuid) to anon;

-- ===== Notifications (nouvelle voie) =====
create table if not exists push_subs (
  endpoint   text primary key,
  bucque_key text not null references users(bucque_key) on delete cascade,
  sub        jsonb not null,
  created_at timestamptz not null default now()
);
alter table push_subs enable row level security;
revoke all on push_subs from anon, authenticated;

create or replace function save_push(p_token text, p_sub jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  if coalesce(p_sub->>'endpoint', '') = '' then raise exception 'abonnement invalide'; end if;
  insert into push_subs (endpoint, bucque_key, sub) values (p_sub->>'endpoint', me, p_sub)
    on conflict (endpoint) do update set bucque_key = excluded.bucque_key, sub = excluded.sub, created_at = now();
end $$;
grant execute on function save_push(text, jsonb) to anon;

-- La base prévient la fonction « notify-new-route » à chaque nouvelle voie.
create extension if not exists pg_net;
alter table routes add column if not exists notified boolean not null default false;

create or replace function notify_new_route() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(
    url := 'https://uubiwwmpdhvawqscvcpl.supabase.co/functions/v1/notify-new-route',
    body := jsonb_build_object('id', new.id)
  );
  return new;
exception when others then
  return new;  -- une notif ratée ne doit jamais empêcher de publier
end $$;

drop trigger if exists routes_notify on routes;
create trigger routes_notify after insert on routes
  for each row execute function notify_new_route();

-- ===== Commentaires sur les voies =====
create table if not exists comments (
  id         uuid primary key default gen_random_uuid(),
  route_id   uuid not null references routes(id) on delete cascade,
  bucque_key text not null references users(bucque_key) on delete cascade,
  body       text not null check (length(body) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists comments_route on comments (route_id, created_at);
alter table comments enable row level security;
revoke all on comments from anon, authenticated;

create or replace function list_comments(p_token text, p_route uuid)
returns table (id uuid, bucque text, body text, created_at timestamptz, mine boolean)
language plpgsql stable security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  return query select c.id, u.bucque, c.body, c.created_at, c.bucque_key = me
    from comments c join users u on u.bucque_key = c.bucque_key
    where c.route_id = p_route order by c.created_at;
end $$;

create or replace function add_comment(p_token text, p_route uuid, p_body text) returns uuid
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token); v text := btrim(left(coalesce(p_body, ''), 500)); v_id uuid;
begin
  if v = '' then raise exception 'Commentaire vide'; end if;
  insert into comments (route_id, bucque_key, body) values (p_route, me, v) returning id into v_id;
  return v_id;
end $$;

create or replace function delete_comment(p_token text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  delete from comments where id = p_id and bucque_key = me;
  if not found then raise exception 'Tu ne peux supprimer que tes commentaires'; end if;
end $$;

grant execute on function list_comments(text, uuid), add_comment(text, uuid, text), delete_comment(text, uuid) to anon;

-- ===== Fam's et prom's =====
alter table users add column if not exists fams text;
alter table users add column if not exists proms text;

create or replace function list_users(p_token text)
returns table (bucque_key text, bucque text, fams text, proms text)
language plpgsql stable security definer set search_path = public as $$
begin
  perform _me(p_token);
  return query select u.bucque_key, u.bucque, u.fams, u.proms from users u;
end $$;

create or replace function set_profile(p_token text, p_fams text, p_proms text) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token); f text := btrim(left(coalesce(p_fams, ''), 20)); p text := btrim(left(coalesce(p_proms, ''), 20));
begin
  if f = '' then raise exception 'Indique ta fam''s'; end if;
  if p = '' then raise exception 'Indique ta prom''s'; end if;
  update users set fams = f, proms = p where bucque_key = me;
end $$;

grant execute on function list_users(text), set_profile(text, text, text) to anon;

-- ===== Journal des visites =====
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

-- Corrections à la main :
-- Renommer un mur :   update walls set name = 'Nouveau nom' where name = 'Ancien nom';
-- Supprimer un mur :  delete from walls where name = 'Nom';   (ses voies passent « sans mur »)
