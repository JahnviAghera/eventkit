-- EventKit Supabase schema, tenant isolation, and role-based RLS.
-- Apply with: supabase db push
-- Auth identities are Supabase Auth UUIDs. This schema is separate from the
-- Firebase app foundation until its authentication/data layer is migrated.

create extension if not exists pgcrypto with schema extensions;

create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  avatar_url text,
  phone text,
  city text,
  preferred_language text not null default 'en' check (preferred_language in ('en','hi','gu')),
  elder_mode boolean not null default false,
  low_data_mode boolean not null default false,
  privacy jsonb not null default '{"phone":false,"city":false,"photo":true}'::jsonb,
  notification_preferences jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  slug text unique,
  logo_url text,
  brand_color text not null default '#6750a4' check (brand_color ~ '^#[0-9A-Fa-f]{6}$'),
  accent_color text not null default '#e6b566' check (accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  upi_id text,
  default_language text not null default 'en' check (default_language in ('en','hi','gu')),
  access_mode text not null default 'open' check (access_mode in ('open','invite_only','approval')),
  directory_enabled boolean not null default false,
  family_tree_enabled boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.memberships (
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','organizer','volunteer','member')),
  status text not null default 'active' check (status in ('pending','active','rejected','suspended')),
  joined_at timestamptz,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (organization_id, user_id)
);
create index memberships_user_status_idx on public.memberships(user_id, status);

-- Definer helper avoids membership-policy recursion while exposing no membership data.
create or replace function public.has_org_role(p_org uuid, p_roles text[] default array['owner','admin','organizer','volunteer','member'])
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.organization_id = p_org and m.user_id = (select auth.uid())
      and m.status = 'active' and m.role = any(p_roles)
  );
$$;
revoke all on function public.has_org_role(uuid,text[]) from public;
grant execute on function public.has_org_role(uuid,text[]) to authenticated;

create or replace function public.add_organization_owner()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.memberships(organization_id,user_id,role,status,joined_at,created_by)
  values (new.id,new.created_by,'owner','active',now(),new.created_by);
  return new;
end;
$$;
create trigger organizations_add_owner after insert on public.organizations
for each row execute function public.add_organization_owner();

create table public.events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  title text not null,
  type text not null default 'community',
  template text check (template is null or template in ('reunion','wedding','puja','conference','sports_day')),
  status text not null default 'published' check (status in ('draft','published','cancelled','completed')),
  visibility text not null default 'organization' check (visibility in ('organization','public','unlisted')),
  starts_at timestamptz not null,
  ends_at timestamptz,
  timezone text not null default 'Asia/Kolkata',
  venue text,
  map_url text,
  description text not null default '',
  cover_image_url text,
  host_team text[] not null default '{}',
  enabled_modules text[] not null default array['rsvp','schedule','announcements'],
  fee numeric(12,2) not null default 0 check (fee >= 0),
  currency text not null default 'INR',
  fundraising_goal numeric(12,2) check (fundraising_goal is null or fundraising_goal >= 0),
  food_pass_on_payment boolean not null default false,
  allow_onsite_registration boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id,id),
  check (ends_at is null or ends_at >= starts_at),
  check (enabled_modules <@ array['rsvp','schedule','fees','polls','contributions','onsite_registration','food_pass','qr_checkin','gallery','feedback','announcements']::text[])
);
create index events_org_starts_idx on public.events(organization_id,starts_at);
create index events_public_starts_idx on public.events(starts_at) where visibility = 'public' and status = 'published';

