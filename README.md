# 星光守护站 · Star Guard

当前仓库包含静态前端、Supabase 数据库结构和公开投稿 Edge Function。

## 当前后端架构
- GitHub Pages：静态网站前端。
- Supabase Auth：管理员邮箱/密码登录。
- Supabase Postgres：线索数据、审核状态和审核日志。
- Supabase Edge Function：公开投稿入口，服务端校验、Turnstile 验证和每 IP 每小时最多 5 次限流。
- Cloudflare Turnstile：反自动化验证。
- Supabase Storage：私有证据 bucket（当前仅管理员可访问）。

## 必须由站点所有者完成的一次性配置
代码已提交，但尚未连接到真实 Supabase 项目。需要你自己的 Supabase 和 Cloudflare 配置；不要把密钥发在聊天或提交到 GitHub。

### 1. 创建 Supabase 项目
在 https://supabase.com/dashboard 创建项目，然后打开 SQL Editor，完整执行仓库中的 `supabase_schema.sql`。

### 2. 创建 Cloudflare Turnstile
在 https://dash.cloudflare.com/ 创建 Turnstile widget，把允许域名设为 `lingzling001-blip.github.io`，记录 Site Key 和 Secret Key。

### 3. 配置前端公开参数
编辑 `supabase-config.js`，填入 `SUPABASE_URL`、`SUPABASE_ANON_KEY`（Publishable/anon key）和 `TURNSTILE_SITE_KEY`。
这里只能放公开客户端 key。绝对不要放 service_role key、数据库密码或 Turnstile Secret Key。

### 4. 部署投稿 Edge Function
安装 Supabase CLI 并登录，在仓库目录执行：

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase secrets set TURNSTILE_SECRET_KEY=YOUR_TURNSTILE_SECRET RATE_LIMIT_PEPPER=YOUR_LONG_RANDOM_SECRET ALLOWED_ORIGIN=https://lingzling001-blip.github.io
supabase functions deploy submit-report --no-verify-jwt
```

Supabase 平台会自动提供 `SUPABASE_URL` 和服务端数据库密钥（旧版 `SUPABASE_SERVICE_ROLE_KEY`，或新版 `SUPABASE_SECRET_KEYS`）。不要尝试用 `supabase secrets set` 创建任何 `SUPABASE_` 前缀变量；该前缀由平台保留。Edge Function 只在服务器端读取这些自动注入的密钥，绝不能放进前端。你只需要手动设置上面命令中的三个自定义变量。

#### Turnstile 密钥排错
- Cloudflare 的 Site Key 是公开值，放在 `supabase-config.js` 的 `TURNSTILE_SITE_KEY`。
- Cloudflare 的 Secret Key 是私密值，只放在 Supabase Edge Function Secrets 的 `TURNSTILE_SECRET_KEY`。
- 两者不能互换。若函数日志出现 `invalid-input-secret`，请在 Cloudflare 对应的 Turnstile widget 中复制 Secret Key，并在 Supabase 项目中编辑 `TURNSTILE_SECRET_KEY` 的值后保存；无需重新部署函数。
- 切勿把 Secret Key、service-role/secret key 发到聊天或提交到 GitHub。

### 5. 创建管理员账号
在 Supabase Dashboard → Authentication → Users 中邀请或创建管理员账号。然后在 SQL Editor 执行下面语句，把邮箱替换为你的管理员邮箱：

```sql
update auth.users
set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
  || '{"star_guard_role":"admin"}'::jsonb
where email = 'YOUR_ADMIN_EMAIL';
```

退出并重新登录网站后台，让新 JWT 带上管理员角色。只有 `app_metadata.star_guard_role=admin` 的账号可以查看线索和审核日志。

## 上线前检查
- GitHub Pages 部署完成后，打开网站测试 Turnstile 是否显示。
- 用无痕窗口提交一条测试线索；应在 Supabase `evidence_reports` 表中出现 `pending` 记录。
- 用管理员账号登录审核工作台，测试状态更新和 `review_audit_log` 自动记录。
- 普通账号应无法查看后台数据；匿名用户也不能直接读取数据库。
- 检查 Supabase Auth 密码策略、备份、日志、告警和项目地区/数据跨境要求。
- 建立隐私政策、数据保留期限、删除/申诉渠道及内容治理流程。

## 重要限制
1. 当前公开档案列表没有开放公共数据库读取，避免未经筛选的提交内容被公开。后续应另建只返回最少必要字段的安全视图或 API。
2. 附件上传没有开放给投稿者；私有 bucket 仅管理员可访问。不要让用户上传身份证件、住址、私信等敏感资料。
3. URL 仅被格式校验并作为证据来源记录；系统不会抓取、验证或自动举报链接内容。
4. 不组织批量举报、骚扰、曝光私人身份或针对正常批评的恶意举报。
5. 这是后端起步实现，不代表完成了独立安全审计。正式承载真实用户数据前，应做渗透测试、隐私评估和法律审查。