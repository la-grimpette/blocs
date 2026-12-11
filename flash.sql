-- Case « Flash » : à lancer une fois dans Supabase > SQL Editor
alter table ascents add column if not exists flash boolean not null default false;
drop function if exists rate_route(text, uuid, int);
drop function if exists list_routes(text);
drop function if exists get_route(text, uuid);

create or replace function list_routes(p_token text)
returns table (id uuid, name text, comment text, sit_start boolean, wall_id uuid, opener text, mine boolean, marks jsonb, thumb text,
  created_at timestamptz, updated_at timestamptz, avg_grade numeric, n_ascents int, n_flash int)
language plpgsql stable security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  return query select r.id, r.name, r.comment, r.sit_start, r.wall_id, u.bucque, r.owner_key = me, r.marks, r.thumb, r.created_at, r.updated_at,
      (select round(avg(a.grade), 2) from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id and a.flash)
    from routes r join users u on u.bucque_key = r.owner_key order by r.created_at desc;
end $$;

create or replace function get_route(p_token text, p_id uuid)
returns table (id uuid, name text, comment text, sit_start boolean, wall_id uuid, opener text, mine boolean, marks jsonb, thumb text, photo text,
  created_at timestamptz, updated_at timestamptz, avg_grade numeric, n_ascents int, ascents jsonb)
language plpgsql stable security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  return query select r.id, r.name, r.comment, r.sit_start, r.wall_id, u.bucque, r.owner_key = me, r.marks, r.thumb, r.photo, r.created_at, r.updated_at,
      (select round(avg(a.grade), 2) from ascents a where a.route_id = r.id),
      (select count(*)::int from ascents a where a.route_id = r.id),
      coalesce((select jsonb_agg(jsonb_build_object('bucque', au.bucque, 'grade', a.grade, 'flash', a.flash, 'at', a.created_at) order by a.created_at desc)
        from ascents a join users au on au.bucque_key = a.bucque_key where a.route_id = r.id), '[]'::jsonb)
    from routes r join users u on u.bucque_key = r.owner_key where r.id = p_id;
end $$;

create or replace function rate_route(p_token text, p_route uuid, p_grade int, p_flash boolean default null) returns void
language plpgsql security definer set search_path = public as $$
declare me text := _me(p_token);
begin
  insert into ascents (route_id, bucque_key, grade, flash) values (p_route, me, p_grade, coalesce(p_flash, false))
    on conflict (route_id, bucque_key) do update set grade = excluded.grade, flash = coalesce(p_flash, ascents.flash), created_at = now();
end $$;

grant execute on function list_routes(text), get_route(text, uuid), rate_route(text, uuid, int, boolean) to anon;
