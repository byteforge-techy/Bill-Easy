-- ─────────────────────────────────────────────────────────────────────────
-- 0001_init_schema.sql
-- Phase 1: Supabase foundation.
--
-- Mirrors the real local SQLite schema (lib/core/database/db_helper.dart,
-- v2) plus multi-tenant structure (organizations/shops) and the new
-- multi-vertical columns that don't exist locally yet (custom_attributes,
-- product_units, product_batches — see design doc §4).
--
-- Every table carries a `local_<x>_id integer` column. This is the join key
-- back to the SQLite autoincrement id on each device during the Phase 3/4
-- sync work — it has no meaning once a shop is fully cloud-synced, but is
-- required to map existing local rows to their new uuid on first sync.
-- ─────────────────────────────────────────────────────────────────────────

create extension if not exists "pgcrypto";

-- ── Core tenancy ────────────────────────────────────────────────────────

create table organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_user_id uuid references auth.users(id) not null,
  created_at timestamptz not null default now()
);

create table shops (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  local_shop_id integer,
  name text not null,
  gstin text,
  address text,
  mobile text,
  logo_path text,
  shop_type text not null default 'kirana'
    check (shop_type in ('kirana','mobile','electronics','medical','general')),
  settings jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table shop_staff (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'owner' check (role in ('owner','manager','biller')),
  created_at timestamptz not null default now(),
  unique (shop_id, user_id)
);

-- ── Catalog ─────────────────────────────────────────────────────────────

create table products (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  local_product_id integer,
  name text not null,
  hsn_code text,
  category text,
  unit text not null default 'piece',
  selling_price numeric(12,2) not null,
  purchase_price numeric(12,2),
  mrp numeric(12,2),
  gst_rate numeric(5,2) not null default 0,
  stock numeric(12,3) not null default 0,
  low_stock_alert numeric(12,3) not null default 5,
  barcode text,
  is_active boolean not null default true,
  custom_attributes jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_products_shop on products(shop_id);
create index idx_products_barcode on products(shop_id, barcode);

-- NEW — no local equivalent yet. IMEI/serial-per-unit tracking for
-- Mobile/Electronics verticals (design doc §4).
create table product_units (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references products(id) on delete cascade,
  shop_id uuid not null references shops(id) on delete cascade,
  identifier text not null,
  identifier_type text not null default 'imei'
    check (identifier_type in ('imei','serial','other')),
  status text not null default 'in_stock'
    check (status in ('in_stock','sold','returned','damaged')),
  warranty_months integer,
  sold_in_bill_id uuid,
  created_at timestamptz not null default now(),
  unique (shop_id, identifier)
);

-- NEW — no local equivalent yet. Batch/expiry tracking for Medical (design
-- doc §5.1).
create table product_batches (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references products(id) on delete cascade,
  shop_id uuid not null references shops(id) on delete cascade,
  batch_no text not null,
  expiry_date date,
  qty numeric(12,3) not null default 0,
  created_at timestamptz not null default now()
);

create index idx_batches_expiry on product_batches(shop_id, expiry_date);

-- ── Customers / udhaar ─────────────────────────────────────────────────

create table customers (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  local_customer_id integer,
  name text not null,
  mobile text,
  address text,
  gstin text,
  total_due numeric(12,2) not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_customers_shop on customers(shop_id);

-- ── Billing ─────────────────────────────────────────────────────────────

create table bills (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  local_bill_id integer,
  bill_number text not null,
  customer_id uuid references customers(id),
  customer_name text,
  subtotal numeric(12,2) not null,
  total_gst numeric(12,2) not null default 0,
  discount numeric(12,2) not null default 0,
  total_amount numeric(12,2) not null,
  payment_mode text not null default 'cash',
  amount_paid numeric(12,2) not null default 0,
  amount_due numeric(12,2) not null default 0,
  status text not null default 'paid',
  notes text,
  created_at timestamptz not null default now(),
  unique (shop_id, bill_number)
);

create index idx_bills_shop on bills(shop_id);
create index idx_bills_customer on bills(customer_id);

create table bill_items (
  id uuid primary key default gen_random_uuid(),
  bill_id uuid not null references bills(id) on delete cascade,
  shop_id uuid references shops(id) on delete cascade,
  product_id uuid references products(id),
  product_unit_id uuid references product_units(id),
  batch_id uuid references product_batches(id),
  product_name text not null,
  hsn_code text,
  quantity numeric(12,3) not null,
  unit text,
  selling_price numeric(12,2) not null,
  gst_rate numeric(5,2) not null default 0,
  gst_amount numeric(12,2) not null default 0,
  total numeric(12,2) not null
);

create index idx_bill_items_bill on bill_items(bill_id);
create index idx_bill_items_shop on bill_items(shop_id);

create table payments (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  customer_id uuid not null references customers(id),
  bill_id uuid references bills(id),
  amount numeric(12,2) not null,
  type text not null check (type in ('credit','payment')),
  notes text,
  created_at timestamptz not null default now()
);

create index idx_payments_customer on payments(customer_id);

create table expenses (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references shops(id) on delete cascade,
  category text not null,
  amount numeric(12,2) not null,
  notes text,
  created_at timestamptz not null default now()
);

create index idx_expenses_shop on expenses(shop_id);

-- ── Licensing (reporting mirror only — see design doc §1.3) ────────────
-- The app's own offline signature-verified activation remains the source
-- of truth for canCreateBill. This table exists only so activations are
-- visible for support/bookkeeping on your side.

create table license_activations (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid references shops(id),
  install_id text not null,
  plan text,
  paid_until date,
  activated_at timestamptz not null default now()
);
