-- =====================================================================
-- Hiresteezy backend schema  (run once in Supabase -> SQL Editor)
-- Safe to re-run: uses IF NOT EXISTS / DROP POLICY IF EXISTS.
-- =====================================================================

-- ---------- staff (office team) ----------
create table if not exists public.staff (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  email       text not null,
  full_name   text not null default '',
  role        text not null default 'hr_executive'
              check (role in ('super_admin','office_admin','recruitment_manager','hr_executive','content_manager')),
  permissions text[] not null default '{}',
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  created_by  uuid
);

-- ---------- permission helpers (SECURITY DEFINER so RLS can call them) ----------
create or replace function public.is_super() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff where user_id = auth.uid() and active and role = 'super_admin');
$$;

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff where user_id = auth.uid() and active);
$$;

create or replace function public.has_perm(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff
                 where user_id = auth.uid() and active
                   and (role = 'super_admin' or p = any(permissions)));
$$;

revoke all on function public.is_super(), public.is_staff(), public.has_perm(text) from public;
grant execute on function public.is_super(), public.is_staff(), public.has_perm(text) to anon, authenticated;

-- ---------- job applications ----------
create table if not exists public.job_applications (
  id               uuid primary key default gen_random_uuid(),
  created_at       timestamptz not null default now(),
  form_type        text not null default 'job_application',
  full_name        text not null check (char_length(full_name) between 1 and 120),
  email            text not null check (char_length(email) between 5 and 200 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]{2,}$'),
  location         text not null check (char_length(location) between 1 and 160),
  skills           text not null check (char_length(skills) between 1 and 500),
  experience_years numeric(4,1) not null check (experience_years between 0 and 60),
  current_job_role text check (char_length(current_job_role) <= 160),
  expected_salary  text check (char_length(expected_salary) <= 80),
  job_type         text not null check (job_type in ('Full-Time','Part-Time','Remote','Hybrid','Contract','Internship')),
  linkedin_url     text check (char_length(linkedin_url) <= 300),
  resume_path      text check (resume_path ~ '^applications/[0-9a-f-]{36}/resume\.(pdf|doc|docx)$'),
  resume_name      text check (char_length(resume_name) <= 200),
  resume_size      integer check (resume_size between 1 and 5242880),
  intro            text check (char_length(intro) <= 1500),
  source_page      text check (char_length(source_page) <= 120),
  status           text not null default 'new'
                   check (status in ('new','under_review','shortlisted','interview_scheduled','selected','rejected')),
  notes            text check (char_length(notes) <= 5000),
  updated_at       timestamptz,
  updated_by       uuid
);
create index if not exists job_applications_created on public.job_applications (created_at desc);
create index if not exists job_applications_email on public.job_applications (lower(email));

-- ---------- employer inquiries ----------
create table if not exists public.employer_inquiries (
  id               uuid primary key default gen_random_uuid(),
  created_at       timestamptz not null default now(),
  form_type        text not null default 'employer_inquiry',
  full_name        text not null check (char_length(full_name) between 1 and 120),
  company_name     text not null check (char_length(company_name) between 1 and 200),
  email            text not null check (char_length(email) between 5 and 200 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]{2,}$'),
  website          text check (char_length(website) <= 300),
  industry         text not null check (char_length(industry) <= 100),
  hiring_position  text not null check (char_length(hiring_position) between 1 and 200),
  employees        text check (char_length(employees) <= 40),
  open_positions   integer not null check (open_positions between 1 and 1000),
  hiring_budget    text check (char_length(hiring_budget) <= 120),
  hiring_timeline  text check (char_length(hiring_timeline) <= 60),
  requirements     text check (char_length(requirements) <= 3000),
  source_page      text check (char_length(source_page) <= 120),
  status           text not null default 'new' check (status in ('new','contacted','in_progress','closed')),
  notes            text check (char_length(notes) <= 5000),
  updated_at       timestamptz,
  updated_by       uuid
);
create index if not exists employer_inquiries_created on public.employer_inquiries (created_at desc);

