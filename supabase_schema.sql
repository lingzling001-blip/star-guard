-- 星光守护站：Supabase 初始数据结构（草案）
-- 生产环境请先由开发者审核 RLS、隐私政策、保留期限和适用法律。
create extension if not exists pgcrypto;

create table if not exists public.evidence_reports (
  id uuid primary key default gen_random_uuid(),
  platform text not null check (platform in ('微博','抖音','小红书')),
  content_url text not null,
  category text not null,
  description text not null,
  source_note text,
  status text not null default 'pending'
    check (status in ('pending','needs_more_info','verified','rejected','removed')),
  submitter_contact text, -- 可空；如收集，必须单独告知用途和保留期限
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id)
);

create table if not exists public.evidence_files (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.evidence_reports(id) on delete cascade,
  storage_path text not null,
  file_sha256 text,
  captured_at timestamptz,
  source_description text,
  created_at timestamptz not null default now()
);

create table if not exists public.review_audit_log (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.evidence_reports(id) on delete cascade,
  actor_id uuid references auth.users(id),
  action text not null,
  reason text,
  created_at timestamptz not null default now()
);

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.evidence_reports enable row level security;
alter table public.evidence_files enable row level security;
alter table public.review_audit_log enable row level security;
alter table public.admin_users enable row level security;

-- 不开放匿名读取或直接写入。正式产品应通过 Edge Function / 后端服务
-- 校验链接、限速、反垃圾、文件类型、隐私字段后写入。
-- 管理员读取/审核策略也应在部署前按实际管理员角色补齐。
