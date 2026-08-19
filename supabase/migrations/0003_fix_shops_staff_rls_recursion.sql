-- ─────────────────────────────────────────────────────────────────────────
-- 0003_fix_shops_staff_rls_recursion.sql
--
-- Found while testing Phase 2 live: creating a shop via AuthRepository.
-- ensureCloudShop() failed with a 500 from PostgREST, and the Postgres logs
-- showed "infinite recursion detected in policy for relation \"shops\"".
--
-- Root cause (from the original 0002_row_level_security.sql): shops' RLS
-- policy queried shop_staff to check membership, and shop_staff's RLS
-- policy queried shops (via a join, to check org ownership) to check its
-- own access. Each policy evaluation triggered the other table's RLS,
-- recursing until Postgres gave up.
--
-- Fix: two SECURITY DEFINER helper functions. They're owned by the
-- migration-applying role (postgres, which has BYPASSRLS), so their
-- internal queries against shop_staff/organizations skip RLS entirely -
-- breaking the cycle. Both policies now call these functions instead of
-- querying the other guarded table directly.
--
-- Verified live against project kjchhaefdnjfgfetyqxy: organizations, shops,
-- and shop_staff each got exactly one row after re-running shop setup.
-- ─────────────────────────────────────────────────────────────────────────

create or replace function public.my_owned_organization_ids()
returns setof uuid
language sql
security definer
stable
set search_path = public
as $$
  select id from organizations where owner_user_id = auth.uid();
$$;

create or replace function public.my_staff_shop_ids()
returns setof uuid
language sql
security definer
stable
set search_path = public
as $$
  select shop_id from shop_staff where user_id = auth.uid();
$$;

grant execute on function public.my_owned_organization_ids() to authenticated;
grant execute on function public.my_staff_shop_ids() to authenticated;

drop policy "staff and owner can access their shop" on shops;
create policy "staff and owner can access their shop"
on shops for all
using (
  id in (select my_staff_shop_ids())
  or organization_id in (select my_owned_organization_ids())
)
with check (
  id in (select my_staff_shop_ids())
  or organization_id in (select my_owned_organization_ids())
);

drop policy "org owner manages staff for their shops" on shop_staff;
create policy "org owner manages staff for their shops"
on shop_staff for all
using (
  shop_id in (
    select id from shops where organization_id in (select my_owned_organization_ids())
  )
)
with check (
  shop_id in (
    select id from shops where organization_id in (select my_owned_organization_ids())
  )
);
