# NAND KISHOR MANDAL LOYADHAM — 100% Free Supabase Setup Guide

No credit card is required. Everything runs on **Supabase Free Plan** (PostgreSQL + Auth + Storage + Edge Functions) and **Google Drive** for backups.

## Step 1: Create Your Free Supabase Project
1. Go to https://supabase.com and sign in (using GitHub or the official Mandal Google Account).
2. Click **New project** -> name it **`NAND KISHOR MANDAL LOYADHAM`** -> choose region **Mumbai (`ap-south-1`)** -> set a strong Database Password -> **Create new project**.

## Step 2: Run the Database Schema & Security Policies
1. In your Supabase Dashboard, open **SQL Editor** -> **New query**.
2. Copy the entire contents of `supabase/schema.sql`, paste it into the SQL Editor, and click **Run**.
   This creates all tables, atomic `member_number` sequence (`1, 2, 3...`), duplicate attendance protection, Row-Level Security (RLS), RPC functions, and the `member-photos` Storage bucket.

## Step 3: Deploy the Edge Function (`admin-users`)
1. Install Supabase CLI (or use `npx supabase`):
   ```powershell
   npx supabase login
   npx supabase link --project-ref YOUR_PROJECT_ID
   npx supabase functions deploy admin-users --no-verify-jwt
   ```
   *(Note: Inside `admin-users/index.ts`, JWT authentication & `main_admin`/`co_admin` role checks are enforced on every request.)*

## Step 4: Connect the Flutter App
1. In Supabase Dashboard -> **Project Settings -> API**, copy:
   - **Project URL** (`https://xxxxx.supabase.co`)
   - **anon public** key
2. Paste them into `lib/core/config/supabase_config.dart` (or pass via `--dart-define`).
3. Run:
   ```powershell
   flutter pub get
   flutter gen-l10n
   flutter test
   ```

## Step 5: Seed the Initial Main Admin Account
1. In Supabase Dashboard -> **Authentication -> Users -> Add user -> Create new user**, enter your Main Admin email & strong password.
2. Copy the user's **UID** (`id`), then run this in **SQL Editor**:
   ```sql
   insert into public.users (id, role, name, mobile_number, email, status)
   values (
     'PASTE-USER-UID-HERE',
     'main_admin',
     'Main Admin',
     '9999999999',
     'your-admin-email@example.com',
     'active'
   );
   ```

## Step 6: Run the App
```powershell
flutter run
```
