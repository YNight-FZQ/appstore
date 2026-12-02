# New API + 搜索网关

## 产品介绍

在一个 1Panel 本地应用中部署 New API 和搜索网关。原入口同时提供 New API 网页后台和模型服务。打开 `/gateway-admin` 管理搜索渠道。兼容的模型客户端可以沿用原地址、模型名和 New API 令牌。

配置包 `1.0.0` 默认拉取 `ghcr.io/ynight-fzq/search-gateway:latest` 和 `calciumion/new-api:latest`，均支持 Linux ARM64 和 AMD64。部署目录只包含应用编排、参数表单和说明。 [搜索网关容器镜像](https://github.com/YNight-FZQ/search-gateway/pkgs/container/search-gateway)

## 安装参数

将本目录放入服务器的 `/panel/1panel/resource/apps/local/newapi-search-gateway`。到「应用商店 → 本地应用」同步并选择 `1.0.0`。安装时展开高级设置，按下表设置主容器名及端口，关闭端口外部访问，宿主机绑定地址选 `127.0.0.1`。

| 参数 | 现有服务切换时填写 |
| --- | --- |
| 高级设置的容器名称 | `new-api`。网关接管这个名字，New API 后端自动命名为 `new-api-backend`。 |
| 网关宿主机端口 | `3000`。现有 OpenResty 可以继续使用 `127.0.0.1:3000`。 |
| 网关内网兼容别名 | `newapi`。同一 `1panel-network` 中原有的 `new-api:3000` 和 `newapi:3000` 都会进入网关。 |
| 公开后台访问地址 | 旧站点的每个 HTTPS 来源，用英文逗号隔开。当前为 `https://api.ynight.top,https://api.fzq.dpdns.org`。 |
| 网关信任的前置代理地址 | 填 OpenResty 实际连接网关时的地址。宿主机 OpenResty 经回环端口访问桥接容器时通常是 Docker 网桥的网关地址，请在本机核对。 |
| 搜索网关管理员密钥 | 新建独立随机密钥。可通过 `openssl rand -hex 32` 生成。 |
| New API 会话密钥、数据库和 Redis | 从旧实例的配置安全地填入原值。继续使用原 MySQL 库和 Redis。 |
| New API 数据目录 | 默认 `./data`。迁移时可填从原 `/data` 备份恢复的独立宿主机目录。 |
| New API 镜像及自动更新 | 默认 `calciumion/new-api:latest`，开启自动更新。首次切换需要保留当前版本时，按下节固定后端镜像。 |
| Tavily 初始密钥 | 选填。也可启动后登录 `/gateway-admin` 配置任一搜索渠道。 |

两个容器都加入 `1panel-network`。网关在容器内监听 `3000`，通过 `http://new-api-backend:3000` 转发模型和网页请求。New API 后端只通过内部 Docker 网络提供服务。

## WUD 自动更新

应用使用服务器现有的 WUD（容器更新监控器）。两个容器均启用镜像摘要监控，默认由 `docker.autoupdate` 在发现 `latest` 摘要变化后拉取镜像并重建对应容器。网关公开镜像无需配置 GitHub 账号令牌。更新期间对应容器会短暂重启。 [WUD 触发器](https://github.com/getwud/wud/blob/9.8.0/website/docs/configuration/triggers/README.md) · [WUD 的 GitHub 镜像支持](https://github.com/getwud/wud/blob/9.8.0/website/docs/configuration/registries/ghcr/README.md)

截至 2026 年 12 月 2 日，原实例运行 `v1.0.0-rc.51`，Docker Hub 的 `latest` 是 `v1.0.0-rc.52`。如需先按原版本切换，将「New API 镜像」设置为下面的完整引用，并将「New API 自动更新」设为「关闭」。切换验证完后，可在应用参数中改回 `calciumion/new-api:latest` 并开启自动更新。

```text
calciumion/new-api@sha256:d6effcdbc58175494765c0cc5954bdacb2300516eec79ba1a9c61f9b9fae7b49
```

## 切换与验证

1. 先备份旧应用目录中的 Compose、`.env`、`data/`，并单独备份现有 MySQL。将备份存到旧应用目录之外。可先用不同的容器名、宿主机端口、内网别名和独立数据库试装。
2. 在维护窗口内用 1Panel 释放旧应用登记的 `new-api`、宿主机端口 `3000` 和内网别名 `newapi`。可把旧应用改到备用容器名和端口后停止，以便回退。旧实例停止后再用新组合应用连接生产数据库。保留原数据库、数据备份和旧编排。
3. 按表格参数安装组合应用。确认两个原域名的 OpenResty 反代目标仍是 `http://127.0.0.1:3000`，并保留 `Host`、`X-Forwarded-Proto`、`X-Forwarded-For` 以及流式和 WebSocket 转发配置。
4. 从两个域名打开 New API 后台并验证登录。用旧客户端令牌调用 `/v1/models` 和一条原模型的流式对话。配置搜索渠道后，要求模型联网搜索并引用来源。从内网容器再用原地址 `http://new-api:3000` 验证一次。网关日志的 `model.tool_call` 可以确认工具由服务端执行。
5. 打开 WUD，确认 `new-api` 和 `new-api-backend` 已被识别，跟随 `latest` 的容器已关联 `docker.autoupdate`。

普通模型请求由 New API 校验原令牌和计量。默认按联网意图补充缺少的工具，搜索需要配置可用渠道且上游模型支持普通工具调用。网关的独立搜索接口使用在 `/gateway-admin` 登记的网关密钥。网关的配置数据库另外保存在 `gateway-data` 数据卷中，备份时请一并保留。

需要回退时，先停止并释放组合应用的名称和端口，再恢复旧应用的原名、原端口及 OpenResty 目标。使用 1Panel 卸载交接时，确认数据库和应用备份的保留选项。 [1Panel 应用操作](https://1panel-dev.github.io/docs/v2/user_manual/appstore/installed/)
