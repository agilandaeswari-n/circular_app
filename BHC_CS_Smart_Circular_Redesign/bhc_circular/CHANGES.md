# What changed in this version

## New
- Separate Student login and Staff / Admin login (each rejects the wrong account type).
- Show / hide password eye button on every password box.
- Admin screen "Users and roles" to approve staff and change roles.
- Change password option for students, faculty and admin.
- Staff can request access; the admin approves it.

## Logic problems fixed
- Anyone could log in through any login and one form served all roles.
- "Check your email" after sign-up was shown as an error; it is now a normal message and returns to log in.
- No form validation: empty name, bad email and short passwords are now caught before contacting the server.
- Login errors showed raw technical text; they are now plain messages.
- Editing a circular and pressing back still changed the circular on the list; editing now works on a copy.
- The gist stayed stale after the content was edited; generated gists are now rebuilt when the content changes (typed gists are kept).
- Expiry date before the circular date was accepted; it is now rejected.
- Links typed without http(s):// never opened; https:// is added automatically.
- Deleting a circular happened instantly with no confirmation or error handling.
- Home list order was random inside the same priority; now Urgent first, then newest first. History is newest first.
- Push listener was never cancelled, so toasts repeated after logging out and in again.
- Voice command with no speech jumped to the History tab.
- Auto classify ran on empty text.
- Students could read other classes' circulars through the API; the database now enforces class and department targeting.
- A missing key showed a blank or crashed screen; a clear "Setup needed" screen is shown instead.
- Saving an edited circular now says Updated instead of Published.

## Attachment gist and Tamil / English reading
- The gist and AI summary now read the attached file too (PDF, JPG/PNG, DOCX, XLSX) together with the typed content.
  Circular with only an attachment is allowed; the gist becomes its content. New button "Generate gist from content + attachment".
  Old .doc / .xls files cannot be read; the gist then uses the typed content only.
- Circular page now has a "Read aloud in" English / Tamil switch right above the Listen buttons.
- Tamil: text in the other language is translated first, then read with a real Tamil voice (chosen from the device voices).
  A clear message is shown if the device has no Tamil voice or the translation fails, instead of silently reading English.
- Long circulars are read in short pieces so they no longer stop half way; Play / Pause continue from the same piece.
- AI errors now show Gemini's real reason, and a busy / temporary error is retried once.

# UI redesign and fixes (this version)

## Fixes
- Attachment gist: the gist is now made from the attached file as soon as it is picked (and again on publish). When editing a circular the saved file is downloaded and read too.
  If the file cannot be read (for example old .doc / .xls), a message says so instead of silently using the typed text only.
- New "Listen attachment" and "Read attachment" buttons on the circular page: the file's text is read with AI and spoken in English or Tamil.
- Tamil voice: the app now waits for the browser/phone voice list, picks a real Tamil voice (ta-IN, or any Tamil voice), falls back correctly to an English voice,
  shows which voice is used, and shows a clear message when the device has no Tamil voice (use Microsoft Edge on a computer).

## New design
- Navy / royal blue / white theme, Inter font, rounded cards, soft shadows (lib/ui.dart).
- Split-screen login with Student / Staff switch (lib/screens/login.dart).
- Collapsible sidebar (drawer on phones), top bar with notifications and profile menu, same on student, faculty and admin (lib/shell.dart).
- Student dashboard: welcome, stat cards, important announcements, recent circulars, search and filters, View / Download / Acknowledge buttons.
- Faculty dashboard, Admin dashboard (users, activities, charts), Manage circulars table, Create circular with live preview, User management, Analytics and reports (copy CSV).
- Only the frontend changed. No database table, column, API call or environment variable was removed or renamed.
  Draft status is not shown because the database has no draft column: Published = active, Archived = expired / unpublished.

## Speed and language update
- "Read attachment", "Listen attachment" and "AI summary" now follow the language chosen under Listen (English or Tamil), in a single AI call.
- AI wait is capped at 45 seconds, and screens show what the AI is doing (for example "Reading the attachment and making the gist...").
- Speed tip: set the Netlify variable GEMINI_MODEL to gemini-2.5-flash-lite (the default "latest" model thinks first and is slow).

## Gist rules update
- The gist is made only from the short content the staff member typed. Attachments are never used for the gist.
- The gist is compulsory: publishing is blocked without one (it is made from the typed content when the box is empty).
- Attachment and link are optional.
- Circular page: "Listen gist" reads the stored gist in English or Tamil. "Listen full" and "Listen attachment" removed. "AI tools" is now "Tools", and "AI summary" is now "OG content" which shows the original gist exactly as given.

## Tamil voice fix
- In the browser, read-aloud now uses the Gemini voice (Tamil and English), so it no longer depends on a Tamil voice being installed on the computer. If the Gemini voice fails, the device voice is used and the reason is shown.
- New package: web (pubspec). Optional Netlify variable GEMINI_TTS_MODEL to force a text-to-speech model.

## Quota fix
- When the Gemini model in GEMINI_MODEL has no free quota left (error 429), the app now tries gemini-2.5-flash-lite and gemini-2.5-flash automatically.
- Translations are saved on the device, so listening again to the same gist in the same language makes no AI request.

## Courses, years and sections
- Department: Computer Science only. B.Sc: I Year B-H, II Year B-H, III Year B-G. M.Sc: I Year B-C, II Year B-C. Names are exact; nothing else was added.
- Student sign-up: Course, Year, Section drop-downs (one class only). Existing students with an old class see a "Choose class" prompt, and can change it later in Profile.
- Faculty / admin: sections are chosen in the Create circular page, grouped by course and year, with Select All, Deselect All and per-year buttons. At least one section is required.
- Circulars reach only the selected sections. IMPORTANT: run supabase/patch_classes_sections.sql once in the Supabase SQL Editor, and redeploy the notify function if you use push notifications.
- Stored as text in the existing columns (no column or table changed): class_name = one section, target_class = ALL or sections joined with ";".
