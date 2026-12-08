-- Adds this month's class count and a gentle "it's been a while" flag to get_my_rhythm,
-- plus class popularity for ordering Explore Classes on Home.
drop function if exists public.get_my_rhythm(uuid);

create or replace function public.get_my_rhythm(p_organization_id uuid)
returns table (
  rebook_session_id uuid,            -- next week's twin of their last class, if open and not booked
  rebook_starts_at timestamptz,
  rebook_class_name text,
  rebook_instructor_name text,
  rebook_last_class_at timestamptz,
  usual_session_ids uuid[],          -- upcoming (8 days) sessions matching their habits
  plan_name text,
  plan_credits_per_cycle integer,    -- null when unlimited
  plan_is_unlimited boolean,
  plan_used_this_cycle integer,      -- classes booked or taken in the current period
  plan_renews_at timestamptz,
  classes_this_month integer,        -- taken (or started) this calendar month, studio time
  days_since_last_class integer,     -- null if they've never come
  is_lapsed boolean                  -- 10+ days since their last class and nothing booked
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_profile uuid := private.current_profile_id();
  v_last_id uuid; v_last_type uuid; v_last_start timestamptz; v_last_loc uuid;
  v_twin_id uuid; v_twin_start timestamptz; v_twin_name text; v_twin_instr text;
  v_usual uuid[];
  v_m_id uuid; v_m_name text; v_m_credits integer; v_m_unlimited boolean;
  v_m_start timestamptz; v_m_end timestamptz;
  v_used integer;
  v_month integer; v_days integer; v_has_upcoming boolean;
begin
  if v_profile is null then
    raise exception 'not_signed_in';
  end if;

  -- Their most recent class in the last 7 days that has finished.
  select s.id, s.class_type_id, s.starts_at, s.location_id into v_last_id, v_last_type, v_last_start, v_last_loc
  from public.bookings b join public.class_sessions s on s.id = b.class_session_id
  where b.organization_id = p_organization_id and b.profile_id = v_profile
    and b.status in ('attended', 'booked')
    and s.ends_at <= now() and s.starts_at > now() - interval '7 days'
  order by s.starts_at desc limit 1;

  if v_last_id is not null then
    select s.id, s.starts_at, ct.name, ip.first_name into v_twin_id, v_twin_start, v_twin_name, v_twin_instr
    from public.class_sessions s
    join public.class_types ct on ct.id = s.class_type_id
    left join public.profiles ip on ip.id = coalesce(s.instructor_profile_id, s.default_instructor_profile_id)
    where s.organization_id = p_organization_id and s.location_id = v_last_loc
      and s.class_type_id = v_last_type and s.status = 'scheduled'
      and s.starts_at > now()
      and s.starts_at between v_last_start + interval '7 days' - interval '1 hour'
                          and v_last_start + interval '7 days' + interval '1 hour'
      -- not already booked or waitlisted on it
      and not exists (select 1 from public.bookings b2 where b2.class_session_id = s.id
                      and b2.profile_id = v_profile and b2.status = 'booked')
      and not exists (select 1 from public.waitlist_entries w where w.class_session_id = s.id
                      and w.profile_id = v_profile and w.status in ('waiting', 'offered'))
    order by abs(extract(epoch from s.starts_at - (v_last_start + interval '7 days')))
    limit 1;
  end if;

  -- Habits from the last 120 days: a weekday + time slot seen twice, or a class type seen 3 times.
  with hist as (
    select s.class_type_id,
           extract(isodow from s.starts_at at time zone 'America/Toronto')::int as dow,
           (extract(hour from s.starts_at at time zone 'America/Toronto') * 60
            + extract(minute from s.starts_at at time zone 'America/Toronto'))::int as mins
    from public.bookings b join public.class_sessions s on s.id = b.class_session_id
    where b.organization_id = p_organization_id and b.profile_id = v_profile
      and b.status in ('attended', 'booked', 'no_show', 'late_cancelled')
      and s.starts_at > now() - interval '120 days'
  ),
  slots as (select dow, mins from hist group by dow, mins having count(*) >= 2),
  types as (select class_type_id from hist group by class_type_id having count(*) >= 3)
  select coalesce(array_agg(s.id order by s.starts_at), '{}') into v_usual
  from public.class_sessions s
  where s.organization_id = p_organization_id and s.status = 'scheduled'
    and s.starts_at > now() and s.starts_at < now() + interval '8 days'
    and (
      exists (select 1 from slots sl
              where sl.dow = extract(isodow from s.starts_at at time zone 'America/Toronto')::int
                and abs(sl.mins - (extract(hour from s.starts_at at time zone 'America/Toronto') * 60
                                   + extract(minute from s.starts_at at time zone 'America/Toronto'))::int) <= 30)
      or s.class_type_id in (select class_type_id from types)
    );

  -- Current membership and how much of this period is used.
  select m.id, p.name, p.credits_per_cycle, p.is_unlimited, m.current_period_start, m.current_period_end
    into v_m_id, v_m_name, v_m_credits, v_m_unlimited, v_m_start, v_m_end
  from public.memberships m join public.products p on p.id = m.product_id
  where m.organization_id = p_organization_id and m.profile_id = v_profile and m.status = 'active'
  order by p.is_unlimited desc, m.current_period_end desc nulls last
  limit 1;

  if v_m_id is not null and v_m_start is not null then
    select count(*) into v_used
    from public.bookings b join public.class_sessions s on s.id = b.class_session_id
    left join public.credit_grants g on g.id = b.credit_grant_id
    where b.organization_id = p_organization_id and b.profile_id = v_profile
      and b.status in ('booked', 'attended', 'no_show', 'late_cancelled')
      and (b.membership_id = v_m_id or g.membership_id = v_m_id)
      and s.starts_at >= v_m_start
      and (v_m_end is null or s.starts_at < v_m_end);
  end if;

  select count(*) filter (where s.starts_at >= (date_trunc('month', now() at time zone 'America/Toronto') at time zone 'America/Toronto')),
         (now() at time zone 'America/Toronto')::date - max(s.starts_at at time zone 'America/Toronto')::date
    into v_month, v_days
  from public.bookings b join public.class_sessions s on s.id = b.class_session_id
  where b.organization_id = p_organization_id and b.profile_id = v_profile
    and b.status in ('attended', 'booked') and s.starts_at <= now();

  select exists (select 1 from public.bookings b join public.class_sessions s on s.id = b.class_session_id
                 where b.organization_id = p_organization_id and b.profile_id = v_profile
                   and b.status = 'booked' and s.starts_at > now())
    into v_has_upcoming;

  return query select
    v_twin_id, v_twin_start, v_twin_name, v_twin_instr,
    case when v_twin_id is not null then v_last_start end,
    v_usual,
    v_m_name,
    case when coalesce(v_m_unlimited, false) then null else v_m_credits end,
    coalesce(v_m_unlimited, false),
    case when v_m_id is not null then coalesce(v_used, 0) end,
    v_m_end,
    coalesce(v_month, 0),
    v_days,
    coalesce(v_days >= 10 and not v_has_upcoming, false);
end;
$$;

revoke all on function public.get_my_rhythm(uuid) from public, anon;
grant execute on function public.get_my_rhythm(uuid) to authenticated;

-- How busy each class has been in the last 90 days at a location, for ordering "Explore Classes".
-- Counts only; no member data.
create or replace function public.get_class_popularity(p_location_id uuid)
returns table (class_code text, class_name text, recent_bookings integer)
language sql
stable
security definer
set search_path = ''
as $$
  select ct.code, ct.name, count(b.id)::int
  from public.class_types ct
  left join public.class_sessions s on s.class_type_id = ct.id and s.location_id = p_location_id
       and s.starts_at > now() - interval '90 days' and s.starts_at <= now()
  left join public.bookings b on b.class_session_id = s.id and b.status in ('attended', 'booked', 'no_show', 'late_cancelled')
  where ct.is_active
  group by ct.code, ct.name;
$$;

revoke all on function public.get_class_popularity(uuid) from public, anon;
grant execute on function public.get_class_popularity(uuid) to authenticated;
