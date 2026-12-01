# 星光守护站 3.0：微博智能轮博平台架构

状态：设计基线（不是已上线功能）
目标：面向公开用户的微博协作与轮博辅助产品；优先采用个人开发者可行的官方接入路径。

## 1. 产品范围

### 用户能力
- 用户注册、登录、个人资料与隐私设置。
- 创建/加入轮博任务；粘贴公开微博链接；查看任务说明、时间窗与参与要求。
- AI 辅助生成多种原创表达建议；用户自行编辑，不要求复制相同文案。
- 任务提醒、参与者自愿签到、公开数据记录、任务统计。
- 用户可连接/断开自己的微博账号，查看授权状态和撤销授权。
- 没有获批写入权限时，使用官方微博页面完成操作，回站后自愿登记。

### 自动化边界
- 可自动化：任务创建、排程、提醒、文案草拟、去重校验、公开数据统计（仅使用获准接口/合规来源）。
- 写入操作：仅在微博明确开放对应接口、服务套餐允许、应用获准用于该场景且用户逐次明确确认时，才考虑调用。
- 不实现无人值守批量转发、刷热度/冲榜、重复互动、账号池、共享密码/Cookie、验证码绕过、伪造参与记录。
- 不承诺热转排名或曝光效果。参与数、转发量等只能作为观察数据，不可伪装成官方排名。

## 2. 微博官方能力核验

微博官方 weibo-cli 使用手册说明：
- 调用前须完成开发者认证，并开通体验服务或正式积分服务。
- CLI 使用 OAuth 登录；可通过 weibo-cli doctor 检查认证/服务状态。
- weibo-cli commands list --available 用于发现当前账号可用命令；commands show <命令> 用于核对参数和套餐。
- 体验服务为 7 天，每账号一次；读取接口通常每接口 5 次、写入接口通常每接口 3 次，实际以控制台显示为准。
- 正式服务按接口扣积分；官方手册说明 POST 写入类接口总频次另有限制。
- 官方手册提醒保护 Token/刷新令牌，不要提交到仓库；写操作建议人工确认。
- CLI 能力可被 Agent 在用户授权范围内调用，但不代表第三方网站已获批将 CLI 作为多租户转发后端。

官方入口：https://open.weibo.com/cli/quickstart

### 上线前必须验证
1. 个人开发者认证是否已通过。
2. 当前账号体验/正式服务是否开通。
3. commands list --available 中是否存在转发命令。
4. commands show 对应命令是否允许转发目标微博、是否支持用户授权账号、参数和限制是什么。
5. 微博书面条款/平台支持是否允许把该能力集成进公开多用户 SaaS；个人 CLI 权限不能自动推定为 SaaS 再授权。
6. 若平台不批准公共网站多用户接入，保留“任务协作 + 官方页面跳转 + 自愿签到”模式。

## 3. 目标架构（公开用户规模）

### 前端
- GitHub Pages 仅托管静态前端。
- Supabase Auth：用户注册、登录、会话。
- 轮博任务、参与、账号连接状态、通知和统计均通过受保护的 Edge Functions 访问。
- 不在浏览器 localStorage 保存平台 access_token / refresh_token / client_secret。
- 不把服务端密钥、服务角色密钥或平台令牌放进 GitHub 仓库。

### Supabase
- Postgres：任务、参与关系、平台连接元数据、审计记录。
- Edge Functions：微博 OAuth 回调、令牌刷新/撤销、任务 API、获准的微博 API 代理。
- Secrets：微博应用密钥、加密密钥；仅服务端可读。
- RLS：用户只能查看/修改自己的连接和参与记录；任务公开字段按产品规则开放；管理权限与普通用户严格分离。
- 令牌加密：服务端 envelope encryption；密钥独立于数据库；日志严禁输出令牌。
- 可靠性：异步队列、幂等键、退避重试、死信队列、每用户/每应用限流、成本与调用额度监控。

### 多租户账号授权
- 每个用户通过微博官方 OAuth 授权自己的微博身份。
- 保存平台 user id、scope、过期时间、加密令牌和授权状态。
- 提供“断开微博账号/撤销授权”入口；断开时删除或吊销令牌。
- 用户不得提交微博密码、短信验证码、Cookie；站点不做代理登录。
- 必须确认微博允许该 OAuth 客户端及对应用途面向公众提供服务。CLI 本机授权不能直接当作网站 OAuth 回调。

## 4. 数据模型建议

- profiles: id = auth.users.id, display_name, created_at
- weibo_connections: id, user_id, platform_uid, scopes, encrypted_access_token, encrypted_refresh_token, expires_at, status, created_at, revoked_at
- rotation_campaigns: id, owner_id, title, target_url, target_weibo_id, description, starts_at, ends_at, visibility, status, created_at
- rotation_members: id, campaign_id, user_id, status, joined_at, completed_at; unique(campaign_id,user_id)
- copy_suggestions: id, campaign_id, author_id, text, created_at; 用户可编辑，避免强制相同文案
- operation_intents: id, campaign_id, user_id, action, target_id, confirmation_at, status, idempotency_key; 仅在获批 API 后使用
- operation_audit: id, user_id, campaign_id, action, result_code, provider_request_id, created_at; 不存令牌或不必要的个人敏感数据
- public_metrics_snapshots: campaign_id, captured_at, repost_count 等获准公开指标

关键约束：weibo_connections.user_id 必须等于当前 Supabase 用户；用户只能对自己的连接发起操作；任何写操作必须有明确用户确认记录和幂等键。

## 5. 分阶段实施

### Phase 0 — 权限验证（先做）
- 用户在自己的电脑上安装并登录官方 CLI。
- 运行 weibo-cli doctor。
- 运行 weibo-cli commands list --available。
- 找到 repost/转发命令后运行 weibo-cli commands show <实际命令名>。
- 只分享命令名称、参数说明、权限/套餐提示和错误信息；绝不分享 access token、refresh token、授权码或终端完整敏感日志。
- 向微博平台确认：个人开发者 CLI 转发权限能否用于公开多用户网站、是否有正式 OAuth/API 接入及产品审核要求。

### Phase 1 — 安全的公开协作 MVP
- Supabase Auth 注册登录。
- 任务云端同步、加入/退出、提醒、原创文案草拟、用户自愿签到。
- RLS 与审计日志。
- 官方微博页面回退链接。
- 暂不自动调用写入接口。

### Phase 2 — 正式用户 OAuth
- 只有微博批准公开多用户应用接入后才做。
- OAuth 回调、scope 最小化、令牌加密存储、撤销授权。
- 测试账号隔离、令牌轮换、账号断开和数据删除。

### Phase 3 — 获批的转发操作
- 仅对官方明确允许的目标与接口开放。
- 用户查看目标、文案、账号后逐次确认。
- 采用队列、幂等、每用户限流、审计和失败回退。
- 不做批量刷量或无人值守循环。

### Phase 4 — 规模化
- 压测与容量规划；队列分区、速率限制、告警、备份恢复。
- 透明显示数据来源、采集时间和指标限制。
- 用户举报滥用、封禁违规任务、申诉和隐私删除流程。

## 6. 当前已知限制与下一步

当前网站此前新增的轮博任务页面使用浏览器 localStorage，仅本机可见，不是多人云端系统；不可将它描述为已完成云同步或真实转发。

下一步首先核验个人 CLI 当前账号的可用命令与服务权限，再向微博确认公共 SaaS 多用户使用许可。确认前只建设安全的协作 MVP，不接入共享 CLI 凭证，也不把 CLI token 上传到 Supabase。
