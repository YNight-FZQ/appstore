#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$APP_DIR"

if [[ ! -f conf/app.env ]] || ! grep -Eq '^JWT_SECRET=.+$' conf/app.env; then
    echo '缺少 conf/app.env 或原 JWT_SECRET；请先恢复配置，再重新升级。' >&2
    exit 1
fi
if [[ ! -f .env ]]; then
    echo '缺少原安装目录的 .env；请先恢复环境，再重新升级。' >&2
    exit 1
fi

# 优先使用已经准备好的规范连接串；否则从旧表单变量自动转换。
# 读取单行 dotenv 值，处理 1Panel 写入的引号、反斜杠和双引号转义。
append_connection_url() {
    local variable="$1"
    local name="$2"
    local url
    if ! url="$(python3 - "$name" <<'PY'
import re
import sys
import urllib.parse

kind = sys.argv[1]
values = {}
pattern = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)=(.*)')
with open('.env', encoding='utf-8') as source:
    for raw_line in source:
        match = pattern.fullmatch(raw_line.rstrip('\r\n'))
        if not match:
            continue
        key, value = match.groups()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            quote = value[0]
            value = value[1:-1]
            if quote == '"':
                value = re.sub(r'\\(["\\])', r'\1', value)
        values[key] = value

try:
    if kind == 'mysql':
        user = values['PANEL_DB_USER']
        password = values['PANEL_DB_USER_PASSWORD']
        host = values['PANEL_DB_HOST']
        port = values.get('PANEL_DB_PORT') or '3306'
        database = values['PANEL_DB_NAME']
        scheme = 'mysql'
    else:
        user = ''
        password = values.get('PANEL_REDIS_ROOT_PASSWORD', '')
        host = values['REDIS_HOST']
        port = values['REDIS_PORT']
        database = values['REDIS_DB']
        scheme = 'redis'
    if not host or not database or not port.isdigit() or not 1 <= int(port) <= 65535:
        raise ValueError('连接参数不完整')
    if (scheme == 'mysql' and not user) or not re.fullmatch(r'[A-Za-z0-9._-]+', host) or (scheme == 'redis' and not database.isdigit()):
        raise ValueError('主机或 Redis 库号格式不支持自动转换')
    credentials = urllib.parse.quote(user, safe='') + ':' + urllib.parse.quote(password, safe='')
    print(f'{scheme}://{credentials}@{host}:{port}/{urllib.parse.quote(database, safe="")}')
except (KeyError, ValueError):
    print(f'无法从旧 {kind} 参数安全转换，请手工填写连接串', file=sys.stderr)
    sys.exit(1)
PY
)"; then
        printf '请在 .env 或 conf/app.env 中填写 %s，再重新升级。\n' "$variable" >&2
        return 1
    fi
    printf '\n# 从旧 %s 表单参数转换；保留原参数供回退。\n%s=%s\n' "$name" "$variable" "$url" >>.env
}

if ! grep -Eq '^DATABASE_URL=.+$' .env && ! grep -Eq '^DATABASE_URL=.+$' conf/app.env; then
    append_connection_url DATABASE_URL MySQL
fi
if ! grep -Eq '^REDIS_URL=.+$' .env && ! grep -Eq '^REDIS_URL=.+$' conf/app.env; then
    append_connection_url REDIS_URL Redis
fi

# 保留旧配置与 JWT，补充新版变量并迁移 TVBOX_API_KEY。
bash scripts/init.sh

cat <<'EOF'
配置包已升级，数据库和 Redis 连接串已就绪。
请确认已按上游 CUTOVER.md 完成受控数据库迁移，并已部署匹配的新前端。
旧 Elasticsearch 数据卷不会由本脚本删除；如有历史日志，请先导出。
EOF
