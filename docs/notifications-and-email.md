# Student notifications and email (build 34)

Students get an alert in the EduLearn app when a teacher:

- publishes a **quiz**, **activity** or **game** assigned to them;
- sends them a **reminder**.

They also get an alert when published work is **due within 24 hours** and they haven't turned it in yet.

In-app alerts appear under the bell on the Classroom screen. Tapping one marks it read and opens the item. In-app alerts don't need email. Email is a second channel used only when the school's student email pattern is set.

## How it works

| Piece | Where |
| --- | --- |
| Alerts (`public.student_notifications`) | Created by database triggers when work is published or a reminder is sent. Unique per student and event (`dedupe_key`), so retries and repeated saves never duplicate them. |
| Due-soon alerts | `private.queue_due_reminders()`, run by pg_cron every 15 minutes (`edulearn-due-reminders`). One alert per student per due time. Moving the due date counts as a new deadline. |
| Email outbox (`private.notification_emails`) | One row per alert, filled when `school_settings.student_email_template` is set. Rows are claimed before sending and finished afterwards. Failed sends retry with back-off, up to 5 attempts. |
| Sender | Edge Function `notify-email` (Gmail SMTP over TLS, port 465). pg_cron runs `private.dispatch_notification_emails()` every minute (`edulearn-notify-email`), which calls the function through pg_net only when mail is waiting. |
| Student email address | `school_settings.student_email_template`, for example `{student_number}@school.edu.ph`. Admin portal → Settings → Student email alerts. Student numbers are lower-cased. Leave it empty to turn email off. |

## One-time setup per environment (operator)

1. Gmail SMTP for the school sender account (2-Step Verification on, then create an *App password*):

   ```
   supabase secrets set EDULEARN_SMTP_USER=<sender@gmail.com> EDULEARN_SMTP_PASS=<16-character app password> --project-ref <ref>
   ```

   Optional: `EDULEARN_SMTP_FROM="EduLearn <sender@gmail.com>"`. `EDULEARN_SMTP_HOST` defaults to `smtp.gmail.com`.

2. Connect the scheduler to the function. This generates a random dispatch secret, stores it as the `EDULEARN_DISPATCH_SECRET` Edge secret, and saves it with the function URL in `private.notification_dispatch`. Run it from a machine where the Supabase CLI is linked to the project:

   ```
   node tools/ops/wire-notify-dispatch.mjs <linked-workdir> <path-to-supabase-cli.js>
   ```

3. Set the student email pattern in the admin portal (Settings → Student email alerts).

If step 1 or 2 is missing, nothing is lost. Alerts still appear in the app, and emails wait in the outbox until the sender is configured.

## Limits and privacy

- Emails contain the student's name, class, subject, item title and due time. They contain no links that sign anyone in.
- Class comments (#6) are readable only by the class's students, its teacher and admins. Posting is limited to 10 per minute per person.
- Gmail sending limits apply (about 500 messages a day on a personal account, 2,000 on Google Workspace). At 480 students, one quiz for all classes sends about 480 emails, so a Google Workspace sender is recommended.
