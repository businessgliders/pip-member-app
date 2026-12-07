# Supabase Auth email templates (Pilates in Pink™)

Branded, code-only emails: no links, so nothing opens a browser or localhost. Paste each file into
Supabase → Authentication → Email Templates. `{{ .Token }}` is the 6-digit code.

| Supabase template | File | Subject |
|---|---|---|
| Confirm signup | confirm-signup.html | Your Pilates in Pink™ code: {{ .Token }} |
| Magic Link | magic-link.html | Your sign-in code: {{ .Token }} |
| Reset Password | reset-password.html | Reset your password: {{ .Token }} |
| Change Email Address | change-email.html | Confirm your new email: {{ .Token }} |
| Reauthentication | reauthentication.html | Your confirmation code: {{ .Token }} |

"Invite user" is left as Supabase's default (staff invites, CRM).

The sender name and address ("Pilates in Pink™ <hello@pilatesinpinkstudio.com>") need custom SMTP
(Resend) under Authentication → Emails → SMTP Settings. Its password is a secret: GS enters it there.
