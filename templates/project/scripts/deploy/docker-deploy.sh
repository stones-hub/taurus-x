#!/usr/bin/env bash
# Docker Compose 首次部署（README 6.1）：检查前提 → 构建并启动全部服务 → 等健康检查。
#
#   ./scripts/deploy/docker-deploy.sh
#
# 只用于**首次**部署。app 容器已经存在时拒绝执行：日常更新用 docker-update.sh（只重建 app，
# 不带服务名的 `docker compose up -d --build` 会检查并可能重建所有服务）。
# 运行前你要先做完：git checkout 到要发布的版本、写好项目根目录的 .env（README 6.1）。
set -euo pipefail

cd "$(dirname "$0")/../.."
# shellcheck source=scripts/deploy/common.sh
. scripts/deploy/common.sh

deploy_need docker
docker compose version >/dev/null 2>&1 || deploy_die "需要 docker compose v2"
docker buildx version >/dev/null 2>&1 || deploy_die "需要 BuildKit / buildx（Dockerfile 用了 --platform=\$BUILDPLATFORM）"

[ -f .env ] || deploy_die "项目根目录没有 .env，先按 README 6.1 创建"
mode=$(stat -c '%a' .env 2>/dev/null || stat -f '%Lp' .env)
[ "$mode" = 600 ] || deploy_die ".env 的权限是 $mode，应为 600：chmod 600 .env"
for key in MYSQL_ROOT_PASSWORD MYSQL_PASSWORD JWT_SECRET DB_DSN; do
	grep -Eq "^${key}=.+" .env || deploy_die ".env 里没有设置 $key（README 6.1）"
done
if grep -Eq '^[A-Z_]+=.*<[^>]*>' .env; then
	deploy_die ".env 里还有没替换的 <占位>，换成真实值"
fi

if [ -n "$(docker compose ps -aq app 2>/dev/null)" ]; then
	deploy_die "app 容器已经存在：这不是首次部署。更新用 ./scripts/deploy/docker-update.sh <版本>"
fi

# app 容器以 uid 1000 运行，日志目录要先交给它，否则日志初始化失败、容器直接退出。
mkdir -p docker-data/logs
owner=$(stat -c '%u' docker-data/logs 2>/dev/null || stat -f '%u' docker-data/logs)
if [ "$owner" != 1000 ]; then
	deploy_info "docker-data 的属主不是 uid 1000，执行 sudo chown -R 1000:1000 docker-data"
	sudo chown -R 1000:1000 docker-data
fi

deploy_info "构建并启动（首次启动时 MySQL 在空数据卷上自动导入 init.sql）"
docker compose up -d --build
docker compose ps

if ! deploy_wait_health; then
	docker compose ps >&2 || true
	deploy_die "健康检查没有通过。看日志：docker compose logs --tail 200 app"
fi
deploy_info "部署完成。保存初始管理员密码并立即修改（README 4.2），再做第一份备份（README 8.5）。"
deploy_final_reminder
