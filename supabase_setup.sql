-- NexORA Dropshipping starter schema for Supabase (run in SQL Editor)
create extension if not exists pgcrypto;
create table if not exists public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text, username text unique, email text, phone text,
 role text not null default 'reseller' check(role in ('reseller','admin')),
 status text not null default 'pending' check(status in ('pending','approved','rejected','suspended')),
 created_at timestamptz not null default now()
);
create table if not exists public.categories(id uuid primary key default gen_random_uuid(),name text unique not null,created_at timestamptz default now());
create table if not exists public.products(
 id uuid primary key default gen_random_uuid(),name text not null,description text,category text,
 cost numeric(12,2) not null default 0,suggested_price numeric(12,2) not null default 0,
 profit numeric(12,2) not null default 0,delivery_fee numeric(12,2) default 450,
 stock integer default 0,image_url text,available boolean default true,featured boolean default false,
 created_at timestamptz default now()
);
create table if not exists public.orders(
 id uuid primary key default gen_random_uuid(),order_number text generated always as ('NX-'||upper(substr(id::text,1,8))) stored,
 reseller_id uuid references profiles(id),product_id uuid references products(id),product_name text,
 quantity integer not null default 1,customer_name text,customer_phone text,alt_phone text,address text,
 district text,city text,postal_code text,product_cost numeric(12,2),selling_price numeric(12,2),
 delivery_fee numeric(12,2),customer_total numeric(12,2),profit numeric(12,2),notes text,payment_method text,
 status text not null default 'Pending Confirmation',created_at timestamptz default now()
);
create table if not exists public.payout_requests(
 id uuid primary key default gen_random_uuid(),reseller_id uuid references profiles(id),bank_name text,branch text,
 account_name text,account_number text,amount numeric(12,2),status text default 'Pending',
 payment_reference text,payment_notes text,created_at timestamptz default now()
);
create table if not exists public.notifications(
 id uuid primary key default gen_random_uuid(),user_id uuid references profiles(id),title text,message text,
 created_at timestamptz default now()
);
create table if not exists public.support_tickets(
 id uuid primary key default gen_random_uuid(),user_id uuid references profiles(id),subject text,category text,
 message text,status text default 'Open',created_at timestamptz default now()
);
-- Create profile automatically for new Auth users.
create or replace function public.new_profile() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,full_name,username,email,phone)
 values(new.id,new.raw_user_meta_data->>'full_name',new.raw_user_meta_data->>'username',new.email,new.raw_user_meta_data->>'phone');
 return new;
end; $$;
drop trigger if exists auth_user_profile on auth.users;
create trigger auth_user_profile after insert on auth.users for each row execute procedure public.new_profile();
-- Admin helper: set your admin profile role/status manually in SQL editor after signup.
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role='admin');
$$;
alter table profiles enable row level security;
alter table categories enable row level security;
alter table products enable row level security;
alter table orders enable row level security;
alter table payout_requests enable row level security;
alter table notifications enable row level security;
alter table support_tickets enable row level security;
-- Profile policies
create policy "profile self or admin read" on profiles for select using(id=auth.uid() or is_admin());
create policy "profile self update" on profiles for update using(id=auth.uid()) with check(id=auth.uid());
create policy "admin profile manage" on profiles for all using(is_admin()) with check(is_admin());
-- Public-ish catalog for approved users; demo storefront catalog is visible.
create policy "products read" on products for select using(available=true or is_admin());
create policy "admin products manage" on products for all using(is_admin()) with check(is_admin());
create policy "categories read" on categories for select using(true);
create policy "admin categories manage" on categories for all using(is_admin()) with check(is_admin());
-- Order access
create policy "orders reseller read own admin read" on orders for select using(reseller_id=auth.uid() or is_admin());
create policy "reseller insert own orders" on orders for insert with check(reseller_id=auth.uid() and exists(select 1 from profiles where id=auth.uid() and status='approved' and role='reseller'));
create policy "admin orders update" on orders for update using(is_admin()) with check(is_admin());
-- Payouts
create policy "payout own or admin read" on payout_requests for select using(reseller_id=auth.uid() or is_admin());
create policy "payout own insert" on payout_requests for insert with check(reseller_id=auth.uid());
create policy "admin payout manage" on payout_requests for update using(is_admin()) with check(is_admin());
-- notifications
create policy "notifications own read" on notifications for select using(user_id=auth.uid() or is_admin());
create policy "admin notifications manage" on notifications for all using(is_admin()) with check(is_admin());
-- tickets
create policy "ticket own or admin read" on support_tickets for select using(user_id=auth.uid() or is_admin());
create policy "ticket own insert" on support_tickets for insert with check(user_id=auth.uid());
create policy "admin ticket manage" on support_tickets for update using(is_admin()) with check(is_admin());
-- Seed categories/products
insert into categories(name) values('Electronics'),('Accessories'),('Home & Living') on conflict(name) do nothing;
insert into products(name,description,category,cost,suggested_price,profit,delivery_fee,stock,image_url,available,featured)
values
('Wireless Headphones','Wireless audio headphones for everyday use.','Electronics',2000,2700,700,450,20,'https://placehold.co/600x400?text=Headphones',true,true),
('Smart Watch','Smart watch with daily activity features.','Electronics',1800,2500,700,450,15,'https://placehold.co/600x400?text=Smart+Watch',true,true),
('Portable Speaker','Compact portable speaker.','Electronics',1500,2200,700,25,'https://placehold.co/600x400?text=Speaker',true,true)
on conflict do nothing;
-- After signing up, promote YOUR account using the SQL editor (replace email):
-- update public.profiles set role='admin',status='approved' where email='YOUR_ADMIN_EMAIL';
