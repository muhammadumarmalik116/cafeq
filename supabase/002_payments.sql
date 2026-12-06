-- CafeQ update 2: payments, fee challan, visitors (pay first), no-shows.
-- Run after schema.sql. Function bodies live in the database; this file records the rules.
alter table app_users add column if not exists roll_no text unique, add column if not exists phone text,
  add column if not exists kind text not null default 'student';   -- student | guest | staff
alter table orders add column if not exists pay_method text not null default 'cash',  -- cash | online
  add column if not exists pay_ref text,                            -- DEMO-xxxx (online), CASH or CHALLAN
  add column if not exists on_challan boolean not null default false,
  add column if not exists no_show boolean not null default false,
  add column if not exists customer_role text not null default 'student',
  add column if not exists customer_roll text;

-- Rules enforced inside the database functions:
-- place_order(token, items, note, pay)
--   * staff cannot order; max 2 open orders per person
--   * 2 or more no-shows in the last 7 days => must pay online
--   * pay='online' => order is created already paid with a payment reference
-- set_status(token, order, status)
--   * visitor (guest) orders cannot be started until paid (pay first)
--   * an order cannot be handed over until it is paid or charged to the fee challan
--   * cancelling a paid online order marks the payment for refund
-- settle(token, order, 'cash' | 'challan')  staff only; challan only for students with a roll number
-- mark_no_show(token, order)  staff only; unpaid student orders go on the fee challan
-- challan_report(token)       staff only; dues per roll number for the accounts office
-- me(token)                   returns challan_due and no_shows for the student's banner
