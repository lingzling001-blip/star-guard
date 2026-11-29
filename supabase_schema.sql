-- Star Guard production starter schema for Supabase.
-- Review this migration and applicable privacy/legal requirements before production use.
create extension if not exists pgcrypto;

create table if not exists public.evidence_reports (
  id uuid primary key default gen_random_uuid(),
  platform text not null check (platform in ('微博','抖音','小红书','其他')),
  content_url text not null check (content_url ~* '^https?://'),
  category text not null check (char_length(category) between 1 and 100),
  description text not null check (char_length(description) between 10 and 2000),
  source_note text check (source_note is null or char_length(source_note) <= 500),
  status text not null default 'pending'
    check (status in ('pending','needs_more_info','verified','rejected','removed')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id)
);

create table if not exists public.review_audit_log (
  id bigint generated always as identity primary key,
  report_id uuid not null references public.evidence_reports(id) on delete cascade,
  actor_id uuid references auth.users(id),
  old_status text,
  new_status text not null,
  reason text,
  created_at timestamptz not null default now()
);

alter table public.evidence_reports enable row level security;
alter table public.review_audit_log enable row level security;

-- Admins are users whose app_metadata.role is set to "admin" by a trusted
-- Supabase server-side admin process. Never set this from client-side user_metadata.
create or replace function public.is_star_guard_admin()
returns boolean language sql stable security definer
set search_path = ''
as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin', false);
$$;

revoke all on function public.is_star_guard_admin() from public;
grant execute on function public.is_star_guard_admin() to authenticated;

-- Public visitors may submit a new pending report, but cannot read submissions.
grant usage on schema public to anon, authenticated;
grant insert (platform, content_url, category, description, source_note)
  on public.evidence_reports to anon, authenticated;
grant select, update on public.evidence_reports to authenticated;
grant select on public.review_audit_log to authenticated;

drop policy if exists "public can submit pending reports" on public.evidence_reports;
create policy "public can submit pending reports"
on public.evidence_reports for insert to anon, authenticated
with check (status = 'pending' and reviewer_id is null and reviewed_at is null);

drop policy if exists "public can read verified reports" on public.evidence_reports;
create policy "public can read verified reports"
on public.evidence_reports for select to anon, authenticated
using (status = 'verified');

drop policy if exists "admins can read all reports" on public.evidence_reports;
create policy "admins can read all reports"
on public.evidence_reports for select to authenticated
using (public.is_star_guard_admin());

drop policy if exists "admins can update reports" on public.evidence_reports;
create policy "admins can update reports"
on public.evidence_reports for update to authenticated
using (public.is_star_guard_admin())
with check (public.is_star_guard_admin());

drop policy if exists "admins can read audit log" on public.review_audit_log;
create policy "admins can read audit log"
on public.review_audit_log for select to authenticated
using (public.is_star_guard_admin());

create or replace function public.log_star_guard_review()
returns trigger language plpgsql security definer
set search_path = ''
as $$
begin
  if old.status is distinct from new.status then
    new.reviewed_at := now();
    new.reviewer_id := auth.uid();
    insert into public.review_audit_log(report_id, actor_id, old_status, new_status)
    values (new.id, auth.uid(), old.status, new.status);
  end if;
  return new;
end;
$$;

drop trigger if exists evidence_reports_review_audit on public.evidence_reports;
create trigger evidence_reports_review_audit
before update on public.evidence_reports
for each row execute function public.log_star_guard_review();

-- Keep internal audit log append-only for application roles.
revoke insert, update, delete, truncate on public.review_audit_log from anon, authenticated;
