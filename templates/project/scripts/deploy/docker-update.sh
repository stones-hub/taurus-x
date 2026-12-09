#!/usr/bin/env bash
# Docker Compose 更新 app（README 9.3）：留回滚副本 → 切到新版本 → 构建 → 停 app →（可选：暂停等你迁移）→ 启动 → 健康检查。
#
#   ./scripts/deploy/docker-update.sh <要发布的 tag 或提交号> [--pause-for-migration]
#
# --pause-for-migration：停掉 app 之后暂停，等你在另一个终端执行完增量 SQL（README 9.4）按回车再启动新程序。
#                        新旧程序不能共存的表结构变更必须用它；只加表 / 加可空字段 / 加索引时可以不用。
#
# 脚本不做的事：不备份（先按 README 8.5 备份）、不执行 SQL、不改 .env、不动 mysql / redis 容器。
# 构建失败时线上不受影响；启动后健康检查不过时不自动回退，按提示执行 docker-rollback.sh 或查日志。
set -euo pipefail

main() {
cd "$(dirname "$0")/../.."
# shellcheck source=scripts/deploy/common.sh
. scripts/deploy/common.sh

ref=""
pause=0
for arg in "$@"; do
	case $arg in
	--pause-for-migration) pause=1 ;;
	-*) deploy_die "不认识的参数 $arg" ;;
	*) [ -z "$ref" ] || deploy_die "只能给一个版本"; ref=$arg ;;
	esac
done
[ -n "$ref" ] || deploy_die "用法: $0 <要发布的 tag 或提交号> [--pause-for-migration]"
deploy_validate_ref "$ref"

deploy_need docker
deploy_need git
[ -f .env ] || deploy_die "项目根目录没有 .env"

# 部署目录里改过的受版本管理文件先提交到你们自己的仓库，否则切版本会冲突、回退时也找不回。
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
	git status --short --untracked-files=no >&2
	deploy_die "有未提交的改动（见上）。先提交到你们自己的仓库再更新"
fi

cid=$(docker compose ps -q app)
[ -n "$cid" ] || deploy_die "app 容器没有在运行：首次部署用 docker-deploy.sh；容器停着时先查明原因"
image_id=$(docker inspect --format '{{.Image}}' "$cid")
image_name=$(docker inspect --format '{{.Config.Image}}' "$cid")
repo=${image_name%:*}
project=${repo%-app}
old_commit=$(git rev-parse HEAD)

deploy_info "当前版本 $old_commit，镜像 $image_name（${image_id#sha256:}）"
git fetch --tags --quiet || deploy_die "git fetch 失败"
new_commit=$(git rev-parse --verify --quiet "$ref^{commit}") || deploy_die "找不到版本 $ref"
[ "$new_commit" != "$old_commit" ] || deploy_die "$ref 就是当前版本，没有可更新的"

deploy_info "切到 $ref 并构建（失败不影响线上）"
git checkout --quiet --detach "$new_commit"
if ! docker compose build app; then
	git checkout --quiet --detach "$old_commit"
	docker tag "$image_id" "$image_name"
	deploy_die "构建失败，已切回 $old_commit，线上没有变化"
fi

# 构建成功之后才留回滚副本：构建失败时什么都没留下，修好后可以直接重试。
rollback_dir=$(deploy_make_rollback_dir "$project" "$old_commit-$(date +%Y%m%d-%H%M%S)")
cp -p .env "$rollback_dir/env"
printf '%s\n' "$old_commit" >"$rollback_dir/commit"
printf '%s\n' "$repo" >"$rollback_dir/image-repo"
docker tag "$image_id" "$repo:prev"
docker tag "$image_id" "$repo:rollback-$old_commit"
deploy_mark_latest "$project" "$rollback_dir"
deploy_info "回滚副本: $rollback_dir（含 .env 里的秘密，只有你可读）；旧镜像标签 $repo:prev"

deploy_info "停止 app（最多等 45 秒优雅退出）"
docker compose stop app

if [ "$pause" = 1 ]; then
	printf '\napp 已停止。现在在另一个终端执行增量 SQL（README 9.4），确认没有 ERROR 后回到这里按回车启动新程序；\n要放弃这次更新，按 Ctrl+C 后执行 ./scripts/deploy/docker-rollback.sh。\n' >&2
	read -r _
fi

deploy_info "启动新版本的 app"
docker compose up -d --no-deps app
docker compose ps app

if ! deploy_wait_health; then
	docker compose ps app >&2 || true
	deploy_die "新版本健康检查没有通过。看日志：docker compose logs --tail 200 app；换回旧程序：./scripts/deploy/docker-rollback.sh（不会回滚数据库，先读 README 9.5）"
fi
deploy_info "更新完成：$old_commit -> $new_commit"
deploy_final_reminder
}

# 函数整体读入后才执行：下面的 git checkout 会换掉本文件，不能边读边执行。
main "$@"
