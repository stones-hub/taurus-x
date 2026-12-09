#!/usr/bin/env bash
# Docker Compose 换回旧程序（README 9.5）：停 app → 切回旧源码 → 把旧镜像打回 latest → 只启动 app → 健康检查。
#
#   ./scripts/deploy/docker-rollback.sh [--from <回滚目录>]
#
# 不带参数时用 docker-update.sh 最近一次留下的回滚副本。
#
# **不会回滚数据库，也不会还原 .env**：先确认旧程序能在当前表结构上运行（README 9.1），
# 不能时不要只回退代码，按 README 9.5 做联合回退。.env 请对照回滚目录里的 env 用编辑器只改回本次更新改过的项。
set -euo pipefail

main() {
cd "$(dirname "$0")/../.."
# shellcheck source=scripts/deploy/common.sh
. scripts/deploy/common.sh

from=""
while [ $# -gt 0 ]; do
	case $1 in
	--from) [ $# -ge 2 ] || deploy_die "--from 后面要跟回滚目录"; from=$2; shift 2 ;;
	*) deploy_die "不认识的参数 $1" ;;
	esac
done

deploy_need docker
deploy_need git

if [ -z "$from" ]; then
	cid=$(docker compose ps -aq app)
	[ -n "$cid" ] || deploy_die "找不到 app 容器，用 --from 指定回滚目录"
	image_name=$(docker inspect --format '{{.Config.Image}}' "$cid")
	repo=${image_name%:*}
	from=$(deploy_latest_rollback_dir "${repo%-app}")
fi
[ -f "$from/commit" ] && [ -f "$from/image-repo" ] || deploy_die "$from 不是 docker-update.sh 留下的回滚目录"
old_commit=$(cat "$from/commit")
repo=$(cat "$from/image-repo")
deploy_validate_ref "$old_commit"
deploy_validate_ref "$repo"
docker image inspect "$repo:rollback-$old_commit" >/dev/null 2>&1 || deploy_die "旧镜像 $repo:rollback-$old_commit 已经不在本机"

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
	git status --short --untracked-files=no >&2
	deploy_die "有未提交的改动（见上），处理后再回退"
fi

deploy_info "换回 $old_commit（数据库不动）"
docker compose stop app
git checkout --quiet --detach "$old_commit"
docker tag "$repo:rollback-$old_commit" "$repo:latest"
if ! cmp -s .env "$from/env"; then
	deploy_info "注意：当前 .env 与更新前留的副本不同（$from/env）。脚本不改 .env，请用编辑器核对后只改回本次更新改过的项，DB_DSN 保持当前要用的库。"
fi
docker compose up -d --no-deps app
docker compose ps app

if ! deploy_wait_health; then
	deploy_die "旧版本健康检查也没有通过。看日志：docker compose logs --tail 200 app；检查表结构是否已被迁移（README 9.5）"
fi
deploy_info "已换回旧程序 $old_commit。"
deploy_final_reminder
}

# 函数整体读入后才执行：下面的 git checkout 会换掉本文件，不能边读边执行。
main "$@"
