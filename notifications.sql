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
