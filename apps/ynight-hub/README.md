## 产品介绍

> 最新配置包为 `2.0.0`，适配上游后端 `backend-v2.0.0` 的规范配置；`1.0.0` 与 `1.1.0` 保留用于旧实例和配置对照。主镜像继续使用 `latest`，并保留 What's Up Docker（WUD）自动更新。新版编排不再包含 Elasticsearch。操作前请备份安装目录、MySQL 和仍需保留的历史日志；本次尚未完成容器或 1Panel 实机验证。

YNight Hub 的后端服务，提供业务接口、登录认证、Redis、MySQL 持久化及 Cloudflare R2 / Oracle Cloud 对象存储。新版 API 请求日志写入 MySQL `api_logs` 表。

## 2.0.0 的主要变化

- **移除 Elasticsearch 容器**及 `ES_*`、`PANEL_ES_PASSWORD` 配置。API 日志改存 MySQL，旧 Elasticsearch 日志不会自动导入，请在升级前导出仍需保留的历史记录。
- **使用规范连接串**：新版后端只读取 `DATABASE_URL` 和 `REDIS_URL`，不再读取旧 `DB_MYSQL_*`、`REDIS_HOST`、`REDIS_PORT`、`REDIS_DB`、`REDIS_PASSWORD`。安装表单直接填写两个连接串；旧实例升级时，脚本会从原有表单参数自动转换并保留原参数供回退。
- **业务变量更新**：`TVBOX_API` 更名为 `TVBOX_API_KEY`，新增可选的 `TVBOX_BASE_URL`；`DEFAULT_OSS_PROVIDER` 改为图床专用的 `TUCHUANG_OSS_PROVIDER`（`r2` 或 `oci`），补齐 OCI 配置和两种存储的 HTTPS 公开访问地址。
- **登录与权限不兼容旧版**：新前端通过 RSA 公钥接口提交 `encryptedPassword`，后端只验证 Argon2id 密码；旧角色菜单分配接口及 Supabase 配置已移除。请先升级/部署匹配的新前端，并按上游文档处理仍需使用的旧格式账号。
- 删除旧版示例中后端已不使用的 `REDIS_TTL`、Bark 和 Supabase 配置；保留 JWT、`SAFE_TOKEN`、aria2 等实际使用的参数。

## 安装与数据库准备

1. 先准备可访问的 MySQL 和 Redis。**新版安装表单不再关联 1Panel 服务，也不会自动创建数据库和账号**；请提前创建目标数据库及有适当权限的账号。新版后端没有等待数据库就绪的重试编排，请确保依赖服务正常运行。
2. 在安装表单直接填写：
   - `DATABASE_URL=mysql://用户:密码@主机:端口/库名`
   - `REDIS_URL=redis://:密码@主机:端口/库号`；无密码时也必须保留密码前的冒号，例如 `redis://:@redis:6379/0`。
   用户名、密码和库名中的保留字符须使用 URL 百分号编码，例如 `@` 写作 `%40`。