-- ---------- general contact inquiries ----------
create table if not exists public.contact_inquiries (
  id            uuid primary key default gen_random_uuid(),
  created_at    timestamptz not null default now(),
  form_type     text not null default 'contact_inquiry',
  full_name     text not null check (char_length(full_name) between 1 and 120),
  email         text not null check (char_length(email) between 5 and 200 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]{2,}$'),
  company_name  text check (char_length(company_name) <= 200),
  inquiry_type  text not null check (inquiry_type in ('General Inquiry','Business Partnership','Recruitment Services','Freelance Opportunities','Other')),
  message       text not null check (char_length(message) between 10 and 4000),
  source_page   text check (char_length(source_page) <= 120),
  status        text not null default 'new' check (status in ('new','in_progress','resolved','closed')),
  notes         text check (char_length(notes) <= 5000),
  updated_at    timestamptz,
  updated_by    uuid
);
create index if not exists contact_inquiries_created on public.contact_inquiries (created_at desc);

-- ---------- candidate profiles (one per email, built automatically) ----------
create table if not exists public.candidate_profiles (
  id                 uuid primary key default gen_random_uuid(),
  email              text not null,
  full_name          text not null,
  location           text,
  skills             text,
  experience_years   numeric(4,1),
  current_job_role   text,
  linkedin_url       text,
  latest_resume_path text,
  application_count  integer not null default 1,
  first_applied_at   timestamptz not null default now(),
  last_applied_at    timestamptz not null default now(),
  notes              text check (char_length(notes) <= 5000)
);
create unique index if not exists candidate_profiles_email on public.candidate_profiles (lower(email));

create or replace function public.sync_candidate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.candidate_profiles as c
    (email, full_name, location, skills, experience_years, current_job_role, linkedin_url, latest_resume_path, first_applied_at, last_applied_at)
  values (lower(new.email), new.full_name, new.location, new.skills, new.experience_years, new.current_job_role, new.linkedin_url, new.resume_path, new.created_at, new.created_at)
  on conflict (lower(email)) do update set
    full_name = excluded.full_name, location = excluded.location, skills = excluded.skills,
    experience_years = excluded.experience_years,
    current_job_role = coalesce(excluded.current_job_role, c.current_job_role),
    linkedin_url = coalesce(excluded.linkedin_url, c.linkedin_url),
    latest_resume_path = coalesce(excluded.latest_resume_path, c.latest_resume_path),
    application_count = c.application_count + 1,
    last_applied_at = excluded.last_applied_at;
  return new;
end $$;
drop trigger if exists trg_sync_candidate on public.job_applications;
create trigger trg_sync_candidate after insert on public.job_applications
  for each row execute function public.sync_candidate();

-- ---------- website content (public read, staff write) ----------
create table if not exists public.site_content (
  key         text primary key check (char_length(key) <= 60),
  value       jsonb not null default '{}'::jsonb,
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);

-- ---------- activity log (written only by triggers / log_event) ----------
create table if not exists public.activity_logs (
  id           bigint generated always as identity primary key,
  created_at   timestamptz not null default now(),
  actor_id     uuid,
  actor_email  text,
  action       text not null,
  entity       text,
  entity_id    text,
  details      jsonb
);
create index if not exists activity_logs_created on public.activity_logs (created_at desc);

create or replace function public.log_event(p_action text, p_entity text default null, p_entity_id text default null, p_details jsonb default null)
returns void language plpgsql security definer set search_path = public as $$
declare em text;
begin
  if not public.is_staff() then raise exception 'not authorised'; end if;
  select email into em from public.staff where user_id = auth.uid();
  insert into public.activity_logs(actor_id, actor_email, action, entity, entity_id, details)
  values (auth.uid(), em, left(p_action,80), left(p_entity,60), left(p_entity_id,80), p_details);
end $$;
revoke all on function public.log_event(text,text,text,jsonb) from public;
grant execute on function public.log_event(text,text,text,jsonb) to authenticated;

