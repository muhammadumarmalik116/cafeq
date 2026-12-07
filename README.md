<p align="center">
  <img src="img/logo.png" alt="CafeQ logo" width="120">
</p>

<h1 align="center">CafeQ</h1>

<p align="center">
  <strong>Order between classes, not in the line.</strong><br>
  A live queue and pre-order system for a university cafe: students order from their phone, get a token and an honest wait time, and staff run the rush from one screen.
</p>

<p align="center">
  <a href="https://muhammadumarmalik116.github.io/cafeq/"><strong>Live site</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#run-it-yourself">Run it yourself</a> ·
  <a href="#roadmap">Roadmap</a>
</p>

<p align="center">
  <img src="docs/screens/demo.gif" alt="A student places an order on a phone; it appears on the staff queue, moves to ready, and shows on the pickup board" width="800">
</p>

Built in one day for **Air Webathon '26** (6 December 2026).

---

## The problem

At 12:30 a campus cafe has one counter and forty students. People lose half their break standing in line, and some give up and walk away. That is lost time for students and lost sales for the cafe. Staff shout token numbers, slips get lost, and nobody can tell a student when their food will actually be ready.

CafeQ moves the line onto the phone. Students order between classes, get a token and a wait time that corrects itself, and walk up when the food is ready. Staff see every order the moment it is placed and work through it in a simple lane view.

## Features

### For students and visitors
- **Six outlets, each with its own menu and its own kitchen queue:** Munchies, Sip and Spice, Slow Pour, Mugs and Muffins, AU Deli and Donuts. Each outlet shows its live queue length before you order.
- **Token and live wait time.** After ordering you get a big token with a countdown, how many orders are ahead of you, and a progress bar that moves from placed to preparing to ready. The phone buzzes and chimes when it's ready.
- **Pickup slots.** Pre-order for a time after class. The kitchen only counts the order toward its load when it's due.
- **University-email sign-up.** Students sign up with a `@students.au.edu.pk` address (typing just a roll number fills in the domain) and then log in with their roll number. Staff sign up with a `@au.edu.pk` address and a staff code. Visitors from outside sign up with a phone number.
- **Pay how you like.** Cash on pickup or online at checkout. Visitors always pay first, because they can't use the fee challan.
- **My dues.** Students see anything they owe and can clear it online.

### For staff
- **Live queue** in three lanes: New, Preparing, Ready. New orders chime in within about two seconds.
- **"Make now" prep list** that adds up every waiting order, so the cook makes five chai in one go instead of one at a time.
- **Sold-out switches.** Turn an item off and every student's menu shows it as sold out straight away.
- **Cooks on shift per outlet**, and a **pause new orders** button for when the kitchen is overwhelmed.
- **Settling payment at the counter:** Cash received or Fee challan. A no-show after 30 minutes puts an unpaid student order on their fee challan.
- **Dues and fee challan** with a **monthly CSV export** by roll number for the accounts office.
- **Menu editor** to add items and change prices per outlet.

### For the owner
- **Insights dashboard:** revenue, orders, average order, average order-to-ready time, share paid online, missed pickups, busiest hours and best sellers, for today, 7 days or 30 days.
- **Rush forecast** for the next four hours per outlet, built from the last four weeks of orders and boosted when a class break ends, with a pre-cook list of the likely best sellers.

### Pickup board
- A TV screen for the counter with big "ready, come collect" tokens, the tokens being made, and a QR code to start ordering.

## Screenshots

| Student phone and staff queue | Pickup board | Owner insights and rush forecast |
| --- | --- | --- |
| ![Student token and staff live queue](docs/screens/order-and-queue.jpg) | ![Pickup board on the counter TV](docs/screens/pickup-board.jpg) | ![Owner insights with rush forecast](docs/screens/owner-insights.jpg) |

Screenshots are from a recording with sample data.

## How it works

```
Student / visitor phone ─┐                          ┌─ Staff laptop (staff.html)
       (order.html)      ├──►  Supabase Postgres  ◄──┼─ Owner (insights.html, menu.html)
                         │   tables + functions     └─ Counter TV (board.html)
                         └─── realtime changes pushed back to every screen
```

- **No backend server of its own.** The pages are plain HTML, CSS and JavaScript modules. All the rules live in Postgres functions on Supabase, and every screen subscribes to Supabase realtime, so a change on one screen shows up on the others within about two seconds (with a short polling backup).
- **Every write is a database function.** The browser holds only the public anon key. Row level security lets it read the menu, settings and today's queue, and nothing else. Placing an order, changing a status, marking something sold out or settling a payment all go through functions such as `place_order`, `set_status` and `settle`, which check the session token and the user's role first.
- **Prices come from the database, never from the phone.** `place_order` looks up every price itself, checks stock, the one-outlet-per-order rule, the pickup slot, a limit of two open orders per person and a missed-pickup rule, then assigns a daily token number.
- **Own login.** Accounts are in an `app_users` table with bcrypt password hashes (`pgcrypto`). Logging in creates a session token that expires after 30 days.

