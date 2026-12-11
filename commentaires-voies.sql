-- Commentaires de tout le monde sur une voie : à lancer une fois dans Supabase > SQL Editor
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
