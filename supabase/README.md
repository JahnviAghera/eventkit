# Supabase database setup

This folder adds a migration-ready Supabase schema alongside the existing Firebase Flutter foundation. It is not a backend cutover: Flutter currently initializes Firebase, so the Supabase database is not yet wired into the app. Supabase Auth user IDs must be used for `auth.uid()` ownership and RLS.

## Apply locally

1. Install the Supabase CLI and Docker.
2. From the repository root, run `supabase start`.
3. Apply migrations with `supabase db reset` (or `supabase migration up` against a linked project).
4. Review the schema and test with at least two authenticated test users across separate organizations before deployment.
5. For a hosted project, run `supabase login`, `supabase link --project-ref YOUR_PROJECT_REF`, then `supabase db push` after reviewing the SQL diff.

Set `project_id` in `config.toml` to your project reference. Do not commit access tokens, `service_role` keys, or database passwords. Use Supabase secrets for trusted Edge Function credentials.

## Schema

The migration creates profiles, organizations, memberships, events and the main feature tables (RSVPs, custom questions, schedule, announcements, polls, money, passes, check-ins, gallery, feedback, tasks, relations, invites and notifications). Tenant rows carry `organization_id`; composite foreign keys prevent cross-organization references. Row Level Security is enabled and policies distinguish members, organizers, volunteers, and owners/admins. Creating an organization automatically adds its creator as owner. Membership approval/invite redemption and provider-confirmed payments must be completed through trusted server-side functions, not by client writes.

Storage bucket `eventkit-media` is private and expects paths beginning with an organization UUID. The migration permits members to read/upload within their organization; owner/admin/organizer roles can delete. Add stricter media consent, path validation, file scanning, signed URL policy, and rate limits for production.

## Security and verification notes

- The migration is a schema/security foundation, not a fully tested production data migration. Run `supabase db reset` and verify SQL in the Supabase CLI/local Postgres version before deploying.
- RLS is not a substitute for application checks. Restrict table grants to intended roles, never expose `service_role`, and ensure all exposed tables are in the API schema only when ready.
- Validate that RSVP, poll, check-in, and payment records are only created when the corresponding event module is enabled. Add trusted server-side validation for these rules, payment provider webhooks, receipts, QR token hashing/rotation, and invite redemption.
- Public event browsing currently allows published events marked `public`; other event data remains member-only. Add narrowly-scoped public RSVP endpoints if guest RSVP is required rather than weakening tenant RLS.
- After applying, test organization isolation, role boundaries, public event reads, delete behavior, storage paths, and an unauthenticated request. Avoid using real member data in local seeds.

## Email templates

See `supabase/email-templates/README.md` for Supabase Auth templates and application transactional email templates.
