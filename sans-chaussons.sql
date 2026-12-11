-- Case « Sans chaussons » : à lancer une fois dans Supabase > SQL Editor
alter table routes add column if not exists no_shoes boolean not null default false;
drop function if exists list_routes(text);
drop function if exists get_route(text, uuid);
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

grant execute on function list_routes(text), get_route(text, uuid),
  save_route(text, uuid, text, boolean, uuid, jsonb, text, text, text, boolean) to anon;
