-- CafeQ database: tables, security rules and the functions the app calls.
-- Run once in the Supabase SQL editor of a new project.
create extension if not exists pgcrypto with schema extensions;

create table public.app_users (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  email text not null unique,
  pass_hash text not null,                 -- bcrypt hash, never the password
  role text not null check (role in ('student','staff')),
  created_at timestamptz not null default now()
);
create table public.sessions (
  token uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.app_users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.menu_items (
  id serial primary key,
  name text not null,
  category text not null,
  price int not null,
  prep_min numeric not null,               -- minutes to make one
  icon text not null default 'cup',
  available boolean not null default true,
  sort int not null default 0
);
create table public.settings (
  id int primary key default 1 check (id = 1),
  cooks int not null default 2 check (cooks between 1 and 6),
  open boolean not null default true
);
insert into public.settings default values;

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  token_no int not null,                   -- daily token number starting at 101
  user_id uuid not null references public.app_users(id),
  customer_name text not null,
  items jsonb not null,
  total int not null,
  note text,
  prep_min numeric not null,               -- work this order adds to the kitchen
  status text not null default 'placed' check (status in ('placed','preparing','ready','collected','cancelled')),
  paid boolean not null default false,
  est_ready_at timestamptz,                -- live estimate, recalculated as the queue moves
  first_est_min numeric,                   -- what we promised at order time (used to learn)
  created_at timestamptz not null default now(),
  started_at timestamptz,
  ready_at timestamptz,
  collected_at timestamptz
);
create index on public.orders (created_at);

-- Row level security: the browser (anon key) may only READ the menu, settings and today's orders.
-- Users and sessions have no policy at all, so they are unreadable from the browser.
alter table public.app_users enable row level security;
alter table public.sessions enable row level security;
alter table public.menu_items enable row level security;
alter table public.settings enable row level security;
alter table public.orders enable row level security;
create policy "menu readable" on public.menu_items for select using (true);
create policy "settings readable" on public.settings for select using (true);
create policy "today's orders readable" on public.orders for select using (created_at > now() - interval '24 hours');

-- Live updates: push every change on these tables to connected screens.
alter publication supabase_realtime add table public.orders, public.menu_items, public.settings;

create or replace function public._user_from(p_token uuid) returns public.app_users
language sql security definer set search_path = public stable as $$
  select u.* from sessions s join app_users u on u.id = s.user_id where s.token = p_token
$$;

-- Learned speed: actual time to ready vs what we promised, over the last 20 finished orders.
-- 1.2 means the kitchen is 20% slower than planned, so every estimate is stretched by 20%.
create or replace function public.speed_factor() returns numeric
language sql security definer set search_path = public stable as $$
  select round(least(1.8, greatest(0.6, coalesce(
    avg(extract(epoch from (ready_at - created_at))/60.0 / nullif(first_est_min,0)), 1.0))), 2)
  from (select * from orders where ready_at is not null and first_est_min > 0
        order by ready_at desc limit 20) t
$$;

-- Walk the queue in order; each order is ready when all the work up to and including it is done,
-- shared across the cooks on shift, scaled by the learned speed, plus one minute to hand over.
create or replace function public.recompute_etas() returns void
language plpgsql security definer set search_path = public as $$
declare r record; cum numeric := 0; c int; f numeric;
begin
  select cooks into c from settings where id = 1;
  f := speed_factor();
  for r in select * from orders where status in ('placed','preparing') order by (status='preparing') desc, created_at loop
    if r.status = 'preparing' then
      cum := cum + greatest(r.prep_min - extract(epoch from (now()-r.started_at))/60.0, 0.5);
    else
      cum := cum + r.prep_min;
    end if;
    update orders set est_ready_at = now() + make_interval(secs => round((cum / c) * f * 60 + 60)) where id = r.id;
  end loop;
end $$;

create or replace function public.signup(p_name text, p_email text, p_password text, p_role text default 'student', p_staff_code text default null)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare u app_users; t uuid;
begin
  if length(coalesce(trim(p_name),'')) < 2 then raise exception 'Please enter your name'; end if;
  if p_email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Please enter a valid email'; end if;
  if length(coalesce(p_password,'')) < 6 then raise exception 'Password needs at least 6 characters'; end if;
  if p_role = 'staff' and coalesce(p_staff_code,'') <> 'CAFE2026' then raise exception 'Wrong staff code'; end if;
  if exists (select 1 from app_users where email = lower(trim(p_email))) then raise exception 'That email already has an account. Log in instead.'; end if;
  insert into app_users(name,email,pass_hash,role)
  values (trim(p_name), lower(trim(p_email)), crypt(p_password, gen_salt('bf')), case when p_role='staff' then 'staff' else 'student' end)
  returning * into u;
  insert into sessions(user_id) values (u.id) returning token into t;
  return json_build_object('token',t,'name',u.name,'role',u.role,'id',u.id);
end $$;

