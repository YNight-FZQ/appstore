# What's Up Docker（WUD）

WUD 是独立的容器镜像更新监控与自动化工具，不依赖 Watchtower。它通过 watcher 读取 Docker 容器信息并查询镜像仓库，比较可用的标签或镜像摘要；触发器负责通知、手动操作或自动更新。Web 页面展示容器和更新状态，并允许对已配置更新触发器的容器发起手动操作。

本应用包当前版本 `9.10.1` 使用上游 `getwud/wud:9.10.1`，上游支持 amd64 / arm64，容器内部端口为 3000，数据使用 SQLite，存储在 `/store`。上游许可证为 MIT，官方图标和许可证随包保留。

版本目录 `9.10.1` 与上游镜像版本一致；旧目录 `9.8.0`（固定上游镜像编号的原始包）仍保留，供新旧配置对比和回退参考。此前使用的本地配置包编号 `1.0.0`（`latest` 镜像、自更新和 `ghcr.local` 实例名）已删除，本版本改为使用截图约定中的 `ghcr.private` 实例名，并增加每 30 分钟检测一次的 watcher 计划。

## 安装

将本应用目录放入目标面板安装目录的 `1panel/resource/apps/local/whats-up-docker`，同步本地应用，选择 `9.10.1`。需要已有 `1panel-network` 网络。

安装时设置 HTTP 端口、管理员用户名和强密码。默认宿主机地址为 `127.0.0.1:3800`；最终绑定地址还需核对 1Panel 高级设置。在宿主机访问 `http://127.0.0.1:3800`，或从可信网络通过带 HTTPS 和访问控制的反向代理访问。容器反代在相同网络时可使用 `http://<实际容器名>:3000`。

初次启动时由表单创建管理员。**环境变量会在每次启动时更新同名管理员凭据**；如需修改该管理员密码，在 1Panel 应用参数中修改并重建容器，不要只在 WUD 页面修改后忘记同步参数。密码保存在安装实例的 `.env` 中，限制对该文件的访问。

## 监控和自动更新

WUD 默认发现并监控本机运行中的容器。此包自身通过 `wud.watch: 'false'` 排除，避免自更新重建容器后与固定版本 Compose 产生不一致；是否发现更新取决于镜像仓库和标签；私有镜像需要另行配置对应仓库的身份认证。

本包注册名为 `docker.autoupdate` 的 Docker 更新触发器，启用自动执行，但 `INCLUDEBYDEFAULT=false`，所以**默认不会自动更新任何其他容器**。要让某个容器自动更新，在该目标服务的 Compose 中添加并重建该目标容器：

```yaml
labels:
  wud.trigger.docker.autoupdate.enabled: "true"
```

只要原有标签存在，请将此项合并进去。WUD 的 Docker 触发器会在检测到更新时拉取镜像并重建目标容器，产生短暂中断；它使用 Docker 接口操作容器，不会同步 1Panel 应用商店的版本目录，也不负责替你完成数据库迁移。对 1Panel 管理的应用，应先备份并验证该应用的重建和回滚方式。

WUD 页面可查看和筛选容器、更新状态，并对已配置可用更新触发器的容器手动操作；它并不保证可以在页面中直接为 Docker 容器永久添加或移除上述标签。需在目标容器的 Compose 中修改标签并重建，选择才会持续生效。

如需排除某个容器的监控，可设置 `wud.watch: "false"`。WUD 标签与 Watchtower 的 `com.centurylinklabs.watchtower.enable` 是不同体系，互不影响；不要对同一容器同时启用两个更新器，否则会并发重建。

### 检测频率

WUD 默认的 watcher 检查计划是每小时整点（`0 * * * *`）。本包在 Compose 中设置了：

```yaml
environment:
  WUD_WATCHER_LOCAL_CRON: '*/30 * * * *'
```

即每 30 分钟检查一次（`:00` 和 `:30`）。WUD 还会为计划任务加 0 到 60 秒的随机抖动（`JITTER` 默认 `60000` 毫秒），实际触发时间可能略晚于整点和半点。需要更高或更低频率时，在 1Panel 的「应用参数 → 编辑 compose」中修改这一项并重建容器。

WUD 查询 Docker Hub 时摘要监控默认关闭，需要容器标签显式开启 `wud.watch.digest: 'true'`；公开镜像的摘要和标签检查会消耗 Docker Hub 拉取配额，提高检查频率时请留意配额。

### 本商店中以 `latest` 镜像运行的应用

以下应用使用浮动的 `latest` 标签，WUD 必须比对镜像 digest 才能发现更新，因此仅加 `wud.trigger.docker.autoupdate.enabled` 是不够的。它们自各自 `1.1.0` 配置包起已内置完整的四个标签：

| 应用 | 版本 | 镜像公开性 |
| --- | --- | --- |
| `freellmapi` | `1.1.0` | 公开 |
| `qoder2api-hub` | `1.1.0` | 公开 |
| `subconverter` | `1.1.0` | 公开 |
| `tavily-proxy` | `1.1.0` | 公开 |
| `ynight-hub` | `1.1.0` | **私有**，需为 WUD 配置 GHCR 凭证 |

```yaml
labels:
  wud.watch: 'true'
  wud.watch.digest: 'true'
  wud.tag.include: '^latest$'
  wud.trigger.docker.autoupdate.enabled: 'true'
```

`wud.tag.include` 用于把候选标签限定为目标标签：WUD 5.7.1 起对非语义化标签会按字母倒序挑选「最高」标签作为更新候选，不加过滤可能把其他标签误判为更新。

### 私有 GHCR 镜像认证

