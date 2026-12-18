# BHC CS Smart Circular

Flutter + Supabase app with voice, AI gist and optional push notifications.
Two separate logins: **Student**, and **Staff / Admin**.

## First-time setup
1. Supabase: create a project. New project: run `supabase/schema.sql` in the SQL Editor.
   Project that already ran the older schema: run `supabase/patch_existing_database.sql` instead (once).
2. **Create the admin first.** Authentication > Users > Add user: `keerthikagovindarajan6@gmail.com` with your password,
   tick "Auto Confirm User". That email is made admin automatically. Do this before anyone else can register that address.
3. Authentication > Sign In / Providers > Email: keep "Confirm email" ON once SMTP works (turn off only while testing).
4. Keys: put the Supabase URL, publishable/anon key and Gemini key in the `defaultValue` strings of `lib/config/secrets.dart`.
5. `flutter create . --platforms=android --org in.edu.bhc`, then `flutter pub get`, then `flutter run`.

## Who can log in where
| Login | Who | Can register? |
|---|---|---|
| Student | students | yes, picks their class |
| Staff / Admin | faculty and admin | "Request access" only; the admin approves |

Each login rejects the wrong kind of account with a clear message.
**Approving staff:** a teacher sends a request from the Staff / Admin login. The admin opens the dashboard,
taps the people icon (Users and roles), and changes that person from Student to Faculty. They can then log in.
An admin cannot change their own role, so there is always an admin.

## Web version on Netlify
Same code runs in Chrome/Edge (push notifications are Android-only).

**A. Netlify builds it:** push this folder to GitHub, Netlify > Add new site > Import from Git (settings come from `netlify.toml`),
then add environment variables `SUPABASE_URL`, `SUPABASE_KEY`, `GEMINI_API_KEY`. First build takes 5 to 10 minutes.

**B. Drag and drop:** `flutter create . --platforms=web`, `flutter build web --release`, then drag `build/web` into Netlify.

Supabase > Authentication > URL Configuration: set Site URL to your Netlify address.
Redeploy the push function after changes: `supabase functions deploy notify`.

## Push notifications (optional, Android)
Fill the four `firebase...` values in `secrets.dart` and set the `FCM_SERVICE_ACCOUNT` secret for the `notify` function.
Leave them as they are to run without push.
