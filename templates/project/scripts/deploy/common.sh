# shellcheck shell=bash
# scripts/deploy/*.sh 共用的函数，只被它们 source，不单独执行。
#
# 这些脚本只是把 README 第六、九节的命令按顺序串起来，并在每一步失败时停下：
#   - 不执行任何 SQL：init.sql 只由首次空数据卷 / 人工导入，增量 SQL 由你手动执行（README 9.4）。
#   - 不回滚数据库：回退只换回旧程序，数据只能从备份恢复（README 9.1、9.5）。
#   - 不读取、不打印、不覆盖 .env / .env.local 的内容，只把它们复制到只有你可读的回滚目录。

set +a

deploy_die() {
	printf '错误: %s\n' "$*" >&2
	exit 1
}

deploy_info() {
	printf '==> %s\n' "$*" >&2
}

deploy_need() {
	command -v "$1" >/dev/null 2>&1 || deploy_die "找不到命令 $1"
}

# 版本号 / 目录名只允许字母、数字和 . _ - /，并且不能以 - 开头：它们会被拼进 git、docker 命令和路径。
deploy_validate_ref() {
	case $1 in
	'' | -* | *[!A-Za-z0-9._/-]* | *..*) deploy_die "不合法的版本或名称: '$1'" ;;
	esac
}

# 等 /health 返回 200。HEALTH_URL 默认 http://127.0.0.1:9080/health，HEALTH_WAIT_SECONDS 默认 180
# （MySQL 没就绪时程序自己每 15 秒重连一次，最长约 2 分 15 秒）。
deploy_wait_health() {
	local url=${HEALTH_URL:-http://127.0.0.1:9080/health}
	local limit=${HEALTH_WAIT_SECONDS:-180}
	local waited=0
	deploy_need curl
	deploy_info "等待 $url 就绪（最多 ${limit} 秒）"
	while [ "$waited" -lt "$limit" ]; do
		if curl -fsS -o /dev/null --max-time 3 "$url" 2>/dev/null; then
			deploy_info "健康检查通过（${waited} 秒）"
			return 0
		fi
		sleep 2
		waited=$((waited + 2))
	done
	return 1
}

# 新建只有自己可读的回滚目录并打印路径。$1 = 项目名，$2 = 标识（带时间，同一个版本可以留多次）。
deploy_make_rollback_dir() {
	local base=${ROLLBACK_BASE:-$HOME/$1-rollback}
	local dir=$base/$2
	[ ! -e "$dir" ] || deploy_die "回滚目录已存在: $dir"
	(umask 077 && mkdir -p "$dir") || deploy_die "建不了回滚目录 $dir"
	chmod 700 "$base" "$dir"
	printf '%s\n' "$dir"
}

# 最近一次留下的回滚目录。$1 = 项目名。
deploy_latest_rollback_dir() {
	local base=${ROLLBACK_BASE:-$HOME/$1-rollback}
	[ -f "$base/latest" ] || deploy_die "找不到 $base/latest：没有用本脚本留过回滚副本，用 --from 指定回滚目录"
	local dir
	dir=$(cat "$base/latest")
	[ -d "$dir" ] || deploy_die "回滚目录不存在: $dir"
	printf '%s\n' "$dir"
}

deploy_mark_latest() {
	local base=${ROLLBACK_BASE:-$HOME/$1-rollback}
	printf '%s\n' "$2" >"$base/latest"
}

deploy_final_reminder() {
	deploy_info "脚本只检查了 /health。请在浏览器登录进首页、打开受影响的页面、查看日志有没有新错误（README 9.2 第 6 步）。"
}