create table public.rsvps (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, user_id uuid not null references auth.users(id) on delete cascade,
  response text not null check (response in ('yes','no','maybe')), adults integer not null default 1 check (adults >= 0),
  children integer not null default 0 check (children >= 0), notes text not null default '',
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (organization_id,event_id,user_id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.custom_questions (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, prompt text not null, question_type text not null default 'text' check(question_type in ('text','select','boolean','number')),
  options jsonb not null default '[]'::jsonb, required boolean not null default false, sort_order integer not null default 0,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.rsvp_answers (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, question_id uuid not null references public.custom_questions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade, answer jsonb not null,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(question_id,user_id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.schedule_items (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, title text not null, description text not null default '', starts_at timestamptz not null, ends_at timestamptz,
  location text, reminder_minutes integer[] not null default '{}', sort_order integer not null default 0,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create index schedule_org_event_time_idx on public.schedule_items(organization_id,event_id,starts_at);

create table public.announcements (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, title text not null, body text not null, image_url text, published_at timestamptz,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.polls (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, question text not null, poll_type text not null default 'single' check (poll_type in ('single','multiple')),
  closes_at timestamptz, is_closed boolean not null default false,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (organization_id,id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.poll_options (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  poll_id uuid not null, label text not null, sort_order integer not null default 0,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(organization_id,id), foreign key (organization_id,poll_id) references public.polls(organization_id,id) on delete cascade
);
create table public.votes (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  poll_id uuid not null, option_id uuid not null references public.poll_options(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(poll_id,user_id,option_id), foreign key (organization_id,poll_id) references public.polls(organization_id,id) on delete cascade
);

create table public.contributions (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, title text not null, description text not null default '', goal numeric(12,2) check(goal is null or goal >= 0),
  amount numeric(12,2) not null default 0 check(amount >= 0), currency text not null default 'INR',
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.registrations (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, user_id uuid references auth.users(id) on delete set null, attendee_name text not null,
  phone text, adults integer not null default 1 check(adults >= 0), children integer not null default 0 check(children >= 0),
  is_walk_in boolean not null default false, payment_status text not null default 'pending' check(payment_status in ('pending','paid','waived','refunded')),
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(organization_id,id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.payments (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, registration_id uuid, contribution_id uuid references public.contributions(id) on delete set null,
  user_id uuid references auth.users(id) on delete set null, amount numeric(12,2) not null check(amount >= 0), currency text not null default 'INR',
  method text not null check(method in ('upi','cash','online','bank_transfer','other')),
  status text not null default 'pending' check(status in ('pending','received','failed','refunded')),
  provider_reference text, received_at timestamptz,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade,
  foreign key (organization_id,registration_id) references public.registrations(organization_id,id) on delete cascade
);
create table public.receipts (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  payment_id uuid not null unique references public.payments(id) on delete cascade, receipt_number text not null,
  pdf_path text, issued_at timestamptz not null default now(), created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.expenses (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, category text not null, description text not null default '', amount numeric(12,2) not null check(amount >= 0),
  currency text not null default 'INR', bill_path text,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);

create table public.passes (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, registration_id uuid not null unique references public.registrations(id) on delete cascade,
  code_hash text not null unique, food_pass_issued boolean not null default false, status text not null default 'active' check(status in ('active','revoked')),
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.checkins (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, registration_id uuid not null references public.registrations(id) on delete cascade,
  checked_in_by uuid not null references auth.users(id), checked_in_at timestamptz not null default now(),
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(event_id,registration_id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.shifts (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, volunteer_id uuid not null references auth.users(id), started_at timestamptz, ended_at timestamptz,
  cash_total numeric(12,2) not null default 0, upi_total numeric(12,2) not null default 0,
  cash_handover_expected numeric(12,2), cash_handover_actual numeric(12,2), handover_note text,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);

create table public.albums (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, title text not null, is_old_photos boolean not null default false,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.media (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  album_id uuid not null references public.albums(id) on delete cascade, storage_path text not null, caption text not null default '',
  tagged_user_ids uuid[] not null default '{}', created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.feedback (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid not null, user_id uuid not null references auth.users(id) on delete cascade,
  rating smallint not null check(rating between 1 and 5), comment text not null default '',
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(event_id,user_id), foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade
);
create table public.committees (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null, description text not null default '', created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(organization_id,id)
);
create table public.tasks (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  event_id uuid, committee_id uuid, title text not null, description text not null default '', category text not null default 'general',
  status text not null default 'todo' check(status in ('todo','in_progress','done','cancelled')), assignee_id uuid references auth.users(id), due_at timestamptz,
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key (organization_id,event_id) references public.events(organization_id,id) on delete cascade,
  foreign key (organization_id,committee_id) references public.committees(organization_id,id) on delete cascade
);
create table public.relations (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  requester_id uuid not null references auth.users(id), related_user_id uuid not null references auth.users(id), relation_type text not null,
  status text not null default 'pending' check(status in ('pending','approved','rejected')),
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  check(requester_id <> related_user_id)
);
create table public.invites (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  token_hash text not null unique, role text not null default 'member' check(role in ('organizer','volunteer','member')),
  expires_at timestamptz not null, max_uses integer check(max_uses is null or max_uses > 0), uses integer not null default 0 check(uses >= 0),
  revoked_at timestamptz, created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.join_requests (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade, message text not null default '',
  status text not null default 'pending' check(status in ('pending','approved','rejected')),
  created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(organization_id,user_id)
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade, title text not null, body text not null,
  data jsonb not null default '{}'::jsonb, read_at timestamptz,
  created_by uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

-- Enforce that referenced records (including media, votes, and receipts) belong to the same tenant.
alter table public.rsvp_answers add constraint rsvp_answers_question_tenant_fk foreign key (organization_id,question_id) references public.custom_questions(organization_id,id) on delete cascade;
alter table public.votes add constraint votes_option_tenant_fk foreign key (organization_id,option_id) references public.poll_options(organization_id,id) on delete cascade;
alter table public.media add constraint media_album_tenant_fk foreign key (organization_id,album_id) references public.albums(organization_id,id) on delete cascade;
alter table public.receipts add constraint receipts_payment_tenant_fk foreign key (organization_id,payment_id) references public.payments(organization_id,id) on delete cascade;

-- Keep updated_at consistent for client writes.
do $$ declare t text; begin
  foreach t in array array['profiles','organizations','memberships','events','rsvps','custom_questions','rsvp_answers','schedule_items','announcements','polls','poll_options','votes','contributions','registrations','payments','receipts','expenses','passes','checkins','shifts','albums','media','feedback','committees','tasks','relations','invites','join_requests','notifications'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.touch_updated_at()', t || '_touch_updated_at', t);
  end loop;
end $$;

-- Enable RLS everywhere; policies are deny-by-default.
do $$ declare t text; begin
  foreach t in array array['profiles','organizations','memberships','events','rsvps','custom_questions','rsvp_answers','schedule_items','announcements','polls','poll_options','votes','contributions','registrations','payments','receipts','expenses','passes','checkins','shifts','albums','media','feedback','committees','tasks','relations','invites','join_requests','notifications'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

create policy profiles_select_self_or_org_admin on public.profiles for select to authenticated
using (id = (select auth.uid()) or exists (select 1 from public.memberships m where m.user_id = profiles.id and m.status = 'active' and public.has_org_role(m.organization_id,array['owner','admin'])));
create policy profiles_insert_self on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy organizations_read_member_or_open on public.organizations for select to authenticated
using (public.has_org_role(id) or access_mode = 'open');
create policy organizations_create_self on public.organizations for insert to authenticated with check (created_by = (select auth.uid()));
create policy organizations_update_admin on public.organizations for update to authenticated using (public.has_org_role(id,array['owner','admin'])) with check (public.has_org_role(id,array['owner','admin']));
create policy organizations_delete_owner on public.organizations for delete to authenticated using (public.has_org_role(id,array['owner']));

create policy memberships_read_self_or_admin on public.memberships for select to authenticated
using (user_id = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin']));
create policy memberships_admin_insert on public.memberships for insert to authenticated
with check (public.has_org_role(organization_id,array['owner','admin']) and role <> 'owner');
create policy memberships_admin_update on public.memberships for update to authenticated
using (public.has_org_role(organization_id,array['owner','admin']) and role <> 'owner')
with check (public.has_org_role(organization_id,array['owner','admin']) and role <> 'owner');
create policy memberships_admin_delete on public.memberships for delete to authenticated
using (public.has_org_role(organization_id,array['owner','admin']) and role <> 'owner');

-- Select policy for tenant tables. Published public event pages are readable without membership.
do $$ declare t text; begin
  foreach t in array array['rsvps','custom_questions','rsvp_answers','schedule_items','announcements','polls','poll_options','votes','contributions','registrations','payments','receipts','expenses','passes','checkins','shifts','albums','media','feedback','committees','tasks','relations','invites','join_requests','notifications'] loop
    execute format('create policy %I on public.%I for select to authenticated using (public.has_org_role(organization_id))', t || '_select_member', t);
  end loop;
end $$;
create policy events_select_member_or_public on public.events for select to anon, authenticated
using ((visibility = 'public' and status = 'published') or public.has_org_role(organization_id));

-- Organization-managed content and configuration.
do $$ declare t text; begin
  foreach t in array array['events','custom_questions','schedule_items','announcements','polls','poll_options','contributions','expenses','albums','committees'] loop
    execute format('create policy %I on public.%I for insert to authenticated with check (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'']) and created_by = (select auth.uid()))', t || '_insert_organizer', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer''])) with check (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'']))', t || '_update_organizer', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'']))', t || '_delete_organizer', t);
  end loop;
end $$;
create policy tasks_insert_organizer on public.tasks for insert to authenticated with check (public.has_org_role(organization_id,array['owner','admin','organizer']) and created_by = (select auth.uid()));
create policy tasks_update_organizer_or_assignee on public.tasks for update to authenticated using (public.has_org_role(organization_id,array['owner','admin','organizer']) or assignee_id = (select auth.uid())) with check (public.has_org_role(organization_id,array['owner','admin','organizer']) or assignee_id = (select auth.uid()));
create policy tasks_delete_organizer on public.tasks for delete to authenticated using (public.has_org_role(organization_id,array['owner','admin','organizer']));

-- Member actions are restricted to the authenticated user; privileged desk actions are separate.
create policy rsvps_insert_self on public.rsvps for insert to authenticated with check (user_id = (select auth.uid()) and created_by = (select auth.uid()) and public.has_org_role(organization_id));
create policy rsvps_update_self on public.rsvps for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy rsvps_delete_self on public.rsvps for delete to authenticated using (user_id = (select auth.uid()));
create policy rsvp_answers_insert_self on public.rsvp_answers for insert to authenticated with check (user_id = (select auth.uid()) and created_by = (select auth.uid()) and public.has_org_role(organization_id));
create policy rsvp_answers_update_self on public.rsvp_answers for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy votes_insert_self on public.votes for insert to authenticated with check (user_id = (select auth.uid()) and created_by = (select auth.uid()) and public.has_org_role(organization_id));
create policy votes_delete_self on public.votes for delete to authenticated using (user_id = (select auth.uid()));
create policy feedback_insert_self on public.feedback for insert to authenticated with check (user_id = (select auth.uid()) and created_by = (select auth.uid()) and public.has_org_role(organization_id));
create policy feedback_update_self on public.feedback for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy relations_create_self on public.relations for insert to authenticated with check (requester_id = (select auth.uid()) and created_by = (select auth.uid()) and public.has_org_role(organization_id));
create policy relations_update_requester_or_admin on public.relations for update to authenticated using (requester_id = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin'])) with check (requester_id = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin']));

-- Event-day desk operations. Volunteers can record payments/check-ins and walk-ins, not manage settings.
do $$ declare t text; begin
  foreach t in array array['registrations','payments','passes','checkins','shifts'] loop
    execute format('create policy %I on public.%I for insert to authenticated with check (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'',''volunteer'']) and created_by = (select auth.uid()))', t || '_insert_desk', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'',''volunteer''])) with check (public.has_org_role(organization_id,array[''owner'',''admin'',''organizer'',''volunteer'']))', t || '_update_desk', t);
  end loop;
end $$;

-- Members may add photos; only organizers can remove or edit the album metadata.
create policy media_insert_member on public.media for insert to authenticated with check (public.has_org_role(organization_id) and created_by = (select auth.uid()));
create policy media_update_owner_or_admin on public.media for update to authenticated using (created_by = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin','organizer'])) with check (created_by = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin','organizer']));
create policy media_delete_owner_or_admin on public.media for delete to authenticated using (created_by = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin','organizer']));

-- Invitations and join requests: creation does not grant membership. Redeem/approve via trusted server-side code.
create policy invites_admin_insert on public.invites for insert to authenticated with check (public.has_org_role(organization_id,array['owner','admin']) and created_by = (select auth.uid()));
create policy invites_admin_update on public.invites for update to authenticated using (public.has_org_role(organization_id,array['owner','admin'])) with check (public.has_org_role(organization_id,array['owner','admin']));
create policy invites_admin_delete on public.invites for delete to authenticated using (public.has_org_role(organization_id,array['owner','admin']));
create policy join_requests_self_insert on public.join_requests for insert to authenticated with check (user_id = (select auth.uid()) and created_by = (select auth.uid()));
create policy join_requests_read_self_or_admin on public.join_requests for select to authenticated using (user_id = (select auth.uid()) or public.has_org_role(organization_id,array['owner','admin']));
create policy join_requests_admin_update on public.join_requests for update to authenticated using (public.has_org_role(organization_id,array['owner','admin'])) with check (public.has_org_role(organization_id,array['owner','admin']));

create policy notifications_read_self on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy notifications_update_self on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Storage paths are organization UUIDs: {organization_id}/{event_id}/{filename}.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('eventkit-media','eventkit-media',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
create policy eventkit_storage_member_read on storage.objects for select to authenticated
using (bucket_id = 'eventkit-media' and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$' and public.has_org_role(((storage.foldername(name))[1])::uuid));
create policy eventkit_storage_member_upload on storage.objects for insert to authenticated
with check (bucket_id = 'eventkit-media' and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$' and public.has_org_role(((storage.foldername(name))[1])::uuid));
create policy eventkit_storage_owner_or_admin_delete on storage.objects for delete to authenticated
using (bucket_id = 'eventkit-media' and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$' and public.has_org_role(((storage.foldername(name))[1])::uuid,array['owner','admin','organizer']));
