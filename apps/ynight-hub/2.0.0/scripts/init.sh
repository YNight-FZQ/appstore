#!/bin/bash
set -euo pipefail

APP_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$APP_DIR"

mkdir -p conf
if [ ! -f conf/app.env ]; then
    cp conf/app.env.example conf/app.env
fi

# 旧版使用 TVBOX_API；新版只读取 TVBOX_API_KEY。
if grep -q '^TVBOX_API=' conf/app.env && ! grep -q '^TVBOX_API_KEY=' conf/app.env; then
    sed 's/^TVBOX_API=/TVBOX_API_KEY=/' conf/app.env >conf/app.env.migrating
    chmod 600 conf/app.env.migrating
    mv conf/app.env.migrating conf/app.env
fi

# 仅在原配置中不存在时补充新版 OCI 参数，已有配置和用户值保持不变。
if ! grep -q '^OCI_OSS_NAMESPACE=' conf/app.env; then
    cat >>conf/app.env <<'EOF'

# 2.0.0 新增：Oracle Cloud Object Storage（S3 兼容）。
OCI_OSS_NAMESPACE=
OCI_OSS_REGION=ap-singapore-1
OCI_OSS_ACCESS_KEY_ID=
OCI_OSS_ACCESS_KEY_SECRET=
OCI_OSS_BUCKET=
OCI_OSS_PUBLIC_BASE_URL=
TUCHUANG_OSS_PROVIDER=r2
EOF
fi
if ! grep -q '^SEED_ADMIN_PASSWORD=' conf/app.env; then
    printf '\n# 仅执行 seed 且 admin 不存在时使用；平时建议留空。\nSEED_ADMIN_PASSWORD=\n' >>conf/app.env
fi
chmod 600 conf/app.env

# 仅首次填入空密钥；再次运行或升级时保留已经使用的 JWT 签名密钥。
if grep -q '^JWT_SECRET=$' conf/app.env; then
    jwt_secret="$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')"
    temp_file="$(mktemp conf/.app.env.XXXXXX)"
    awk -v secret="$jwt_secret" '$0 == "JWT_SECRET=" { print "JWT_SECRET=" secret; next } { print }' conf/app.env >"$temp_file"
    chmod 600 "$temp_file"
    mv "$temp_file" conf/app.env
fi
if ! grep -Eq '^JWT_SECRET=.+$' conf/app.env; then
    echo '缺少 JWT_SECRET，请恢复或填写原 JWT 签名密钥后再安装或升级。' >&2
    exit 1
fi

if [ ! -f .env ]; then
    echo '缺少 1Panel 生成的 .env 文件。' >&2
    exit 1
fi
chmod 600 .env
