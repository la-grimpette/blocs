-- Renomme une bucque partout (compte, sessions, voies, notes, commentaires, notifications).
-- Ici : Flash'MA'k8  ->  Flash'MA'k  (on retire le 8 final).
-- Marche avec l'apostrophe droite ' comme avec l'apostrophe de l'iPhone ’ ; la nouvelle bucque garde la même apostrophe.
do $$
declare
  old_key text; old_bucque text; new_key text; new_bucque text;
begin
  select bucque_key, bucque into old_key, old_bucque from users
    where translate(bucque_key, '’‘`´', '''''''''') = 'flash''ma''k8';
  if old_key is null then
    raise exception 'Bucque introuvable. Bucques proches : %',
      (select string_agg(bucque, ', ') from users where bucque_key ilike 'flash%');
  end if;
  new_bucque := regexp_replace(old_bucque, '8$', '');
  new_key := lower(btrim(new_bucque));

  -- 1. nouveau compte, copie de l'ancien (fam's et prom's comprises)
  create temp table _u on commit drop as select * from users where bucque_key = old_key;
  update _u set bucque_key = new_key, bucque = new_bucque;
  insert into users select * from _u on conflict (bucque_key) do update set bucque = excluded.bucque;

  -- 2. tout ce qui pointe vers l'ancien compte passe sur le nouveau
  update sessions set bucque_key = new_key where bucque_key = old_key;
  update routes   set owner_key  = new_key where owner_key  = old_key;
  delete from ascents a where a.bucque_key = old_key
    and exists (select 1 from ascents b where b.route_id = a.route_id and b.bucque_key = new_key);
  update ascents  set bucque_key = new_key where bucque_key = old_key;
  if to_regclass('public.comments') is not null then
    execute 'update comments set bucque_key = $1 where bucque_key = $2' using new_key, old_key;
  end if;
  if to_regclass('public.visits') is not null then
    execute 'update visits set bucque_key = $1 where bucque_key = $2' using new_key, old_key;
  end if;
  if to_regclass('public.push_subs') is not null then
    execute 'update push_subs set bucque_key = $1 where bucque_key = $2' using new_key, old_key;
  end if;

  -- 3. l'ancien compte, désormais vide, est supprimé
  delete from users where bucque_key = old_key;
end $$;

select * from users where translate(bucque_key, '’‘`´', '''''''''') like 'flash''ma''k%';