-- audit trigger for staff edits (status, notes, content, staff changes)
create or replace function public.audit_row() returns trigger
language plpgsql security definer set search_path = public as $$
declare em text; pk text; d jsonb;
begin
  if auth.uid() is null then
    return coalesce(new, old);   -- anonymous public inserts are not "admin activity"
  end if;
  select email into em from public.staff where user_id = auth.uid();
  if tg_op = 'DELETE' then
    pk := coalesce(to_jsonb(old)->>'id', to_jsonb(old)->>'key', to_jsonb(old)->>'user_id');
    d := jsonb_build_object('deleted', to_jsonb(old) - 'notes');
  else
    pk := coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'key', to_jsonb(new)->>'user_id');
    d := jsonb_build_object('status', to_jsonb(new)->>'status', 'role', to_jsonb(new)->>'role', 'active', to_jsonb(new)->>'active');
    if tg_table_name = 'site_content' then d := jsonb_build_object('key', new.key); end if;
  end if;
  insert into public.activity_logs(actor_id, actor_email, action, entity, entity_id, details)
  values (auth.uid(), em, lower(tg_op), tg_table_name, pk, d);
  return coalesce(new, old);
end $$;

do $$ declare t text; begin
  foreach t in array array['job_applications','employer_inquiries','contact_inquiries','candidate_profiles','site_content','staff'] loop
    execute format('drop trigger if exists trg_audit on public.%I', t);
    execute format('create trigger trg_audit after update or delete on public.%I for each row execute function public.audit_row()', t);
  end loop;
  execute 'drop trigger if exists trg_audit_ins on public.site_content';
  execute 'create trigger trg_audit_ins after insert on public.site_content for each row execute function public.audit_row()';
end $$;

-- stamp who/when on edits
create or replace function public.stamp_update() returns trigger
language plpgsql set search_path = public as $$
begin new.updated_at := now(); new.updated_by := auth.uid(); return new; end $$;
do $$ declare t text; begin
  foreach t in array array['job_applications','employer_inquiries','contact_inquiries','site_content'] loop
    execute format('drop trigger if exists trg_stamp on public.%I', t);
    execute format('create trigger trg_stamp before update on public.%I for each row execute function public.stamp_update()', t);
  end loop;
end $$;

-- =====================================================================
-- ROW LEVEL SECURITY
-- =====================================================================
alter table public.staff              enable row level security;
alter table public.job_applications   enable row level security;
alter table public.employer_inquiries enable row level security;
alter table public.contact_inquiries  enable row level security;
alter table public.candidate_profiles enable row level security;
alter table public.site_content       enable row level security;
alter table public.activity_logs      enable row level security;

-- start from nothing, then grant narrowly
revoke all on public.staff, public.job_applications, public.employer_inquiries, public.contact_inquiries,
              public.candidate_profiles, public.site_content, public.activity_logs from anon, authenticated;

-- PUBLIC: visitors may only INSERT new submissions. They can never read, edit or delete.
grant insert on public.job_applications, public.employer_inquiries, public.contact_inquiries to anon, authenticated;
drop policy if exists pub_insert on public.job_applications;
create policy pub_insert on public.job_applications for insert to anon, authenticated
  with check (status = 'new' and notes is null and updated_by is null);
drop policy if exists pub_insert on public.employer_inquiries;
create policy pub_insert on public.employer_inquiries for insert to anon, authenticated
  with check (status = 'new' and notes is null and updated_by is null);
drop policy if exists pub_insert on public.contact_inquiries;
create policy pub_insert on public.contact_inquiries for insert to anon, authenticated
  with check (status = 'new' and notes is null and updated_by is null);

-- STAFF: read according to permission; update only status + notes (column-level grant)
grant select on public.job_applications, public.employer_inquiries, public.contact_inquiries,
                public.candidate_profiles, public.activity_logs, public.staff to authenticated;
grant update (status, notes) on public.job_applications, public.employer_inquiries, public.contact_inquiries to authenticated;
grant update (notes) on public.candidate_profiles to authenticated;
grant delete on public.job_applications, public.employer_inquiries, public.contact_inquiries, public.candidate_profiles to authenticated;

drop policy if exists staff_read on public.job_applications;
create policy staff_read on public.job_applications for select to authenticated using (public.has_perm('view_applications'));
drop policy if exists staff_upd on public.job_applications;
create policy staff_upd on public.job_applications for update to authenticated
  using (public.has_perm('update_applications')) with check (public.has_perm('update_applications'));
drop policy if exists super_del on public.job_applications;
create policy super_del on public.job_applications for delete to authenticated using (public.is_super());

drop policy if exists staff_read on public.employer_inquiries;
create policy staff_read on public.employer_inquiries for select to authenticated using (public.has_perm('view_employers'));
drop policy if exists staff_upd on public.employer_inquiries;
create policy staff_upd on public.employer_inquiries for update to authenticated
  using (public.has_perm('update_employers')) with check (public.has_perm('update_employers'));
