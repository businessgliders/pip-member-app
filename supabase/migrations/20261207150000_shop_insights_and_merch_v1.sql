-- Applied to pip-crm as migration shop_insights_and_merch_v1 (2026-12-07).
--
-- 1. get_shop_insights: reads a member's own usage and suggests what to buy next
--    (intro, a quick top-up, a membership that would save money, or an upgrade).
--    All maths lives here; the app only displays the result.
-- 2. merch_products: the studio merch catalogue (moving off Bookee), read through
--    get_merch_products. Photos go in the public `merch` bucket (image_path); until
--    they are uploaded the app shows its bundled copy (fallback_asset).

-- ---------------------------------------------------------------- merch catalogue
create table if not exists public.merch_products (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  slug text not null,
  name text not null,
  category text not null default 'Accessories',
  tagline text,
  description text,
  price_cents integer not null check (price_cents >= 0),
  currency text not null default 'CAD',
  option_label text,                       -- "Size", "Colour"; null = no choice
  options text[] not null default '{}',    -- e.g. {S,M,L,XL,2XL}
  details jsonb not null default '[]',     -- [{label, value}]
  fabric text,
  care text,
  pickup_note text,
  image_path text,                         -- path in the public `merch` bucket
  fallback_asset text,                     -- app-bundled image name
  pair_with_slug text,
  is_preorder boolean not null default false,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  stripe_price_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, slug)
);

alter table public.merch_products enable row level security;
-- No direct table access: members read through get_merch_products; staff tools get RPCs later.
revoke all on public.merch_products from anon, authenticated;

insert into storage.buckets (id, name, public)
values ('merch', 'merch', true)
on conflict (id) do nothing;

insert into public.merch_products
  (organization_id, slug, name, category, tagline, description, price_cents, option_label, options,
   details, fabric, care, pickup_note, fallback_asset, pair_with_slug, sort_order)
select '25c31fca-264f-4756-b804-817a3a1cbc50'::uuid, v.* from (values
  ('hoodie', 'The Hoodie', 'Clothing',
   'Cocooned in brushed fleece, cut for the studio and the street.',
   'A heavyweight hoodie, brushed on the inside, softened by wear, marked with a signature puff print at the chest. Oversized without slouch.',
   5900, 'Size', array['S','M','L','XL','2XL'],
   '[{"label":"Weight","value":"460 gsm"},{"label":"Fit","value":"Relaxed"}]'::jsonb,
   '80% organic cotton, 20% recycled polyester. Brushed-back French terry.',
   'Machine wash cold, inside out. Tumble dry low. Do not iron print.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_hoodie', 'pants', 1),
  ('pants', 'The Pants', 'Clothing',
   'Heavyweight fleece pants, the counterpart to the hoodie.',
   'Cut from the same brushed heavyweight fleece as the hoodie. Wide-leg drape, drawcord waist, deep side pockets and a debossed wordmark at the hip.',
   4900, 'Size', array['S','M','L','XL','2XL'],
   '[{"label":"Weight","value":"460 gsm"},{"label":"Fit","value":"Wide leg"}]'::jsonb,
   '80% organic cotton, 20% recycled polyester. Brushed-back French terry.',
   'Machine wash cold, inside out. Tumble dry low.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_pants', 'hoodie', 2),
  ('tote', 'The Tote', 'Accessories',
   'Puffy quilted shell. Built for studio life.',
   'A quilted carryall in whisper-pink with a zip interior pocket and a matching pouch. It carries your mat, your day, and everything in between.',
   3900, null, array[]::text[],
   '[{"label":"Dimensions","value":"18 × 14 × 6 in"},{"label":"Includes","value":"Matching pouch"}]'::jsonb,
   'Recycled nylon quilted shell with satin lining.', 'Spot clean with a damp cloth.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_tote', null, 3),
  ('water-bottle', 'The MagSafe Water Bottle', 'Accessories',
   'Double-wall insulated. MagSafe compatible. Film the practice.',
   'A soft-touch stainless bottle with a MagSafe mount: hold your phone, hold your hydration. Twelve hours cold, six hours hot.',
   2400, null, array[]::text[],
   '[{"label":"Capacity","value":"20 oz"},{"label":"Mount","value":"MagSafe compatible"}]'::jsonb,
   '18/8 stainless steel with matte silicone finish.', 'Hand wash only.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_bottle', null, 4),
  ('ankle-weight', 'The Ankle Weights', 'Accessories',
   'Bangle-stack silhouette. Studio-ready.',
   'Sculpted to sit like a cuff and work like a weight. Vegan leather, velcro pull, debossed wordmark. Sold as a pair.',
   2900, 'Weight', array['2 lbs','4 lbs'],
   '[{"label":"Closure","value":"Wide velcro"},{"label":"Sold as","value":"Pair"}]'::jsonb,
   'Vegan leather shell, sand-filled interior.', 'Wipe clean with a soft cloth. Keep dry.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_ankle', null, 5),
  ('grip-socks', 'The Grip Socks', 'Accessories',
   'Embroidered monogram. Infinity grip sole.',
   'Ribbed cotton grip socks with an embroidered monogram at the ankle and an infinity grip pattern underfoot.',
   1900, null, array[]::text[],
   '[{"label":"Grip","value":"Infinity silicone"},{"label":"Size","value":"One size"}]'::jsonb,
   '78% cotton, 20% polyamide, 2% elastane. Silicone grip sole.', 'Machine wash cold. Air dry.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_socks', null, 6),
  ('hair-clip', 'The Hair Clip', 'Accessories',
   'Pearlescent finish. Softly monogrammed.',
   'A signature claw clip in pearled resin, softly monogrammed, arriving in a gift-ready sleeve.',
   900, null, array[]::text[],
   '[{"label":"Length","value":"4.2 in"},{"label":"Packaging","value":"Gift-ready"}]'::jsonb,
   'Cellulose acetate with pearlescent finish.', 'Wipe with a soft dry cloth.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_clip', null, 7),
  ('eye-patches', 'The Eye Patches', 'Accessories',
   'Hydrating eye patches. Pink or white.',
   'Hydrating eye patches with hyaluronic acid, collagen and caffeine. For your morning routine, after class, or a little extra self-love.',
   899, 'Colour', array['Pink','White'],
   '[{"label":"Infused with","value":"Hyaluronic acid, collagen, caffeine"},{"label":"Sold as","value":"1 pair"}]'::jsonb,
   'Hydrogel patches.', 'Apply to clean skin for 15 to 20 minutes. Single use.',
   'Pick up at the studio. We''ll let you know when it''s ready.', 'merch_eye', null, 8)
) as v(slug, name, category, tagline, description, price_cents, option_label, options, details,
       fabric, care, pickup_note, fallback_asset, pair_with_slug, sort_order)
