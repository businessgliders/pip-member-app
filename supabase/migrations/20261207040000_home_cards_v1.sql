-- Applied to pip-crm (ouckdjvsxozksskinkzf) on 2026-12-07 as migration home_cards_v1.
-- This copy is for the record; the live database is the source of truth.
--
-- Member app Home: "Studio news" row (events and announcements), scrolling sideways.
-- Same shape and rules as home_banners: members read live cards; admins manage them (CRM).
create table public.home_cards (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  location_id uuid references public.locations(id) on delete cascade,
  kind text not null default 'announcement' check (kind in ('event','announcement')),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  starts_at timestamptz,          -- show from (null = now)
  ends_at timestamptz,            -- hide after (null = never)
  event_at timestamptz,           -- for events: when it happens (shown on the card)
  image_path text,                -- public `banners` bucket
  fallback_asset text,            -- bundled app image name
  headline text not null,
  subtitle text,
  action_type text not null default 'none'
    check (action_type in ('classes','class_family','me','credits','url','none')),
  action_value text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table public.home_cards is
  'Member app Home "Studio news" cards (events and announcements). Members see live rows; admins manage them in the CRM. action_type as home_banners.';

create index home_cards_org_sort on public.home_cards (organization_id, sort_order);

create trigger home_cards_updated_at before update on public.home_cards
  for each row execute function private.set_updated_at();

alter table public.home_cards enable row level security;

create policy "members read live home cards" on public.home_cards
  for select to authenticated
  using (is_active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()));

create policy "admins manage home cards" on public.home_cards
  for all to authenticated
  using (private.is_admin(organization_id))
  with check (private.is_admin(organization_id));

revoke all on public.home_cards from anon;
grant select, insert, update, delete on public.home_cards to authenticated;

-- One live announcement that's true today, and one draft event showing the CRM team the format.
insert into public.home_cards (organization_id, location_id, kind, sort_order, is_active, headline, subtitle, fallback_asset, action_type)
values
  ('25c31fca-264f-4756-b804-817a3a1cbc50', '0cf87cd1-31fa-4a16-9ac8-f3df06ce4981', 'announcement', 0, true,
   'Your studio, in your pocket', 'Book your reformer, track credits and check in with your member card.', 'studio_brampton', 'classes'),
  ('25c31fca-264f-4756-b804-817a3a1cbc50', '0cf87cd1-31fa-4a16-9ac8-f3df06ce4981', 'event', 1, false,
   'Sample event (draft)', 'Edit or replace this in the CRM, then switch it on.', 'hero_4', 'none');
