-- Applied to pip-crm as migration shop_conversion_v1 (2026-12-07).
--
-- Shop conversion pieces, all decided in the database (the app only words them):
-- 1. products.bonus_credits: free classes added on purchase ("10 classes + 1 free").
--    Set on the shareable packs: 10 → +1, 15 → +2, 20 → +3.
-- 2. products.spots_limit: a cap on active memberships. Obsessed is capped so 8 spots are left.
--    issue_product refuses with 'sold_out' when full (an owner can override with
--    p_override_eligibility).
-- 3. get_shop_products adds bonus_credits, spots_left, suits_label ("About twice a week"),
--    is_popular (the membership most members hold, once at least 5 do) and is_featured
--    (gift cards in gifting season: Dec 1–24, Feb 1–14, May 1 to Mother's Day).
--    The per-class price now counts bonus classes.
-- 4. get_shop_insights adds what a member has saved on their plan so far, intro progress,
--    and a new recommendation 'after_intro' (a plan to keep going once the intro is mostly used
--    or about to expire).

alter table public.products
  add column if not exists bonus_credits integer not null default 0 check (bonus_credits >= 0),
  add column if not exists spots_limit integer check (spots_limit is null or spots_limit >= 0);

comment on column public.products.bonus_credits is 'Free classes added on purchase of a pack (shown as "+N free").';
comment on column public.products.spots_limit is 'Most active memberships allowed at once; null = no limit.';

update public.products set bonus_credits = case credits_per_purchase when 10 then 1 when 15 then 2 when 20 then 3 else 0 end
where organization_id = '25c31fca-264f-4756-b804-817a3a1cbc50' and kind = 'shareable_pack';

update public.products p
set spots_limit = 8 + (select count(*) from public.memberships m where m.product_id = p.id and m.status in ('active','paused'))
where p.organization_id = '25c31fca-264f-4756-b804-817a3a1cbc50' and p.kind = 'membership' and p.family = 'obsessed';

-- ---------------------------------------------------------------- gifting season
create or replace function private.is_gift_season(p_day date)
returns boolean language sql immutable set search_path = ''
as $$
  select (extract(month from p_day) = 12 and extract(day from p_day) <= 24)
      or (extract(month from p_day) = 2 and extract(day from p_day) <= 14)
      or (extract(month from p_day) = 5 and p_day <= (
            -- Mother's Day: the second Sunday of May.
            make_date(extract(year from p_day)::int, 5, 1)
            + ((7 - extract(dow from make_date(extract(year from p_day)::int, 5, 1))::int) % 7) + 7))
$$;

-- ---------------------------------------------------------------- issue_product
create or replace function public.issue_product(p_organization_id uuid, p_profile_id uuid, p_product_id uuid,
  p_note text default null, p_source public.grant_source default null, p_override_eligibility boolean default false)
returns uuid
language plpgsql security definer set search_path = ''
as $function$
declare
  v_actor uuid;
  v_p public.products%rowtype; v_wallet uuid; v_grant uuid; v_m uuid; v_qty int;
  v_start timestamptz := now(); v_end timestamptz; v_has_history boolean;
begin
  if private.current_profile_id() is null then raise exception 'not_signed_in'; end if;
  v_actor := private.require_staff_actor(p_organization_id, array['owner_admin','front_desk']::public.org_role[]);
  select * into v_p from public.products where id = p_product_id and organization_id = p_organization_id;
  if not found then raise exception 'product_not_found'; end if;
  if not v_p.is_active and not private.profile_has_role(v_actor, p_organization_id, array['owner_admin']::public.org_role[]) then
    raise exception 'product_inactive';
  end if;
  if not exists (select 1 from public.org_members where organization_id = p_organization_id and profile_id = p_profile_id) then
    raise exception 'person_not_in_studio';
  end if;

  if v_p.eligibility <> 'anyone' and not p_override_eligibility then
    v_has_history := exists (select 1 from public.bookings where organization_id = p_organization_id and profile_id = p_profile_id and status = 'attended');
    if v_p.eligibility = 'new_clients' and (v_has_history or exists (
         select 1 from public.credit_grants g join public.wallet_members wm on wm.wallet_id = g.wallet_id
         where wm.profile_id = p_profile_id and g.organization_id = p_organization_id and g.source = 'intro')) then
      raise exception 'not_eligible';
    end if;
    if v_p.eligibility = 'returning_clients' and not v_has_history then raise exception 'not_eligible'; end if;
  end if;

  -- Limited memberships: no new ones once every spot is taken (an owner may override).
  if v_p.spots_limit is not null
     and (select count(*) from public.memberships m where m.product_id = v_p.id and m.status in ('active','paused')) >= v_p.spots_limit
     and not (p_override_eligibility and private.profile_has_role(v_actor, p_organization_id, array['owner_admin']::public.org_role[])) then
    raise exception 'sold_out';
  end if;

  if v_p.kind = 'gift_card' then raise exception 'not_supported_yet'; end if;

  if v_p.kind = 'membership' then
    v_end := v_start + make_interval(months => v_p.billing_interval_months);
    insert into public.memberships (organization_id, profile_id, product_id, status, started_at, current_period_start, current_period_end, commitment_ends_at)
    values (p_organization_id, p_profile_id, p_product_id, 'active', v_start, v_start, v_end,
            case when v_p.commitment_months > 0 then v_start + make_interval(months => v_p.commitment_months) end)
    returning id into v_m;
    if not v_p.is_unlimited and v_p.credits_per_cycle is not null then
      v_wallet := private.ensure_personal_wallet(p_organization_id, p_profile_id);
      insert into public.credit_grants (organization_id, wallet_id, source, product_id, membership_id, quantity,
                                        valid_from, expires_at, latest_class_start, note, created_by)
      values (p_organization_id, v_wallet, coalesce(p_source, 'membership_cycle'), p_product_id, v_m, v_p.credits_per_cycle,
              v_start, v_end, v_end + make_interval(days => v_p.days_bookable_past_renewal), p_note, v_actor)
      returning id into v_grant;
      insert into public.credit_ledger (organization_id, wallet_id, grant_id, entry_type, delta, actor_profile_id, reason)
      values (p_organization_id, v_wallet, v_grant, 'grant', v_p.credits_per_cycle, v_actor, 'membership cycle');
    end if;
    perform private.audit(p_organization_id, 'product.issue', 'membership', v_m, p_profile_id,
      jsonb_build_object('product_id', p_product_id, 'note', p_note));
    return v_m;
  end if;

  v_qty := v_p.credits_per_purchase;
  if v_qty is null then raise exception 'product_has_no_credits'; end if;
  v_qty := v_qty + coalesce(v_p.bonus_credits, 0);
  if v_p.kind = 'shareable_pack' then
    insert into public.wallets (organization_id, kind, owner_profile_id, product_id)
    values (p_organization_id, 'shared', p_profile_id, p_product_id) returning id into v_wallet;
    insert into public.wallet_members (wallet_id, profile_id, organization_id, added_by) values (v_wallet, p_profile_id, p_organization_id, v_actor);
  else
    v_wallet := private.ensure_personal_wallet(p_organization_id, p_profile_id);
  end if;

  if v_p.validity_starts = 'first_attended_class' then
    insert into public.credit_grants (organization_id, wallet_id, source, product_id, quantity, activates_on_first_attendance,
                                      validity, max_visits_per_day, note, created_by)
    values (p_organization_id, v_wallet, coalesce(p_source, case when v_p.kind = 'intro' then 'intro' else 'pack_purchase' end::public.grant_source),
            p_product_id, v_qty, true, v_p.validity, v_p.max_visits_per_day, p_note, v_actor)
    returning id into v_grant;
  else
    insert into public.credit_grants (organization_id, wallet_id, source, product_id, quantity, valid_from, expires_at,
                                      latest_class_start, max_visits_per_day, note, created_by)
    values (p_organization_id, v_wallet, coalesce(p_source, case when v_p.kind = 'intro' then 'intro' else 'pack_purchase' end::public.grant_source),
            p_product_id, v_qty, v_start, v_start + v_p.validity, v_start + v_p.validity, v_p.max_visits_per_day, p_note, v_actor)
    returning id into v_grant;
  end if;
  insert into public.credit_ledger (organization_id, wallet_id, grant_id, entry_type, delta, actor_profile_id, reason)
  values (p_organization_id, v_wallet, v_grant, 'grant', v_qty, v_actor, v_p.name);
  perform private.audit(p_organization_id, 'product.issue', 'credit_grant', v_grant, p_profile_id,
    jsonb_build_object('product_id', p_product_id, 'note', p_note, 'bonus_credits', v_p.bonus_credits));
  return v_grant;
end $function$;

-- ---------------------------------------------------------------- get_shop_products
drop function if exists public.get_shop_products(uuid);
create function public.get_shop_products(p_organization_id uuid)
returns table (
  product_id uuid, name text, variant_label text, kind text, family text, description text,
  price_cents integer, min_amount_cents integer, max_amount_cents integer, currency text,
  is_recurring boolean, commitment_months smallint, credits integer, is_unlimited boolean,
  price_per_class_cents integer, validity_label text, validity_starts text,
  max_visits_per_day smallint, share_limit smallint, guest_passes_per_cycle smallint,
  includes_free_special_events boolean, early_cancel_fee_per_month_cents integer,
  sort_order integer, is_my_plan boolean, can_purchase boolean, client_status text,
  bonus_credits integer, spots_left integer, suits_label text, is_popular boolean, is_featured boolean
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_profile uuid := private.current_profile_id();
  v_has_history boolean;
  v_had_intro boolean;
  v_today date := (now() at time zone 'America/Toronto')::date;
  v_popular uuid;
begin
  if v_profile is null then raise exception 'not_signed_in'; end if;

  v_has_history := exists (select 1 from public.bookings b
    where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'attended');
  v_had_intro := exists (select 1 from public.credit_grants g
    join public.wallet_members wm on wm.wallet_id = g.wallet_id
    where wm.profile_id = v_profile and g.organization_id = p_organization_id and g.source = 'intro');

  -- The membership most members actually hold, once at least five do.
  select m.product_id into v_popular
  from public.memberships m join public.products p on p.id = m.product_id
  where m.organization_id = p_organization_id and m.status in ('active','paused') and p.is_active
  group by m.product_id
  having count(*) >= 5
  order by count(*) desc
  limit 1;

  return query
  select p.id, p.name, p.variant_label, p.kind::text, p.family, p.description,
         p.price_cents, p.min_amount_cents, p.max_amount_cents, p.currency,
         p.is_recurring, p.commitment_months,
         coalesce(p.credits_per_cycle, p.credits_per_purchase),
         p.is_unlimited,
         case when p.price_cents is not null and coalesce(p.credits_per_cycle, p.credits_per_purchase, 0) > 0
              then round(p.price_cents::numeric
                         / (coalesce(p.credits_per_cycle, p.credits_per_purchase) + case when p.credits_per_cycle is null then p.bonus_credits else 0 end))::int end,
         case
           when p.validity is null then null
           when extract(month from p.validity) > 0 then
             extract(month from p.validity)::int || case when extract(month from p.validity) = 1 then ' month' else ' months' end
           when extract(day from p.validity) > 0 then
             extract(day from p.validity)::int || case when extract(day from p.validity) = 1 then ' day' else ' days' end
         end,
         p.validity_starts::text,
         p.max_visits_per_day, p.share_limit, p.guest_passes_per_cycle,
         p.includes_free_special_events, p.early_cancel_fee_per_month_cents,
         p.sort_order,
         exists (select 1 from public.memberships m
                 where m.profile_id = v_profile and m.product_id = p.id and m.status in ('active','paused')),
         p.stripe_price_id is not null,
         case when v_has_history then 'returning' else 'new' end,
         p.bonus_credits,
         case when p.spots_limit is null then null
              else greatest(0, p.spots_limit - (select count(*) from public.memberships m
                     where m.product_id = p.id and m.status in ('active','paused'))::int) end,
         case when p.kind <> 'membership' then null
              when p.is_unlimited then 'Most days of the week'
              when p.credits_per_cycle <= 5 then 'About once a week'
              when p.credits_per_cycle <= 10 then 'About twice a week'
              when p.credits_per_cycle <= 15 then 'About 3 times a week'
              else '4 or more times a week' end,
         coalesce(p.id = v_popular, false),
         p.kind = 'gift_card' and private.is_gift_season(v_today)
  from public.products p
  where p.organization_id = p_organization_id
    and p.is_active
    and (p.kind <> 'gift_card' or p.min_amount_cents is not null)
    and (p.price_cents is not null or p.kind = 'gift_card')
    and case p.eligibility::text
          when 'new_clients' then not v_has_history and not v_had_intro
          when 'returning_clients' then v_has_history
          else true
        end
  order by p.sort_order;
end $$;

revoke all on function public.get_shop_products(uuid) from public, anon;
grant execute on function public.get_shop_products(uuid) to authenticated;

-- ---------------------------------------------------------------- get_shop_insights
drop function if exists public.get_shop_insights(uuid);
create function public.get_shop_insights(p_organization_id uuid)
returns table (
  credits_available integer,
  has_unlimited boolean,
  current_product_id uuid,
  current_plan_name text,
  current_plan_credits integer,
  client_status text,
  lifetime_classes integer,
  classes_last_30_days integer,
  monthly_pace numeric,
  upcoming_booked integer,
  is_low_balance boolean,
  runs_out_around date,
  pack_rate_cents integer,
  recommendation text,            -- intro | after_intro | save_with_membership | upgrade | top_up | on_track | unlimited
  recommended_product_id uuid,
  monthly_cost_now_cents integer,
  monthly_savings_cents integer,
  top_up_product_id uuid,
  saved_so_far_cents integer,     -- on a plan: drop-in price of classes taken minus what the plan cost
  saved_since date,
  intro_classes_used integer,
  intro_credits_left integer,
  intro_expires_at timestamptz
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_profile uuid := private.current_profile_id();
  v_credits int := 0;
  v_unlimited boolean := false;
  v_has_history boolean;
  v_had_intro boolean;
  v_first timestamptz;
  v_recent int;
  v_last30 int;
  v_upcoming int;
  v_lifetime int;
  v_span numeric;
  v_pace numeric := 0;
  v_need int;
  v_cur_product uuid;
  v_cur_name text;
  v_cur_credits int;
  v_cur_price int;
  v_cur_commit smallint;
  v_cur_started timestamptz;
  v_rate int;
  v_dropin int;
  v_rec text;
  v_rec_product uuid;
  v_rec_price int;
  v_cost_now int;
  v_savings int;
  v_topup uuid;
  v_low boolean := false;
  v_runs_out date;
  v_saved int;
  v_periods int;
  v_taken int;
  v_intro_grant uuid;
  v_intro_qty int;
  v_intro_left int;
  v_intro_used int;
  v_intro_expires timestamptz;
begin
  if v_profile is null then raise exception 'not_signed_in'; end if;

  select c.credits_available, c.has_unlimited into v_credits, v_unlimited
  from public.get_my_credits(p_organization_id) c;
  v_credits := coalesce(v_credits, 0);
  v_unlimited := coalesce(v_unlimited, false);

  v_has_history := exists (select 1 from public.bookings b
    where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'attended');
  v_had_intro := exists (select 1 from public.credit_grants g
    join public.wallet_members wm on wm.wallet_id = g.wallet_id
    where wm.profile_id = v_profile and g.organization_id = p_organization_id and g.source = 'intro');

  select min(s.starts_at),
         count(*) filter (where s.starts_at >= now() - interval '60 days' and s.starts_at < now()),
         count(*) filter (where s.starts_at >= now() - interval '30 days' and s.starts_at < now()),
         count(*) filter (where s.starts_at >= now() and b.status = 'booked'),
         count(*) filter (where b.status = 'attended')
    into v_first, v_recent, v_last30, v_upcoming, v_lifetime
  from public.bookings b
  join public.class_sessions s on s.id = b.class_session_id
  where b.organization_id = p_organization_id and b.profile_id = v_profile
    and b.status in ('attended', 'booked');

  if v_first is not null and v_first < now() then
    v_span := greatest(1, least(2, extract(epoch from (now() - greatest(v_first, now() - interval '60 days'))) / 2592000.0));
    v_pace := round(v_recent / v_span, 1);
  end if;
  v_pace := greatest(v_pace, (select count(*) from public.bookings b
      join public.class_sessions s on s.id = b.class_session_id
      where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'booked'
        and s.starts_at >= now() and s.starts_at < now() + interval '30 days'));

  select p.id, p.name, p.credits_per_cycle, p.price_cents, p.commitment_months, m.started_at
    into v_cur_product, v_cur_name, v_cur_credits, v_cur_price, v_cur_commit, v_cur_started
  from public.memberships m join public.products p on p.id = m.product_id
  where m.organization_id = p_organization_id and m.profile_id = v_profile and m.status in ('active', 'paused')
  order by p.is_unlimited desc, m.current_period_end desc nulls last
  limit 1;

  select min(round(p.price_cents::numeric / p.credits_per_purchase))::int into v_rate
  from public.products p
  where p.organization_id = p_organization_id and p.is_active and p.kind = 'pack'
    and p.price_cents is not null and p.credits_per_purchase > 0;

  -- The single-class drop-in price, for "you've saved" on a plan.
  select min(p.price_cents) into v_dropin
  from public.products p
  where p.organization_id = p_organization_id and p.is_active and p.kind = 'pack'
    and p.price_cents is not null and p.credits_per_purchase = 1;
  v_dropin := coalesce(v_dropin, v_rate);

  v_need := greatest(1, ceil(v_pace)::int - v_credits);
  select p.id into v_topup
  from public.products p
  where p.organization_id = p_organization_id and p.is_active and p.kind = 'pack' and p.price_cents is not null
  order by (p.credits_per_purchase >= v_need) desc, p.credits_per_purchase asc
  limit 1;

  if not v_unlimited then
    v_low := v_credits <= greatest(1, ceil(v_pace / 4.0)::int);
    if v_pace > 0 then
      v_runs_out := ((now() at time zone 'America/Toronto') + make_interval(days => floor(v_credits / v_pace * 30)::int))::date;
    end if;
  end if;

  -- Saved so far on the current plan: what the classes taken would have cost at the drop-in
  -- price, minus the months paid for. Only shown when it's a real saving.
  if v_cur_product is not null and v_cur_price is not null and v_dropin is not null and v_cur_started is not null then
    select count(*) into v_taken
    from public.bookings b join public.class_sessions s on s.id = b.class_session_id
    where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'attended'
      and s.starts_at >= v_cur_started;
    v_periods := greatest(1, ceil(extract(epoch from (now() - v_cur_started)) / 2629800.0)::int);
    v_saved := v_taken * v_dropin - v_periods * v_cur_price;
    if v_saved <= 0 then v_saved := null; end if;
  end if;

  -- Intro progress: the member's most recent intro grant that still has classes and time.
  select g.id, g.quantity, g.expires_at into v_intro_grant, v_intro_qty, v_intro_expires
  from public.credit_grants g join public.wallet_members wm on wm.wallet_id = g.wallet_id
  where wm.profile_id = v_profile and g.organization_id = p_organization_id and g.source = 'intro'
    and (g.expires_at is null or g.expires_at > now())
  order by g.created_at desc limit 1;
  if v_intro_grant is not null then
    v_intro_left := private.grant_remaining(v_intro_grant);
    v_intro_used := greatest(0, v_intro_qty - v_intro_left);
    if v_intro_left <= 0 then
      v_intro_grant := null;
    end if;
  end if;

  if v_unlimited then
    v_rec := 'unlimited';
  elsif not v_has_history and not v_had_intro then
    v_rec := 'intro';
    select p.id into v_rec_product from public.products p
    where p.organization_id = p_organization_id and p.is_active and p.kind = 'intro' and p.eligibility = 'new_clients'
    order by p.sort_order limit 1;
  elsif v_intro_grant is not null and v_cur_product is null then
    -- On the intro: say nothing until it's mostly used or about to end, then suggest a plan.
    if v_intro_used >= 3 or v_intro_left <= 3 or (v_intro_expires is not null and v_intro_expires < now() + interval '5 days') then
      v_rec := 'after_intro';
      v_cost_now := round(greatest(v_pace, 4) * coalesce(v_rate, 0))::int;
      select p.id, p.price_cents into v_rec_product, v_rec_price
      from public.products p
      where p.organization_id = p_organization_id and p.is_active and p.kind = 'membership' and p.price_cents is not null
        and (p.spots_limit is null or p.spots_limit > (select count(*) from public.memberships m
             where m.product_id = p.id and m.status in ('active','paused')))
        and (p.is_unlimited or p.credits_per_cycle >= least(15, greatest(4, ceil(v_pace)::int)))
      order by p.price_cents asc limit 1;
      v_savings := greatest(0, v_cost_now - coalesce(v_rec_price, v_cost_now));
    else
      v_rec := 'on_track';
    end if;
  elsif v_cur_product is not null then
    if v_pace > coalesce(v_cur_credits, 0) then
      v_cost_now := v_cur_price + ceil(v_pace - v_cur_credits)::int * coalesce(v_rate, 0);
      select p.id, p.price_cents into v_rec_product, v_rec_price
      from public.products p
      where p.organization_id = p_organization_id and p.is_active and p.kind = 'membership' and p.price_cents is not null
        and p.id <> v_cur_product
        and (p.is_unlimited or p.credits_per_cycle >= ceil(v_pace))
        and (p.is_unlimited or p.commitment_months = coalesce(v_cur_commit, 0))
      order by p.price_cents asc limit 1;
      v_rec := 'upgrade';
      v_savings := greatest(0, v_cost_now - coalesce(v_rec_price, v_cost_now));
    else
      v_rec := case when v_low then 'top_up' else 'on_track' end;
    end if;
  else
    v_cost_now := round(v_pace * coalesce(v_rate, 0))::int;
    if v_pace >= 2 then
      select p.id, p.price_cents into v_rec_product, v_rec_price
      from public.products p
      where p.organization_id = p_organization_id and p.is_active and p.kind = 'membership' and p.price_cents is not null
        and (p.is_unlimited or p.credits_per_cycle >= ceil(v_pace))
      order by p.price_cents asc limit 1;
    end if;
    if v_rec_product is not null and v_rec_price < v_cost_now then
      v_rec := 'save_with_membership';
      v_savings := v_cost_now - v_rec_price;
    else
      v_rec_product := null;
      v_rec := 'top_up';
    end if;
  end if;

  return query select
    v_credits, v_unlimited, v_cur_product, v_cur_name, v_cur_credits,
    case when v_has_history then 'returning' else 'new' end,
    coalesce(v_lifetime, 0), coalesce(v_last30, 0), v_pace, coalesce(v_upcoming, 0),
    v_low, v_runs_out, v_rate, v_rec, v_rec_product, v_cost_now, v_savings,
    case when v_unlimited then null else v_topup end,
    v_saved, (v_cur_started at time zone 'America/Toronto')::date,
    case when v_intro_grant is not null then v_intro_used end,
    case when v_intro_grant is not null then v_intro_left end,
    case when v_intro_grant is not null then v_intro_expires end;
end $$;

revoke all on function public.get_shop_insights(uuid) from public, anon;
grant execute on function public.get_shop_insights(uuid) to authenticated;
