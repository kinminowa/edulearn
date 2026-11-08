# EduLearn school administrator handover

This is a single-school Supabase deployment. The school’s first designated administrator is provisioned by a trusted operator; there is no public administrator registration or reusable administrator code. The operator uses the Supabase service-role credential only from a trusted local shell. The script never prints or stores the password or recovery token.

## Initial provisioning

The school supplies the administrator’s full name and the email inbox they control. Verify the recipient and spelling with the school through its normal trusted channel before running anything. Do not use a fictional account, a student account, or an email that the school has not authorized.

1. Apply the versioned migration `20261108000100_admin_onboarding.sql` to the connected Supabase project before running the command. It gives the operator functions `service_role` access only and records provisioning and email-request events without recording tokens or passwords.
2. In a trusted operator terminal, set `SUPABASE_PUBLISHABLE_KEY` from the local client configuration and `SUPABASE_SERVICE_ROLE_KEY` from the project’s protected credential store. For PowerShell, the publishable key can be loaded with `$env:SUPABASE_PUBLISHABLE_KEY = (Get-Content -Raw supabase/client.local.json | ConvertFrom-Json).SUPABASE_PUBLISHABLE_KEY`. Do not put the service key in command arguments, chat, source control, browser storage, or CI logs. The operator account must also be authorized to deploy Supabase migrations.
3. From the repository root, run:

   ```powershell
   node tools/admin/provision-first-admin.mjs --name "<school-approved name>" --email "<school-controlled email>"
   ```

   The command creates a new Auth account with a cryptographically random, undisclosed initial password, aligns the Auth administrator claim and active database profile, then asks Supabase Auth to send its normal recovery/password-setup email to that address. The link expires under the project’s Auth settings and is single-use. No class, teacher, roster, or student record is created.

For an existing account, the operator must independently verify its Auth user ID with the intended recipient and provide that exact ID. Only an active matching teacher or administrator account can be reused; student or unrelated accounts are rejected. Existing teacher role, name, and other profile data remain intact. A previous attempt that created the account but failed later is retried with:

```powershell
node tools/admin/provision-first-admin.mjs --name "<school-approved name>" --email "<school-controlled email>" --confirm-existing-user "<verified Auth user UUID>" --retry-invitation
```

The confirmation flag is not an access credential and does not by itself grant access. Repeated email delivery requires the explicit retry flag. Auth uniqueness prevents duplicate accounts. The audit table records provisioning and whether an invitation request succeeded; email delivery must still be confirmed in the recipient’s inbox.

## Administrator acceptance

The administrator opens the newest EduLearn password-setup email on any device and follows its link to the existing `/admin/` recovery route. A valid link opens the existing **Choose a new password** screen; the administrator chooses and confirms a password. Expired or already-used links show the existing recovery error; request a fresh email using the retry command above. After setting the password, the administrator signs in at the Admin portal and can begin creating teachers and classes. Normal portal actions continue to use server-side profile, Auth claim, RLS, and RPC checks.

An invitation does not create school records and does not bypass existing authorization. An active admin profile plus the Auth `app_metadata.role=admin` claim are both required for admin access. When an administrator invitation is accepted, the recovery link changes the password only; its email-bound Auth token does not promote whichever account happens to be signed into a browser.

## Resend, revoke, and recover

- **Resend:** confirm the same recipient and current Auth user ID, then use the explicit retry command. The newest recovery email should be used.
- **Revoke access before acceptance:** a current administrator can remove administrator access in Settings → Administrators. The role change is checked server-side; an old recovery link can set a password but cannot restore the admin claim/profile. For an account with a teacher role, removal preserves the teacher role. For a standalone administrator, existing role-management behavior deactivates the account.
- **Recover a lost or expired link:** resend as above. If the account/profile setup failed, the command reports the account ID and the retry path completes setup without creating a duplicate.
- **Email delivery trouble:** check Supabase Auth SMTP/email logs and configured redirect allowlists. The command records a failed request when Auth rejects it; it does not claim that an accepted Auth request reached the inbox. Avoid repeated retries until the SMTP issue is understood.
- **Operator credential exposure:** revoke/rotate the Supabase service-role credential using the project’s credential procedure, then update the trusted operator credential store. Never copy a key into this guide.

The current workflow is intentionally operator-mediated. The deployed admin portal does not offer public sign-up or an invitation-specific token revocation control. Existing administrator accounts and staff-management workflows are preserved.
