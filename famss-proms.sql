-- Fam's et prom's des grimpeurs : à lancer une fois dans Supabase > SQL Editor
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
