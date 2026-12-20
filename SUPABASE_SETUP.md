# TIMELESS PREP — connect the shared database

The website is currently a published front-end starter. Its current browser-only question bank is not shared between students. The SQL in `supabase/schema.sql` prepares the secure database tables and access rules for a shared version.

## Required from the site owner
1. The friend who owns TIMELESS PREP should create a Supabase project (the free tier is enough to begin testing).
2. In Supabase, open **SQL Editor**, paste and run all of `supabase/schema.sql`.
3. In Supabase Project Settings → API, copy the **Project URL** and the **publishable/anon public key**.
4. Send those two public configuration values so they can be connected to the website.

**Never share the Supabase service_role/secret key, database password, or account password.** The site must use only the publishable/anon key in browser code.

## Set up the first administrator
After the friend registers a normal account, run the admin promotion SQL shown at the bottom of `supabase/schema.sql`, replacing the sample email with the actual administrator email. Do not let students choose their own admin role.

## Before public launch
The front end still needs its sign-up/login screens and Supabase client integration wired to these tables and the secure grading flow. Test registration, login, admin-only question creation, student attempts, and result privacy before inviting real students. Payment is intentionally not enabled.