drop policy if exists super_del on public.employer_inquiries;
create policy super_del on public.employer_inquiries for delete to authenticated using (public.is_super());

drop policy if exists staff_read on public.contact_inquiries;
create policy staff_read on public.contact_inquiries for select to authenticated using (public.has_perm('view_contacts'));
drop policy if exists staff_upd on public.contact_inquiries;
create policy staff_upd on public.contact_inquiries for update to authenticated
  using (public.has_perm('update_contacts')) with check (public.has_perm('update_contacts'));
drop policy if exists super_del on public.contact_inquiries;
create policy super_del on public.contact_inquiries for delete to authenticated using (public.is_super());

drop policy if exists staff_read on public.candidate_profiles;
create policy staff_read on public.candidate_profiles for select to authenticated using (public.has_perm('view_applications'));
drop policy if exists staff_upd on public.candidate_profiles;
create policy staff_upd on public.candidate_profiles for update to authenticated
  using (public.has_perm('manage_candidates')) with check (public.has_perm('manage_candidates'));
drop policy if exists super_del on public.candidate_profiles;
create policy super_del on public.candidate_profiles for delete to authenticated using (public.is_super());

-- activity log: readable with view_logs; nobody can insert/edit/delete directly
drop policy if exists logs_read on public.activity_logs;
create policy logs_read on public.activity_logs for select to authenticated using (public.has_perm('view_logs'));

-- staff table: everybody sees their own row; Super Admin manages all rows
grant update (role, permissions, active, full_name) on public.staff to authenticated;
grant delete on public.staff to authenticated;
drop policy if exists staff_self on public.staff;
create policy staff_self on public.staff for select to authenticated using (user_id = auth.uid() or public.is_super());
drop policy if exists staff_super_upd on public.staff;
create policy staff_super_upd on public.staff for update to authenticated using (public.is_super()) with check (public.is_super());
drop policy if exists staff_super_del on public.staff;
create policy staff_super_del on public.staff for delete to authenticated using (public.is_super() and user_id <> auth.uid());
-- (staff rows are CREATED by the create-staff Edge Function with the service role, never from the browser)

-- website content: public read, staff write. Company/office/social/contact need manage_settings.
grant select on public.site_content to anon, authenticated;
grant insert, update, delete on public.site_content to authenticated;
drop policy if exists content_read on public.site_content;
create policy content_read on public.site_content for select to anon, authenticated using (true);
drop policy if exists content_write on public.site_content;
create policy content_write on public.site_content for all to authenticated
  using ( case when key in ('company','office','social','contact') then public.has_perm('manage_settings') else public.has_perm('manage_content') end )
  with check ( case when key in ('company','office','social','contact') then public.has_perm('manage_settings') else public.has_perm('manage_content') end );

-- seed the official office address (editable later from the dashboard)
insert into public.site_content(key, value) values
 ('office', jsonb_build_object(
    'address','Unit No. 904 & 905, 9th Floor, Tower-A, Logix Cyber Park, Sector 62, Noida, Uttar Pradesh – 201309, India.',
    'maps_url','https://www.google.com/maps/search/?api=1&query=Logix+Cyber+Park%2C+Sector+62%2C+Noida%2C+Uttar+Pradesh+201309')),
 ('company', jsonb_build_object('name','Hiresteezy'))
on conflict (key) do nothing;

-- =====================================================================
-- STORAGE
-- =====================================================================
-- Private bucket for resumes (5 MB, PDF/DOC/DOCX only)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('resumes','resumes', false, 5242880,
        array['application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/octet-stream'])
on conflict (id) do update set public = false, file_size_limit = 5242880, allowed_mime_types = excluded.allowed_mime_types;

