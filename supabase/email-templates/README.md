# Supabase email templates

These are ready-to-paste HTML templates for Supabase Auth plus branded transactional email examples for a Supabase Edge Function or your email provider. Supabase does not import template files from a repository automatically: open **Supabase Dashboard → Authentication → Email Templates**, select a template, and paste the corresponding HTML.

## Supabase Auth templates

| Dashboard template | File | Supabase variables |
| --- | --- | --- |
| Confirm signup | `auth/confirm-signup.html` | `{{ .ConfirmationURL }}`, `{{ .SiteURL }}` |
| Invite user | `auth/invite-user.html` | `{{ .ConfirmationURL }}`, `{{ .SiteURL }}` |
| Magic link | `auth/magic-link.html` | `{{ .ConfirmationURL }}`, `{{ .SiteURL }}` |
| Change email address | `auth/change-email.html` | `{{ .ConfirmationURL }}`, `{{ .Email }}`, `{{ .NewEmail }}` |
| Reset password | `auth/reset-password.html` | `{{ .ConfirmationURL }}`, `{{ .SiteURL }}` |
| Reauthentication | `auth/reauthentication.html` | `{{ .Token }}`, `{{ .SiteURL }}` |

Use the subject lines in `subjects.txt` as a starting point. Configure the matching redirect URLs and site URL under **Authentication → URL Configuration**. Test links using your configured local/staging site before production. Templates rely on Supabase Auth's Go-template variables; do not rename them.

## Transactional templates

The `transactional/` directory contains organization invitation, RSVP confirmation, event reminder, payment receipt, membership decision, announcement, volunteer shift, and feedback request emails. These are **not** Auth dashboard templates: Auth does not send arbitrary application notifications. Send these from a trusted Edge Function or backend using SMTP/provider credentials stored as secrets. The `{{variable_name}}` placeholders in these files are application placeholders, not Supabase Auth variables. Render them with a real HTML/template engine that escapes text values; validate URLs and never interpolate untrusted HTML.

Suggested Edge Function workflow: authenticate/authorize the caller, load the event and recipient server-side, render the appropriate template, then send through a configured provider (for example Resend via SMTP/API). Never expose provider keys in Flutter/web clients. These templates are provider-agnostic HTML; adapt the sending call and required unsubscribe/receipt policies to your provider and jurisdiction.

## Branding and production

Replace the EventKit wordmark, `{{brand_color}}`, `{{logo_url}}`, and `{{site_url}}` with trusted organization settings or safe application defaults. Escape text placeholders and allowlist image/link hosts. Email clients vary in CSS support, so templates use inline-friendly styles and simple tables. Send a test to Gmail, Outlook, and a mobile client. Keep OTP lifetime, redirect allowlists, rate limits, CAPTCHA, and SMTP sender-domain authentication configured in Supabase; email templates do not configure those controls.

> EventKit's current repository app foundation uses Firebase. This folder is a standalone Supabase email-template pack and does not migrate authentication or data storage from Firebase to Supabase.