### Self-correcting wait times

1. **An order's prep time:** the slowest item sets the pace, and every other item adds a third of its own time, because things cook in parallel.
2. **Your ready time:** all the work ahead of you in that outlet's queue, divided by that outlet's cooks, plus a minute to hand over.
3. **Learning from reality:** `speed_factor` compares what CafeQ promised with when food was actually ready over the last 20 orders. If the kitchen is running 20% slow, every estimate stretches by 20% and the staff screen says so.
4. **Always current:** `recompute_etas` recalculates the whole queue whenever anything changes: a new order, a status change, or a change in cooks.

## Tech stack

| Part | What's used |
| --- | --- |
| Frontend | Plain HTML, CSS and JavaScript modules. No framework, no build step. |
| Data and logic | Supabase: Postgres, row level security, PL/pgSQL functions called over RPC |
| Live updates | Supabase realtime |
| Auth | Custom accounts with bcrypt (`pgcrypto`) and session tokens |
| Hosting | GitHub Pages |

### Project layout

| File | What it is |
| --- | --- |
| `index.html` | Landing page with log in and sign-up for students, visitors and staff |
| `order.html` | Student and visitor screen: outlets, menu, tray, pickup slot, payment, token, dues |
| `staff.html` | Counter screen: lanes, payments, no-shows, stock, prep list, cooks, challan and export |
| `insights.html` | Owner dashboard and rush forecast |
| `menu.html` | Menu editor |
| `board.html` | Pickup board for the counter TV |
| `js/core.js` | Shared code: Supabase client, session, helpers, outlet list |
| `css/app.css` | Shared styles in the logo's forest green, brass and cream |
| `supabase/` | SQL for the database schema and functions |

## Run it yourself

1. Create a free project at [supabase.com](https://supabase.com).
2. In the SQL editor, run `supabase/schema.sql` and then `supabase/002_payments.sql`.
3. In `js/core.js`, set `SUPABASE_URL` and `SUPABASE_KEY` to your project's URL and anon key.
4. Serve the folder with any static server, for example `npx serve .`, and open the address it prints.
5. To host it, push to GitHub and turn on GitHub Pages for the `main` branch.

> **Note:** some features added later on build day (outlets, pickup slots, dues, the monthly export, the menu editor and the forecast) were applied straight to the hosted database. The SQL files in `supabase/` don't yet include all of those changes, so a fresh setup from them gives you the core queue only. Exporting the full schema into the repo is the first item on the roadmap.

## Honest limits

- **Payments are in test mode.** Online payment is a sandbox checkout and no real money moves.
- **No email verification codes yet.** Sign-up checks the email domain, but doesn't send a code to prove you own the address. Roll numbers aren't checked against university records.
- **No SMS or WhatsApp alerts yet.** "Your order is ready" is a phone buzz, a chime and a browser notification.
- **The fee challan is a list for the accounts office** (CSV). It isn't connected to the university's billing system.
- **The forecast's class break times are placeholders** until they are taken from the real timetable.
- **The pickup board's QR code** uses a free external service, so it can be blank on restricted Wi-Fi.
- **The live database was reset after the event,** so the site starts empty and there are no shared demo accounts.

## Roadmap

1. Commit the full database schema so the repo sets up every feature from scratch.
2. Real payments through JazzCash or Easypaisa.
3. Email verification codes, then university single sign-on.
4. SMS or WhatsApp "your order is ready" alerts.
5. Automatic monthly export of dues into the university's fee system.
6. A smarter forecast driven by the real class timetable, with pre-cooking for the rush.

## Recognition

Our team, **Errors 404**, received a **Certificate of Participation** for the Webathon at Air Hackathon, Air Nexus 2026, Air University.

<p align="center">
  <img src="docs/certificate-of-participation.jpg" alt="Certificate of Participation awarded to team Errors 404 for the Webathon at Air Hackathon, Air Nexus 2026, Air University" width="640">
</p>

## Team

Built for Air Webathon '26 by team **Errors 404**: **Muhammad Umar Malik**, **Amina Zulfiqar**, **Farzeen Mumtaz** and **Daniya Abbasi**. Muhammad Umar Malik presented the live demo. The app was built with an AI coding assistant, with the team deciding what to build and how it should work.

## Business model

Campus cafes pay a monthly subscription per outlet. Students use it free. The cafe serves more orders in the same rush with the same staff and loses fewer walk-aways.

---

Built for Air Webathon '26.