3. 安装前可在本地包的 `2.0.0/conf/app.env.example` 填写业务参数；初始化脚本会复制为实际 `conf/app.env` 并生成 JWT 密钥。已生成的 JWT 在重建和升级时保留。修改该文件后需要在 1Panel 中**重建**应用，仅重启容器不会重新加载 `env_file`。
4. **数据库准备是启动新版前的必需步骤**，本包的脚本不会代替你执行数据库写入迁移：
   - 已有数据库：先按上游 [PR16–PR21 MySQL 切换指南](https://github.com/YNightFZQ/ynight-hub/blob/backend-v2.0.0/apps/server/docs/CUTOVER.md) 做只读盘点，核对迁移历史、API Key 外键、密码格式和 `api_logs` 表；确认无阻断项且备份可恢复后，使用相同版本源码执行 `NODE_ENV=production pnpm exec ts-node scripts/migrate-cutover.ts --apply --database=<精确库名>`。不要在已有库上同步表结构或直接重放全部迁移。
   - 新建空库：按上游 [空库初始化说明](https://github.com/YNightFZQ/ynight-hub/blob/backend-v2.0.0/apps/server/docs/ROLE_MENU_CLEANUP.md#starting-a-new-installation)，在已安装依赖的上游源码 `apps/server` 中执行 `node_modules/.bin/ts-node scripts/initialize-empty-database.ts --database=<空库名>`。如需要管理员，再设置 `SEED_ADMIN_PASSWORD` 并执行 seed。
5. 镜像为生产精简运行镜像，不包含上游 TypeScript 维护脚本或源码；上述数据库操作需在上游源码工作区完成。维护脚本读取相同的 `DATABASE_URL`，应使用实际生产连接配置并明确 `NODE_ENV=production`。
6. 服务默认仅监听宿主机 `127.0.0.1:3003`（端口可在安装时修改）；公网访问通过 1Panel/OpenResty 配置反向代理。后端只加入 `1panel-network`。

## 配置说明

- 表单中的 `DATABASE_URL`、`REDIS_URL` 通过 1Panel 的 `.env` 和 Compose `env_file` 原样传入后端。MySQL 支持默认端口，Redis 支持 `rediss://`、ACL 用户名、IPv6 和库号；Redis 不允许查询参数或片段。MySQL 唯一允许的查询参数为 `?ssl-mode=REQUIRED`，要求 TLS 加密但不验证服务端证书或主机名。
- 也可在 `conf/app.env` 设置同名连接串，其值优先于 `.env`；修改后必须重建容器。新版使用 Node 的 `fetch` 请求 `/api/health` 做健康检查，只验证 HTTP 服务存活，不代表 MySQL/Redis 已就绪。
- 图床使用 `TUCHUANG_OSS_PROVIDER` 选择 `r2` 或 `oci`，复用对应的 `R2_OSS_*` / `OCI_OSS_*` 配置。图床公开直链必须配置 HTTPS 的 `*_PUBLIC_BASE_URL`；缺少图床配置不会阻止其他服务启动。OCI 使用客户密钥（Customer Secret Key），不是 API 签名密钥。
- `ARIA_DOWNLOAD_DIR` 是 aria2 容器内的绝对路径，必须与 aria2 实际配置一致，后端启动时强制校验；它不会给本应用挂载下载目录。
- 1Panel 的 `.env` 保存 `DATABASE_URL`、`REDIS_URL` 和端口参数，`conf/app.env` 保存 JWT、存储和业务令牌；请限制这两个文件的访问权限。`SEED_ADMIN_PASSWORD` 仅在初始化管理员时临时设置，完成后建议清空。

## 从旧配置包升级

1. 停止应用写入，备份完整安装目录到实例目录之外，备份 MySQL 并验证恢复；导出旧 Elasticsearch 历史日志。确保匹配的新前端已部署，并处理旧密码账号。
2. 按上游切换指南完成已有库的受控迁移，再执行 1Panel 的配置包升级。`upgrade.sh` 会保留 JWT 和业务配置、把旧 `TVBOX_API` 改名为 `TVBOX_API_KEY`，并幂等补充 OCI 与 seed 变量；缺少规范连接串时会从旧 MySQL/Redis 表单参数转换（密码等特殊字符做 URL 编码）。旧参数保留供回退。脚本**不会**执行数据库迁移或删除旧数据。
3. 新版 Compose 不再声明 Elasticsearch，重建后旧 Elasticsearch 容器会由编排移除，旧 `elasticsearch-data` 数据卷不会主动删除。确认不再需要历史日志后，才手动清理旧卷。
4. 升级后检查 `.env` 中的 MySQL/Redis 参数和 `conf/app.env` 中的 R2/OCI、TVBox、aria2 参数。1Panel 同步应用商店本身不会更新已安装实例。
5. 更早的 `latest` 配置目录实例仍建议先完整备份，再新建 `2.0.0` 实例恢复数据；不要直接卸载旧实例，以免连带删除安装目录。跨版本入口由 `crossVersionUpdate: true` 保留，不代表数据库和前端可以跳过迁移。

## 自动更新（What's Up Docker）

`app` 服务继续保留以下标签，主镜像仍为 `ghcr.io/ynightfzq/ynight-hub/server:latest`：

```yaml
wud.watch: 'true'
wud.watch.digest: 'true'
wud.tag.include: '^latest$'
wud.trigger.docker.autoupdate.enabled: 'true'
```

前提是宿主机已安装本商店的 `whats-up-docker` 应用（触发器名 `docker.autoupdate`）。WUD 比较 `latest` 的 digest，发现更新后拉取镜像并重建 `app`，期间有短暂中断。

**WUD 只重建容器，不升级配置包、不执行数据库迁移，也不会先核对新版配置要求。** 每次后端发布可能包含需要手工完成的数据库或环境变更；启用自动更新即接受这一运维约束。升级前请阅读对应 `backend-v*` 发布说明并备份 MySQL 和 `conf/app.env`。

### 私有镜像需要凭据

`ghcr.io/ynightfzq/ynight-hub/server` 是**私有** GHCR 仓库。宿主机的 `docker login ghcr.io` 只解决 Docker 拉取；WUD 查询更新使用自己的 registry API，不读取 Docker 凭据文件。需在 `whats-up-docker` 安装表单中同时填写：

| 表单字段 | 填写内容 |
| --- | --- |
| 私有 GHCR 用户名 | GitHub 账号名 |
| 私有 GHCR 令牌 | classic PAT（`ghp_...`），勾选 `read:packages` |

两项留空或只填一项时，本应用的私有镜像无法被 WUD 正确监控；公开镜像监控不受影响。WUD 最终重建容器、拉取镜像时仍使用宿主机的 Docker 登录凭据。