on conflict (organization_id, slug) do nothing;

create or replace function public.get_merch_products(p_organization_id uuid)
returns table (
  merch_id uuid, slug text, name text, category text, tagline text, description text,
  price_cents integer, currency text, option_label text, options text[], details jsonb,
  fabric text, care text, pickup_note text, image_path text, fallback_asset text,
  pair_with_slug text, is_preorder boolean, can_purchase boolean
)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if private.current_profile_id() is null then raise exception 'not_signed_in'; end if;
  return query
  select m.id, m.slug, m.name, m.category, m.tagline, m.description, m.price_cents, m.currency,
         m.option_label, m.options, m.details, m.fabric, m.care, m.pickup_note, m.image_path,
         m.fallback_asset, m.pair_with_slug, m.is_preorder, m.stripe_price_id is not null
  from public.merch_products m
  where m.organization_id = p_organization_id and m.is_active
  order by m.sort_order, m.name;
end $$;

revoke all on function public.get_merch_products(uuid) from public, anon;
grant execute on function public.get_merch_products(uuid) to authenticated;

-- ---------------------------------------------------------------- shop insights
create or replace function public.get_shop_insights(p_organization_id uuid)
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
  recommendation text,            -- intro | save_with_membership | upgrade | top_up | on_track | unlimited
  recommended_product_id uuid,
  monthly_cost_now_cents integer, -- what their pace costs on packs (or plan + top-ups)
  monthly_savings_cents integer,
  top_up_product_id uuid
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
  v_rate int;
  v_rec text;
  v_rec_product uuid;
  v_rec_price int;
  v_cost_now int;
  v_savings int;
  v_topup uuid;
  v_low boolean := false;
  v_runs_out date;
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

  -- Usage: classes taken (or booked and already started) in the last 60 days, as a monthly pace.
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
    -- Months of history inside the 60-day window, at least one month.
    v_span := greatest(1, least(2, extract(epoch from (now() - greatest(v_first, now() - interval '60 days'))) / 2592000.0));
    v_pace := round(v_recent / v_span, 1);
  end if;
  -- Upcoming bookings in the next 30 days also say how often they mean to come.
  v_pace := greatest(v_pace, (select count(*) from public.bookings b
      join public.class_sessions s on s.id = b.class_session_id
      where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'booked'
        and s.starts_at >= now() and s.starts_at < now() + interval '30 days'));

  -- Current membership, if any.
  select p.id, p.name, p.credits_per_cycle, p.price_cents, p.commitment_months
    into v_cur_product, v_cur_name, v_cur_credits, v_cur_price, v_cur_commit
  from public.memberships m join public.products p on p.id = m.product_id
  where m.organization_id = p_organization_id and m.profile_id = v_profile and m.status in ('active', 'paused')
  order by p.is_unlimited desc, m.current_period_end desc nulls last
  limit 1;

  -- Best drop-in rate: the lowest per-class price among regular class packs.
  select min(round(p.price_cents::numeric / p.credits_per_purchase))::int into v_rate
  from public.products p
  where p.organization_id = p_organization_id and p.is_active and p.kind = 'pack'
    and p.price_cents is not null and p.credits_per_purchase > 0;

  -- Quick top-up: the smallest pack that covers what they still need this month (at least one class).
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

  if v_unlimited then
    v_rec := 'unlimited';
  elsif not v_has_history and not v_had_intro then
    v_rec := 'intro';
    select p.id into v_rec_product from public.products p
    where p.organization_id = p_organization_id and p.is_active and p.kind = 'intro' and p.eligibility = 'new_clients'
    order by p.sort_order limit 1;
  elsif v_cur_product is not null then
    -- On a value plan: suggest the next plan up when they regularly use more than it gives.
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
    -- Paying as they go: would a membership be cheaper at their pace?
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
    case when v_unlimited then null else v_topup end;
end $$;

revoke all on function public.get_shop_insights(uuid) from public, anon;
grant execute on function public.get_shop_insights(uuid) to authenticated;
