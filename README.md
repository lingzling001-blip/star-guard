# 星光守护站 MVP 起步包

## 包含内容
- `index.html`：黑金风格公开网站原型，可本地打开体验。
- `supabase_schema.sql`：证据线索、附件、审核日志和管理员表的初始结构草案。

## 当前原型的限制
1. 表单数据仅保存在当前浏览器 localStorage，不会上传服务器。
2. “审核工作台”只是本地演示，不具备真实身份验证或管理员权限保护。
3. 没有自动抓取微博、抖音或小红书内容。
4. 举报按钮不会替用户向平台提交投诉；用户需自行进入平台官方渠道。
5. 请勿把前端原型直接当作生产环境部署。

## 正式上线前必须完成
- 建立 Supabase 项目，执行并审查 SQL。
- 使用服务端 API / Supabase Edge Function 接收投稿；不要把 service-role key 放进浏览器。
- 增加管理员身份认证、RLS 策略、速率限制、验证码、恶意文件扫描和审计日志。
- 证据附件使用私有 Storage bucket，限制类型和大小，生成短时签名链接。
- 增加隐私政策、内容规则、投诉/申诉/删除入口、保存期限和数据处理说明。
- 只有在取得平台许可和必要授权后，才接入对应开放接口；不得绕过登录、验证码、访问控制或平台反爬机制。

## 官方平台资料入口
- 微博开放平台：https://open.weibo.com/
- 微博人身权益投诉：https://service.account.weibo.com/rights/person
- 抖音开放平台：https://open.douyin.com/
- 抖音侵权举报指引：https://sf3-cdn-tos.douyinstatic.com/obj/ies-hotsoon-draft/douyin_agreement/c19de4c3-1288-4136-a606-f876475ed3c0.html
- 小红书开放平台：https://openaccount.xiaohongshu.com/docs/api-reference
- 小红书权利保护中心：https://ipp.xiaohongshu.com/pro

## 建议的上线架构
浏览器前端 -> 服务端校验 / Edge Function -> Supabase Postgres + 私有 Storage
后台管理员 -> 身份认证 -> 审核状态变更 -> 审计日志

## 内容治理原则
仅针对具体公开内容进行核验，不按观点或粉丝立场给账号贴“黑粉”标签；不公开私人身份信息；不组织批量举报、骚扰、刷量或站外限流。对争议内容提供来源、上下文、申诉与纠错机制。