-- Public bucket for website images (logo, banners, client logos)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('site-media','site-media', true, 5242880, array['image/png','image/jpeg','image/webp','image/svg+xml','image/gif'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists resumes_insert on storage.objects;
create policy resumes_insert on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'resumes' and name ~ '^applications/[0-9a-f-]{36}/resume\.(pdf|doc|docx)$');
drop policy if exists resumes_read on storage.objects;
create policy resumes_read on storage.objects for select to authenticated
  using (bucket_id = 'resumes' and public.has_perm('download_resumes'));
drop policy if exists resumes_delete on storage.objects;
create policy resumes_delete on storage.objects for delete to authenticated
  using (bucket_id = 'resumes' and public.is_super());

drop policy if exists media_read on storage.objects;
create policy media_read on storage.objects for select to anon, authenticated using (bucket_id = 'site-media');
drop policy if exists media_write on storage.objects;
create policy media_write on storage.objects for insert to authenticated
  with check (bucket_id = 'site-media' and public.has_perm('manage_content'));
drop policy if exists media_update on storage.objects;
create policy media_update on storage.objects for update to authenticated
  using (bucket_id = 'site-media' and public.has_perm('manage_content'));
drop policy if exists media_delete on storage.objects;
create policy media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'site-media' and public.has_perm('manage_content'));

-- =====================================================================
-- GUARD RAILS: exactly one Super Admin, and it can never be removed/deactivated by accident
-- =====================================================================
create unique index if not exists staff_one_super on public.staff (role) where role = 'super_admin';

create or replace function public.protect_super() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'super_admin' and (tg_op = 'DELETE' or new.role <> 'super_admin' or not new.active) then
    raise exception 'The Super Admin account cannot be removed, demoted or deactivated';
  end if;
  return coalesce(new, old);
end $$;
drop trigger if exists trg_protect_super on public.staff;
create trigger trg_protect_super before update or delete on public.staff
  for each row execute function public.protect_super();

-- log_event is for signed-in staff only
revoke execute on function public.log_event(text,text,text,jsonb) from anon;

-- =====================================================================
-- JOB POSTINGS + WEBSITE ANALYTICS  (added: dashboard sections "Jobs" and "Analytics")
-- New permissions: manage_jobs, view_analytics
-- =====================================================================
create table if not exists public.jobs (
  id           uuid primary key default gen_random_uuid(),
  created_at   timestamptz not null default now(),
  title        text not null check (char_length(title) between 3 and 120),
  department   text check (char_length(department) <= 80),
  location     text check (char_length(location) <= 120),
  job_type     text not null default 'Full-Time' check (job_type in ('Full-Time','Part-Time','Remote','Hybrid','Contract','Internship')),
  experience   text check (char_length(experience) <= 60),
  salary       text check (char_length(salary) <= 80),
  description  text check (char_length(description) <= 5000),
  requirements text check (char_length(requirements) <= 3000),
  status       text not null default 'draft' check (status in ('draft','open','closed')),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz,
  updated_by   uuid
);
create index if not exists jobs_status_created on public.jobs (status, created_at desc);

-- applications can optionally be linked to the posting they applied for
alter table public.job_applications add column if not exists job_id uuid references public.jobs(id) on delete set null;
alter table public.job_applications add column if not exists job_title text check (char_length(job_title) <= 120);
create index if not exists job_applications_job on public.job_applications (job_id);

-- privacy-friendly page views: no IP, no name, no email; random visitor id only
create table if not exists public.page_views (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  path        text not null check (char_length(path) between 1 and 60 and path ~ '^[a-z0-9/_-]+$'),
  referrer    text check (char_length(referrer) <= 120),
  device      text not null check (device in ('mobile','tablet','desktop')),
  visitor_id  uuid not null,
  session_id  uuid not null
);
create index if not exists page_views_created on public.page_views (created_at desc);

alter table public.jobs enable row level security;
alter table public.page_views enable row level security;
revoke all on public.jobs, public.page_views from anon, authenticated;

-- jobs: the public sees OPEN postings only (and only public columns); staff with manage_jobs manage everything
grant select (id, created_at, title, department, location, job_type, experience, salary, description, requirements, status) on public.jobs to anon;
grant select, insert, delete on public.jobs to authenticated;
grant update (title, department, location, job_type, experience, salary, description, requirements, status) on public.jobs to authenticated;
drop policy if exists jobs_public on public.jobs;
create policy jobs_public on public.jobs for select to anon using (status = 'open');
drop policy if exists jobs_staff_read on public.jobs;
create policy jobs_staff_read on public.jobs for select to authenticated using (status = 'open' or public.has_perm('manage_jobs'));
drop policy if exists jobs_staff_ins on public.jobs;
create policy jobs_staff_ins on public.jobs for insert to authenticated with check (public.has_perm('manage_jobs'));
drop policy if exists jobs_staff_upd on public.jobs;
create policy jobs_staff_upd on public.jobs for update to authenticated using (public.has_perm('manage_jobs')) with check (public.has_perm('manage_jobs'));
drop policy if exists jobs_staff_del on public.jobs;
create policy jobs_staff_del on public.jobs for delete to authenticated using (public.has_perm('manage_jobs'));

