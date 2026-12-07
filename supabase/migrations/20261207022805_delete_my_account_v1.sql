-- Applied to pip-crm (ouckdjvsxozksskinkzf) on 2026-12-07 as migration delete_my_account_v1.
-- This copy is for the record; the live database is the source of truth.
--
-- Member self-service account deletion (App Store requirement).
-- Anonymises the caller's profile and ends their future activity. Booking, ledger and
-- audit history stay (linked to the anonymised profile). The `delete-account` Edge
-- Function calls this with the member's JWT, then removes the avatar file and the auth user.
create or replace function public.delete_my_account()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_org uuid;
  v_bookings int; v_waitlist int; v_memberships int;
begin
  if v_uid is null then raise exception 'not_signed_in'; end if;

  select * into v_profile from public.profiles where user_id = v_uid for update;
  if not found then return; end if;  -- nothing to anonymise; the auth user can still be removed

  -- Staff accounts are removed by an owner in the CRM, not from the member app.
  if exists (select 1 from public.org_members m
             where m.profile_id = v_profile.id and m.is_active and m.role <> 'client') then
    raise exception 'staff_account';
  end if;

  -- Free the reformers for upcoming classes (no fee: the account is closing).
  update public.bookings b
     set status = 'cancelled', cancelled_at = now(), cancelled_by_profile_id = v_profile.id
    from public.class_sessions s
   where b.class_session_id = s.id and b.profile_id = v_profile.id
     and b.status = 'booked' and s.starts_at > now();
  get diagnostics v_bookings = row_count;

  update public.waitlist_entries
     set status = 'removed', updated_at = now()
   where profile_id = v_profile.id and status in ('waiting','offered');
  get diagnostics v_waitlist = row_count;

  update public.memberships
     set status = 'cancelled', cancelled_at = now(), updated_at = now()
   where profile_id = v_profile.id and status in ('active','paused');
  get diagnostics v_memberships = row_count;

  -- Personal details go; staff notes and tags about the person go too.
  update public.client_notes set deleted_at = now(), updated_at = now()
   where profile_id = v_profile.id and deleted_at is null;
  delete from public.member_tags where profile_id = v_profile.id;
  update public.org_members set is_active = false where profile_id = v_profile.id;

  update public.profiles
     set first_name = 'Deleted', last_name = 'member', email = null, phone = null,
         birthday = null, photo_url = null,
         email_marketing_consent = false, sms_marketing_consent = false,
         updated_at = now()
   where id = v_profile.id;

  for v_org in select distinct m.organization_id from public.org_members m where m.profile_id = v_profile.id loop
    perform private.audit(v_org, 'member.account_deleted', 'profile', v_profile.id, v_profile.id,
      jsonb_build_object('bookings_cancelled', v_bookings, 'waitlist_removed', v_waitlist,
                         'memberships_cancelled', v_memberships, 'source', 'member_app'));
  end loop;
end $$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
comment on function public.delete_my_account() is
  'Member app: anonymise the caller''s profile and cancel future bookings, waitlist and memberships. Called by the delete-account Edge Function before it deletes the auth user.';
