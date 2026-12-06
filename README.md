# CafeQ(cafeq.fervouritsolutions.com)

Long lines at the university cafeteria waste students' free time, and staff slow things down by typing every order by hand. CafeQ lets students sign up, order from their phone, and receive a token number with an automatic wait-time estimate. Staff see new orders instantly on a live queue and move them from preparing to ready. A counter board shows which tokens can be collected. The wait time is calculated from the orders already waiting, the number of cooks on shift, and how fast the kitchen has performed on its last 20 orders. Cafe owners would pay a monthly subscription because they serve more students faster and cut manual work.

Built on the day for Air Webathon '26.

## The founder answers

- **Customer:** campus cafes (and the students who queue at them) with a short, brutal lunch rush and one counter.
- **Problem:** students lose 10 to 20 minutes of a break standing in line, or walk away. Staff shout token numbers and lose track of orders.
- **Why pay:** fewer walk-aways means more sales in the same rush; the counter handles more orders per staff member. Monthly subscription per cafe.
- **Better than today:** paper slips and shouting can't tell a student when food will be ready. CafeQ can, and its estimate corrects itself from how fast the kitchen actually is.

## What it does

| Screen | Who | What |
| --- | --- | --- |
| `index.html` | everyone | Sign up / log in (student or staff with a staff code), one-click demo accounts |
| `order.html` | students | Live menu, tray, place order, token with live countdown, queue position, buzz + chime when ready, cancel while still waiting |
| `staff.html` | counter staff | Three-lane live queue (New, Preparing, Ready), paid toggle, "Make now" batched prep list, sold-out switches, cooks on shift, pause orders, live stats and wait-time insight |
| `board.html` | TV at the counter | Big "ready" tokens, tokens being made, QR code to order |

Everything is live: an order placed on a phone appears on the staff screen and the TV board within a second, and every status change updates the student's phone.

## The smart part: self-correcting wait times

1. Each order gets a prep time: the slowest item sets the pace, and every other unit adds a third of its own time (things cook in parallel).
2. A student's ready time = all the work in front of them, divided by the cooks on shift.
3. CafeQ compares its promises with reality over the last 20 orders (`speed_factor`). If the kitchen runs 20% slower than planned, every estimate is stretched by 20%, so students are not promised times the kitchen can't hit.
4. Times are recalculated for the whole queue every time anything changes: a new order, a status change, or a change in cooks.

All of this lives in the database (`supabase/schema.sql`, functions `place_order`, `recompute_etas`, `speed_factor`).

## Tech

- Plain HTML, CSS and JavaScript modules, no build step.
- Supabase: Postgres database, realtime change feed, and database functions (RPC).
- Logins: our own accounts table with bcrypt password hashes (`pgcrypto`) and session tokens. Every write goes through a database function that checks the token and role. The browser can read the menu and today's queue, never passwords or sessions, and cannot write tables directly (row level security).
- Hosted on Netlify.

## Demo accounts

- Student: `student@cafeq.app` / `student123`
- Staff: `staff@cafeq.app` / `cafe123`
- Staff code for new staff sign-ups: `CAFE2026`

## Run locally

Serve the folder with any static server, for example `npx serve .`, and open `http://localhost:3000`.