-- page views: anyone may add a view; only staff with view_analytics may read; nobody edits
grant insert on public.page_views to anon, authenticated;
grant select on public.page_views to authenticated;
grant delete on public.page_views to authenticated;
drop policy if exists pv_insert on public.page_views;
create policy pv_insert on public.page_views for insert to anon, authenticated with check (true);
drop policy if exists pv_read on public.page_views;
create policy pv_read on public.page_views for select to authenticated using (public.has_perm('view_analytics'));
drop policy if exists pv_del on public.page_views;
create policy pv_del on public.page_views for delete to authenticated using (public.is_super());

do $$ begin
  execute 'drop trigger if exists trg_audit on public.jobs';
  execute 'create trigger trg_audit after update or delete on public.jobs for each row execute function public.audit_row()';
  execute 'drop trigger if exists trg_audit_ins on public.jobs';
  execute 'create trigger trg_audit_ins after insert on public.jobs for each row execute function public.audit_row()';
  execute 'drop trigger if exists trg_stamp on public.jobs';
  execute 'create trigger trg_stamp before update on public.jobs for each row execute function public.stamp_update()';
end $$;

-- analytics summary computed inside the database (works for any volume, no row limits)
create or replace function public.analytics_summary(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare d int := least(greatest(coalesce(p_days,30),1),365);
        since timestamptz := date_trunc('day', now()) - make_interval(days => least(greatest(coalesce(p_days,30),1),365) - 1);
        res jsonb;
begin
  if not public.has_perm('view_analytics') then raise exception 'not authorised'; end if;
  res := jsonb_build_object(
    'days', d,
    'views',    (select count(*) from page_views where created_at >= since),
    'visitors', (select count(distinct visitor_id) from page_views where created_at >= since),
    'sessions', (select count(distinct session_id) from page_views where created_at >= since),
    'today_views', (select count(*) from page_views where created_at >= date_trunc('day', now())),
    'daily', (select coalesce(jsonb_agg(jsonb_build_object('d', g::date, 'views', coalesce(x.v,0), 'visitors', coalesce(x.u,0)) order by g), '[]'::jsonb)
              from generate_series(since::date, now()::date, interval '1 day') g
              left join (select created_at::date dd, count(*) v, count(distinct visitor_id) u from page_views where created_at >= since group by 1) x on x.dd = g::date),
    'pages', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select path, count(*) views from page_views where created_at >= since group by path order by 2 desc limit 12) t),
    'devices', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select device, count(*) views from page_views where created_at >= since group by device order by 2 desc) t),
    'referrers', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select referrer, count(*) views from page_views where created_at >= since and referrer is not null group by referrer order by 2 desc limit 8) t)
  );
  if public.has_perm('view_applications') then
    res := res || jsonb_build_object(
      'apps_total', (select count(*) from job_applications where created_at >= since),
      'apps_by_status', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select status, count(*) n from job_applications where created_at >= since group by status order by 2 desc) t),
      'apps_by_type', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select job_type, count(*) n from job_applications where created_at >= since group by job_type order by 2 desc) t),
      'apps_by_job', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (select coalesce(job_title,'General application') title, count(*) n from job_applications where created_at >= since group by 1 order by 2 desc limit 10) t),
      'apps_daily', (select coalesce(jsonb_agg(jsonb_build_object('d', g::date, 'n', coalesce(x.n,0)) order by g), '[]'::jsonb)
                     from generate_series(since::date, now()::date, interval '1 day') g
                     left join (select created_at::date dd, count(*) n from job_applications where created_at >= since group by 1) x on x.dd = g::date));
  end if;
  return res;
end $$;
revoke all on function public.analytics_summary(int) from public, anon;
grant execute on function public.analytics_summary(int) to authenticated;