create or replace function public.login(p_email text, p_password text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare u app_users; t uuid;
begin
  select * into u from app_users where email = lower(trim(p_email));
  if u.id is null or u.pass_hash <> crypt(p_password, u.pass_hash) then raise exception 'Email or password is wrong'; end if;
  insert into sessions(user_id) values (u.id) returning token into t;
  return json_build_object('token',t,'name',u.name,'role',u.role,'id',u.id);
end $$;

create or replace function public.logout(p_token uuid) returns void
language sql security definer set search_path = public as $$ delete from sessions where token = p_token $$;

create or replace function public.me(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare u app_users;
begin
  u := _user_from(p_token);
  if u.id is null then return null; end if;
  return json_build_object('name',u.name,'role',u.role,'id',u.id);
end $$;

create or replace function public.place_order(p_token uuid, p_items jsonb, p_note text default null)
returns json language plpgsql security definer set search_path = public as $$
declare u app_users; it jsonb; m menu_items; q int; lines jsonb := '[]'; tot int := 0; maxp numeric := 0; extra numeric := 0; tok int; o orders;
begin
  u := _user_from(p_token);
  if u.id is null then raise exception 'Please log in again'; end if;
  if not (select open from settings where id=1) then raise exception 'The cafe is not taking orders right now'; end if;
  if u.role='student' and (select count(*) from orders where user_id=u.id and status in ('placed','preparing')) >= 2 then
     raise exception 'You already have 2 orders in the queue'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your tray is empty'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := least(greatest((it->>'qty')::int,0),10);
    continue when q = 0;
    select * into m from menu_items where id = (it->>'id')::int;
    if m.id is null then raise exception 'An item is no longer on the menu'; end if;
    if not m.available then raise exception '% just sold out', m.name; end if;
    lines := lines || jsonb_build_object('id',m.id,'name',m.name,'qty',q,'price',m.price,'icon',m.icon);
    tot := tot + q*m.price;               -- prices come from the database, never the browser
    maxp := greatest(maxp, m.prep_min);
    extra := extra + q*m.prep_min;
  end loop;
  if jsonb_array_length(lines) = 0 then raise exception 'Your tray is empty'; end if;
  -- slowest item sets the pace; every other unit adds a third of its time (things cook in parallel)
  extra := maxp + (extra - maxp)/3.0;
  select coalesce(max(token_no),100)+1 into tok from orders where (created_at at time zone 'Asia/Karachi')::date = (now() at time zone 'Asia/Karachi')::date;
  insert into orders(token_no,user_id,customer_name,items,total,note,prep_min)
  values (tok,u.id,split_part(u.name,' ',1),lines,tot,nullif(trim(left(coalesce(p_note,''),140)),''),round(extra,1))
  returning * into o;
  perform recompute_etas();
  select * into o from orders where id=o.id;
  update orders set first_est_min = extract(epoch from (o.est_ready_at - o.created_at))/60.0 where id=o.id;
  return row_to_json(o);
end $$;

create or replace function public.set_status(p_token uuid, p_order uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare u app_users; o orders;
begin
  u := _user_from(p_token);
  if u.id is null then raise exception 'Please log in again'; end if;
  select * into o from orders where id = p_order;
  if o.id is null then raise exception 'Order not found'; end if;
  if u.role <> 'staff' then  -- students may only cancel their own order before it is started
    if o.user_id <> u.id or p_status <> 'cancelled' or o.status <> 'placed' then raise exception 'Only staff can do that'; end if;
  end if;
  update orders set status = p_status,
    started_at = case when p_status='preparing' then coalesce(started_at, now()) else started_at end,
    ready_at = case when p_status='ready' then now() when p_status in ('placed','preparing') then null else ready_at end,
    collected_at = case when p_status='collected' then now() else collected_at end,
    paid = case when p_status='collected' then true else paid end
  where id = p_order;
  perform recompute_etas();
end $$;

create or replace function public.set_paid(p_token uuid, p_order uuid, p_paid boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if (_user_from(p_token)).role is distinct from 'staff' then raise exception 'Only staff can do that'; end if;
  update orders set paid = p_paid where id = p_order;
end $$;

create or replace function public.set_item_available(p_token uuid, p_item int, p_available boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if (_user_from(p_token)).role is distinct from 'staff' then raise exception 'Only staff can do that'; end if;
  update menu_items set available = p_available where id = p_item;
end $$;

create or replace function public.set_cooks(p_token uuid, p_cooks int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if (_user_from(p_token)).role is distinct from 'staff' then raise exception 'Only staff can do that'; end if;
  update settings set cooks = least(greatest(p_cooks,1),6) where id = 1;
  perform recompute_etas();
end $$;

create or replace function public.set_open(p_token uuid, p_open boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if (_user_from(p_token)).role is distinct from 'staff' then raise exception 'Only staff can do that'; end if;
  update settings set open = p_open where id = 1;
end $$;

revoke all on function public._user_from(uuid) from public, anon, authenticated;
revoke all on function public.recompute_etas() from public, anon, authenticated;

insert into menu_items(name,category,price,prep_min,icon,sort) values
('Doodh patti chai','Drinks',80,2,'cup',1),
('Kashmiri chai','Drinks',150,3,'cup',2),
('Cold coffee','Drinks',250,3,'glass',3),
('Fresh lime soda','Drinks',150,2,'glass',4),
('Mineral water','Drinks',60,0.5,'bottle',5),
('Aloo samosa','Snacks',60,1,'samosa',10),
('Masala fries','Snacks',200,5,'fries',11),
('Chicken roll paratha','Mains',300,6,'roll',20),
('Zinger burger','Mains',450,8,'burger',21),
('Club sandwich','Mains',350,5,'sandwich',22),
('Chicken biryani','Mains',350,2,'bowl',23),
('Chicken shawarma','Mains',250,4,'roll',24);

-- demo accounts
select signup('Counter Staff','staff@cafeq.app','cafe123','staff','CAFE2026');
select signup('Ayesha Khan','student@cafeq.app','student123','student');
