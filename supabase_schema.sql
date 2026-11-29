-- Star Guard backend v2 — Supabase PostgreSQL
-- Apply in Supabase SQL Editor only after reviewing privacy, retention and local legal requirements.
begin;
create extension if not exists pgcrypto;

create table if not exists public.evidence_reports (
 id uuid primary key default gen_random_uuid(),
 platform text not null check(platform in ('微博','抖音','小红书','其他')),
 content_url text not null check(content_url ~* '^https?://'),
 category text not null check(char_length(category) between 1 and 100),
 description text not null check(char_length(description) between 10 and 2000),
 source_note text check(source_note is null or char_length(source_note)<=500),
 status text not null default 'pending' check(status in ('pending','needs_more_info','verified','rejected','removed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewer_id uuid references auth.users(id) on delete set null
);
alter table public.evidence_reports add column if not exists updated_at timestamptz not null default now();

create table if not exists public.review_audit_log (
 id bigint generated always as identity primary key,
 report_id uuid not null references public.evidence_reports(id) on delete cascade,
 actor_id uuid references auth.users(id) on delete set null,
 old_status text,
 new_status text not null,
 reason text,
 created_at timestamptz not null default now()
);

alter table public.evidence_reports enable row level security;
alter table public.review_audit_log enable row level security;

-- Admin claim must be assigned only by a trusted Supabase owner/server process.
create or replace function public.is_star_guard_admin()
returns boolean language sql stable security definer set search_path=''
as $$ select coalesce((auth.jwt()->'app_metadata'->>'star_guard_role')='admin',false); $$;
revoke all on function public.is_star_guard_admin() from public, anon;
grant execute on function public.is_star_guard_admin() to authenticated;

-- Remove any permissive policies from the earlier prototype schema.
drop policy if exists "public can submit pending reports" on public.evidence_reports;
drop policy if exists "public can read verified reports" on public.evidence_reports;
drop policy if exists "admins can read all reports" on public.evidence_reports;
drop policy if exists "admins can update reports" on public.evidence_reports;
drop policy if exists "public can submit reports" on public.evidence_reports;
drop policy if exists "admins can read reports" on public.evidence_reports;
drop policy if exists "admins can update reports" on public.evidence_reports;
drop policy if exists "admins can read audit log" on public.review_audit_log;

create policy "public can submit pending reports"
on public.evidence_reports for insert to anon, authenticated
with check(status='pending' and reviewer_id is null and reviewed_at is null);
create policy "admins can read reports"
on public.evidence_reports for select to authenticated
using(public.is_star_guard_admin());
create policy "admins can update reports"
on public.evidence_reports for update to authenticated
using(public.is_star_guard_admin())
with check(public.is_star_guard_admin());
create policy "admins can read audit log"
on public.review_audit_log for select to authenticated
using(public.is_star_guard_admin());

-- Explicit grants: no public reads, no public updates/deletes, no audit-log writes.
revoke all on public.evidence_reports from anon, authenticated;
grant insert(platform,content_url,category,description,source_note) on public.evidence_reports to anon, authenticated;
grant select on public.evidence_reports to authenticated;
grant update(status) on public.evidence_reports to authenticated;
revoke all on public.review_audit_log from anon, authenticated;
grant select on public.review_audit_log to authenticated;

create or replace function public.star_guard_touch_updated_at()
returns trigger language plpgsql set search_path=''
as $$ begin new.updated_at=now(); return new; end; $$;
drop trigger if exists evidence_reports_touch_updated_at on public.evidence_reports;
create trigger evidence_reports_touch_updated_at before update on public.evidence_reports
for each row execute function public.star_guard_touch_updated_at();

create or replace function public.star_guard_audit_review()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if old.status is distinct from new.status then
  new.reviewed_at=now();
  new.reviewer_id=auth.uid();
  insert into public.review_audit_log(report_id,actor_id,old_status,new_status)
  values(new.id,auth.uid(),old.status,new.status);
 end if;
 return new;
end;
$$;
drop trigger if exists evidence_reports_audit_review on public.evidence_reports;
create trigger evidence_reports_audit_review before update on public.evidence_reports
for each row execute function public.star_guard_audit_review();

-- Optional private evidence bucket. Evidence upload is deliberately admin-only for now.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('star-guard-evidence','star-guard-evidence',false,5242880,
 array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "admins read evidence files" on storage.objects;
create policy "admins read evidence files" on storage.objects for select to authenticated
using(bucket_id='star-guard-evidence' and public.is_star_guard_admin());
drop policy if exists "admins upload evidence files" on storage.objects;
create policy "admins upload evidence files" on storage.objects for insert to authenticated
with check(bucket_id='star-guard-evidence' and public.is_star_guard_admin());
commit;

-- After creating your admin in Supabase Authentication, run separately:
-- update auth.users
-- set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||'{"star_guard_role":"admin"}'::jsonb
-- where email='YOUR_ADMIN_EMAIL';
-- Sign out and back in to refresh the JWT. Never set this claim from client-side user_metadata.
--
-- Public read/archive is intentionally disabled. Build a privacy-reviewed, minimal public view/API later.
-- Before production, add CAPTCHA/Turnstile, server-side rate limits, URL abuse controls,
-- deletion/appeal workflow, retention policy, backups and monitoring.
