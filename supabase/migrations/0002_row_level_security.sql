-- ─────────────────────────────────────────────────────────────────────────
-- 0002_row_level_security.sql
-- Phase 1: lock every table down to members of the owning shop.
--
-- Pattern: a row is visible/writable if the requesting user has a row in
-- shop_staff for that row's shop_id. organizations/shop_staff themselves are
-- scoped by owner_user_id / user_id directly since they're one level up.
-- ─────────────────────────────────────────────────────────────────────────

alter table organizations enable row level security;
alter table shops enable row level security;
alter table shop_staff enable row level security;
alter table products enable row level security;
alter table product_units enable row level security;
alter table product_batches enable row level security;
alter table customers enable row level security;
alter table bills enable row level security;
alter table bill_items enable row level security;
alter table payments enable row level security;
alter table expenses enable row level security;
alter table license_activations enable row level security;

-- organizations: owner only, for now (no org-level staff sharing yet —
-- design doc §9 open question on multi-shop chains)
create policy "owner can access their organization"
on organizations for all
using (owner_user_id = auth.uid())
with check (owner_user_id = auth.uid());

-- shop_staff: a user can see their own memberships; an org owner can manage
-- staff for shops under their organization.
create policy "user can see own staff rows"
on shop_staff for select
using (user_id = auth.uid());

create policy "org owner manages staff for their shops"
on shop_staff for all
using (
  shop_id in (
    select s.id from shops s
    join organizations o on o.id = s.organization_id
    where o.owner_user_id = auth.uid()
  )
)
with check (
  shop_id in (
    select s.id from shops s
    join organizations o on o.id = s.organization_id
    where o.owner_user_id = auth.uid()
  )
);

-- shops: visible/writable to staff of that shop OR the owning org's owner
create policy "staff and owner can access their shop"
on shops for all
using (
  id in (select shop_id from shop_staff where user_id = auth.uid())
  or organization_id in (select id from organizations where owner_user_id = auth.uid())
)
with check (
  id in (select shop_id from shop_staff where user_id = auth.uid())
  or organization_id in (select id from organizations where owner_user_id = auth.uid())
);

-- Generic per-shop tables: staff of the shop can do everything.
-- (Role-based write restriction, e.g. billers can't delete products, is a
-- deliberate follow-up — see design doc §9 on staff accounts — not blocking
-- for Phase 1.)
do $$
declare
  t text;
begin
  foreach t in array array[
    'products', 'product_units', 'product_batches',
    'customers', 'bills', 'bill_items', 'payments', 'expenses'
  ]
  loop
    execute format(
      'create policy "shop staff can access %1$s" on %1$s for all
       using (shop_id in (select shop_id from shop_staff where user_id = auth.uid()))
       with check (shop_id in (select shop_id from shop_staff where user_id = auth.uid()))',
      t
    );
  end loop;
end $$;

-- bill_items and product_units/product_batches with only a parent id
-- (bill_id / product_id, no direct shop_id in every join path) still work
-- above since we added shop_id directly to those tables in 0001 for this
-- reason — avoids needing a join-based policy, which is slower and harder
-- to reason about at scale.

-- license_activations: staff of the shop can read (for their own records);
-- only the org owner can insert/update (issuing/recording an activation).
create policy "staff can read license activations for their shop"
on license_activations for select
using (
  shop_id in (select shop_id from shop_staff where user_id = auth.uid())
);

create policy "org owner manages license activations"
on license_activations for all
using (
  shop_id in (
    select s.id from shops s
    join organizations o on o.id = s.organization_id
    where o.owner_user_id = auth.uid()
  )
)
with check (
  shop_id in (
    select s.id from shops s
    join organizations o on o.id = s.organization_id
    where o.owner_user_id = auth.uid()
  )
);
