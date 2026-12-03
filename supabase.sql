-- ============================================================================
-- ALEEVA — Supabase schema
-- Run this whole file once in the Supabase Dashboard: SQL Editor -> New query
-- -> paste -> Run. It is idempotent: safe to re-run (CREATE ... IF NOT EXISTS).
--
-- Tables: products, orders, customers, coupons, settings.
-- Row Level Security is enabled with permissive policies for the anon key:
--   * anyone may READ products / settings / coupons (the storefront needs this)
--   * anyone may INSERT orders / customers (checkout needs this)
--   * anyone may UPDATE products (stock decrement at checkout) and coupons
--     (uses increment at checkout)
-- NOTE: this is the permissive v1 policy set the storefront needs to work with
-- the anon key only. There is NO auth in this version, so the admin panel is
-- protected only by its own password gate (set on first open, plus a security
-- question) — it is NOT backed by Supabase Auth. Before opening the store to
-- real traffic, lock admin writes down with Supabase Auth (e.g. an
-- authenticated-only policy on UPDATE/DELETE) and move the admin gate behind
-- a real login. Do NOT invent auth here.
-- ============================================================================

-- Products ------------------------------------------------------------------
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  image_url text,
  price numeric not null check (price > 0),
  discount_price numeric check (discount_price is null or discount_price > 0),
  category text not null,
  animal text not null default 'all',
  stock int not null default 0 check (stock >= 0),
  description text default '',
  tag text,
  created_at timestamptz not null default now()
);
create index if not exists products_category_idx on public.products (category);
create index if not exists products_created_at_idx on public.products (created_at);

-- Orders --------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  phone text not null,
  address text not null,
  items jsonb not null default '[]'::jsonb,
  coupon_code text,
  discount numeric not null default 0,
  subtotal numeric not null default 0,
  shipping numeric not null default 0,
  total numeric not null default 0,
  status text not null default 'new'
    check (status in ('new', 'confirmed', 'preparing', 'delivered', 'cancelled')),
  created_at timestamptz not null default now()
);
create index if not exists orders_created_at_idx on public.orders (created_at desc);
create index if not exists orders_phone_idx on public.orders (phone);
create index if not exists orders_status_idx on public.orders (status);

-- Customers -----------------------------------------------------------------
create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text not null unique,
  address text default '',
  created_at timestamptz not null default now()
);
create index if not exists customers_phone_idx on public.customers (phone);

-- Coupons -------------------------------------------------------------------
create table if not exists public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  percent numeric not null check (percent > 0 and percent <= 100),
  expires_at date,
  max_uses int check (max_uses is null or max_uses > 0),
  uses int not null default 0 check (uses >= 0),
  created_at timestamptz not null default now()
);
create index if not exists coupons_code_idx on public.coupons (code);

-- Settings (single row, id = 1) ---------------------------------------------
create table if not exists public.settings (
  id int primary key,
  whatsapp text default '',
  instapay text default '',
  delivery_fee numeric not null default 60,
  free_shipping_threshold numeric not null default 1000,
  banner text default '',
  about text default '',
  instagram text default 'https://www.instagram.com/aleeva.pets',
  facebook text default 'https://www.facebook.com/share/1Qf3E2RncS/',
  faq jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

-- Admin credentials (persisted login): SHA-256 hashes only, never plain text.
-- Added by the 2026-12-03 fix: the admin password / security question set on
-- first open are saved here (settings id=1) so login survives page reloads.
alter table public.settings add column if not exists admin_password_hash text;
alter table public.settings add column if not exists admin_security_question text;
alter table public.settings add column if not exists admin_security_answer_hash text;

insert into public.settings
  (id, whatsapp, instapay, delivery_fee, free_shipping_threshold, banner, about, instagram, facebook, faq)
values
  (1, '', '', 60, 1000, '', '', 'https://www.instagram.com/aleeva.pets', 'https://www.facebook.com/share/1Qf3E2RncS/', '[]'::jsonb)
on conflict (id) do nothing;

-- Row Level Security ---------------------------------------------------------
alter table public.products  enable row level security;
alter table public.orders    enable row level security;
alter table public.customers enable row level security;
alter table public.coupons   enable row level security;
alter table public.settings  enable row level security;

-- Public storefront reads
drop policy if exists "products read public" on public.products;
create policy "products read public" on public.products
  for select using (true);

drop policy if exists "settings read public" on public.settings;
create policy "settings read public" on public.settings
  for select using (true);

drop policy if exists "coupons read public" on public.coupons;
create policy "coupons read public" on public.coupons
  for select using (true);

-- Checkout writes (anon): new orders + upserted customers
drop policy if exists "orders insert public" on public.orders;
create policy "orders insert public" on public.orders
  for insert with check (true);

drop policy if exists "customers insert public" on public.customers;
create policy "customers insert public" on public.customers
  for insert with check (true);

drop policy if exists "customers update public" on public.customers;
create policy "customers update public" on public.customers
  for update using (true) with check (true);

-- Admin writes via the anon key (v1 permissive — see header note: lock this
-- down with Supabase Auth before real traffic)
drop policy if exists "products write public" on public.products;
create policy "products write public" on public.products
  for all using (true) with check (true);

drop policy if exists "orders write public" on public.orders;
create policy "orders write public" on public.orders
  for update using (true) with check (true);

drop policy if exists "coupons write public" on public.coupons;
create policy "coupons write public" on public.coupons
  for all using (true) with check (true);

drop policy if exists "orders delete public" on public.orders;
create policy "orders delete public" on public.orders
  for delete using (true);

drop policy if exists "customers delete public" on public.customers;
create policy "customers delete public" on public.customers
  for delete using (true);

drop policy if exists "settings write public" on public.settings;
create policy "settings write public" on public.settings
  for all using (true) with check (true);

-- Product image Storage -----------------------------------------------------
-- Public bucket "product-images": the site tries to upload product photos
-- here first (Supabase Storage) and falls back to a downscaled data URL in
-- the product row if the bucket does not exist yet. Run this section once
-- (it is idempotent) to enable real Storage uploads.
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do nothing;

drop policy if exists "product images public read" on storage.objects;
create policy "product images public read" on storage.objects
  for select using (bucket_id = 'product-images');

drop policy if exists "product images anon upload" on storage.objects;
create policy "product images anon upload" on storage.objects
  for insert with check (bucket_id = 'product-images');

drop policy if exists "product images anon update" on storage.objects;
create policy "product images anon update" on storage.objects
  for update using (bucket_id = 'product-images') with check (bucket_id = 'product-images');

drop policy if exists "product images anon delete" on storage.objects;
create policy "product images anon delete" on storage.objects
  for delete using (bucket_id = 'product-images');
