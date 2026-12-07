-- Applied to pip-crm as migration get_shop_products_v1 (2026-12-07).
-- Member-facing shop list: active products this member may buy (new vs returning clients,
-- same rule as issue_product), with the per-class price worked out in the database.
create or replace function public.get_shop_products(p_organization_id uuid)
returns table (
  product_id uuid, name text, variant_label text, kind text, family text, description text,
  price_cents integer, min_amount_cents integer, max_amount_cents integer, currency text,
  is_recurring boolean, commitment_months smallint, credits integer, is_unlimited boolean,
  price_per_class_cents integer, validity_label text, validity_starts text,
  max_visits_per_day smallint, share_limit smallint, guest_passes_per_cycle smallint,
  includes_free_special_events boolean, early_cancel_fee_per_month_cents integer,
  sort_order integer, is_my_plan boolean, can_purchase boolean, client_status text
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_profile uuid := private.current_profile_id();
  v_has_history boolean;
  v_had_intro boolean;
begin
  if v_profile is null then raise exception 'not_signed_in'; end if;

  v_has_history := exists (select 1 from public.bookings b
    where b.organization_id = p_organization_id and b.profile_id = v_profile and b.status = 'attended');
  v_had_intro := exists (select 1 from public.credit_grants g
    join public.wallet_members wm on wm.wallet_id = g.wallet_id
    where wm.profile_id = v_profile and g.organization_id = p_organization_id and g.source = 'intro');

  return query
  select p.id, p.name, p.variant_label, p.kind::text, p.family, p.description,
         p.price_cents, p.min_amount_cents, p.max_amount_cents, p.currency,
         p.is_recurring, p.commitment_months,
         coalesce(p.credits_per_cycle, p.credits_per_purchase),
         p.is_unlimited,
         case when p.price_cents is not null and coalesce(p.credits_per_cycle, p.credits_per_purchase, 0) > 0
              then round(p.price_cents::numeric / coalesce(p.credits_per_cycle, p.credits_per_purchase))::int end,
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
         case when v_has_history then 'returning' else 'new' end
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