对于私有仓库（如 `ynight-hub`），宿主机上的 `docker login ghcr.io` 只解决 Docker 拉取；WUD 查询更新走自己的 registry 模块，不读取 Docker 凭据文件，必须在 WUD 中单独配置。

凭证在**安装表单**中填写，对应的两个字段都可以留空：

| 表单字段 | 对应环境变量 | 说明 |
| --- | --- | --- |
| 私有 GHCR 用户名 | `WUD_REGISTRY_GHCR_PRIVATE_USERNAME` | GitHub 用户名 |
| 私有 GHCR 令牌 | `WUD_REGISTRY_GHCR_PRIVATE_TOKEN` | classic PAT，勾选 `read:packages` |

表单值由 1Panel 写入实例目录的 `.env`，Compose 通过 `${WUD_REGISTRY_GHCR_PRIVATE_USERNAME:-}` 和 `${WUD_REGISTRY_GHCR_PRIVATE_TOKEN:-}` 注入容器，不会进入版本库。`PRIVATE` 是自定义实例名，WUD 会把该实例注册为 `ghcr.private`。

- **两个都填**：WUD 注册 `ghcr.private` 实例，可查询私有镜像的更新。
- **两个都留空**：`ghcr.private` 实例注册失败，WUD 启动日志出现一条 `Some registries failed to register` 警告。这属于正常情况，`ghcr.public` 匿名实例不受影响，公开镜像照常检测更新；私有镜像容器会显示为无法检测更新，不会被自动更新。
- **只填一个**：等同于留空，同样只有警告。请成对填写。

已安装的实例可在 1Panel 的「应用参数」中补填这两项，保存后重建容器生效。

#### 使用文件密钥（可选）

不想把令牌放在 `.env` 或编排文件中时，可改用 WUD 的 `__FILE` 文件密钥机制（后缀是两个下划线加 `FILE`）。手工编辑安装目录的 Compose：把 Token 单独存成文件（例如安装目录下的 `ghcr_token.txt`，权限设为 `600`），将环境变量改为：

```yaml
environment:
  WUD_REGISTRY_GHCR_PRIVATE_USERNAME: ynightfzq
  WUD_REGISTRY_GHCR_PRIVATE_TOKEN__FILE: /run/secrets/ghcr_token
```

并在 `volumes` 下增加只读挂载：

```yaml
volumes:
  - ./ghcr_token.txt:/run/secrets/ghcr_token:ro
```

WUD 启动时会读取该文件并去掉末尾换行，将其作为 `WUD_REGISTRY_GHCR_PRIVATE_TOKEN` 的值。文件不存在会导致 WUD 启动失败，创建文件并设好权限后再重建容器。使用文件密钥时，不要把 `WUD_REGISTRY_GHCR_PRIVATE_TOKEN` 直接写成令牌明文，也不要将 `ghcr_token.txt` 提交到版本库。

这些标签只对重建过的容器生效。已安装到旧版本的实例需在 1Panel 中升级或重新安装新配置包并重建容器。WUD 仅重建容器，不升级 1Panel 配置包，也不执行数据迁移。

## 持久化与权限

`./data` 绑定到容器内 `/store`，保存 WUD 的 SQLite 状态和用户信息；`9.10.1` 的默认数据库文件为 `/store/wud.sqlite`。备份时停止服务并保留 `data` 和安装参数。仅同步应用商店不会修改已安装容器。官方镜像自带 `/health` 健康检查。

为发现和更新容器，WUD 挂载宿主机 Docker socket。拥有该接口的进程可以控制容器并获得接近宿主机管理员的权限；即使将 socket 标记为只读也不能把 Docker API 变成只读。只允许可信人员访问 WUD 看板。

## 与旧版本的区别

`9.10.1` 来自上游 9.9.0–9.10.1 的更新，主要包括：GHCR 标签分页和仓库请求限流优化、容器页多个更新类型的筛选、认证会话在密码或角色变更时失效、Docker 触发器重建时继承新镜像的 `HEALTHCHECK`，以及修复 `WUD_SERVER_TLS_ENABLED=true` 时的健康检查等。上游仍使用 SQLite（Drizzle ORM），从旧版本升级会保留现有数据；升级前仍建议备份 `./data`。

`9.8.0` 目录仍保留旧包内容（`wud.watch: 'false'`、无 GHCR 凭据字段、无 30 分钟计划），仅用于新旧配置对比和回退参考；新安装请选择 `9.10.1`。

## 参数来源及验证

- [9.10.1 发布记录](https://github.com/getwud/wud/releases/tag/9.10.1)、[Dockerfile](https://github.com/getwud/wud/blob/9.10.1/Dockerfile) 和 [官方快速开始](https://github.com/getwud/wud/blob/9.10.1/website/docs/quickstart/README.md)
- [监控与过滤规则](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/watchers/README.md)、[摘要监控与限流](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/watchers/digest-rate-limits.md)
- [触发器及逐容器配置](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/triggers/README.md)、[Docker 更新](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/triggers/docker/README.md)
- [用户认证](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/authentications/README.md)、[存储](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/storage/README.md)
- [注册表认证与 GHCR](https://github.com/getwud/wud/blob/9.10.1/website/docs/configuration/registries/ghcr/README.md)、[密钥文件机制](https://github.com/getwud/wud/blob/9.10.1/app/configuration/index.ts)

本包仅完成源代码、参数引用和配置结构核对。未运行 Docker Compose、容器启动、1Panel 安装或自动更新实机测试。上游官方 `website/static/img/wud-logo-256.png` 用作应用图标。
