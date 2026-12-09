# taurus-x

**用来生成 Go + Vue 管理后台项目的命令行脚手架。**

运行一次 `taurus-x new <项目名>`，交互选择组件后，它在一个新目录里生成一份独立的项目：前后端代码、数据库初始化 SQL、Docker 文件、运维脚本，以及这个项目自己的 `README.md`。

本文只讲脚手架本身：能生成什么、怎么安装和更新、怎么生成、生成失败怎么办。**项目生成以后的配置、初始化、开发、部署、日志、停止、备份恢复和更新，全部按生成项目里的 `README.md` 操作**，那份文档是为生成项目的开发和运维人员写的，内容随你选的组件裁剪。

> 第一次使用建议只选默认的必选组件，先按生成项目 README 在本机跑通登录，再加组件或开发业务。

## 目录

- [1. 能生成什么](#1-能生成什么)
- [2. 组件怎么选](#2-组件怎么选)
- [3. 准备环境](#3-准备环境)
- [4. 安装](#4-安装)
- [5. 更新脚手架](#5-更新脚手架)
- [6. 生成项目](#6-生成项目)
- [7. 生成失败怎么办](#7-生成失败怎么办)
- [8. 常见问题](#8-常见问题)
- [9. 安全提醒](#9-安全提醒)

## 1. 能生成什么

| 功能 | 说明 |
| --- | --- |
| 登录与身份认证 | 管理员登录、登出、Token 刷新、个人信息；浏览器端只用 HttpOnly Cookie |
| 用户 / 角色 / 权限 | 用户管理与重置密码、角色分配、菜单 / 按钮 / 接口三级 RBAC |
| 部门管理 | 部门与部门成员 |
| 日志 | 登录、访问、操作、前端错误四类日志 |
| 个人中心 | 编辑个人资料、使用旧密码修改自己的密码 |
| 项目基础设施 | 配置、日志、MySQL、Redis、Wire 依赖注入、前端构建与托管 |
| 部署与运维 | Docker Compose 部署与原生部署说明，MySQL 备份恢复脚本，接口压测工具，SBOM 与 govulncheck 的 Makefile 入口 |

**不包含订单、客户、财务等业务模块，也不是业务代码自动生成器。** 备份恢复、压测、漏洞扫描都是工具和步骤，演练和基准要在你的环境实际执行。

- 技术栈：后端 Go 1.27.4、Taurus Pro 组件、GORM、Google Wire；前端 Vue 3、TypeScript、Vite、Element Plus、Pinia；MySQL 8.0、Redis 7。
- 运行形态：前端编译为静态文件由 Go 后端托管，一个 HTTP 端口（默认 9080）同时提供页面和接口，运行时不需要 Node；开发时前端用 Vite。
- 模板随 taurus-x 程序一起打包，生成时不联网下载模板。生成的项目是独立代码，**以后升级 taurus-x 不会改动已生成的项目**（见 [5.3](#53-已生成的项目不会跟着更新)）。

## 2. 组件怎么选

| 组件 | 是否必选 | 作用与选择建议 |
| --- | --- | --- |
| `common` | 是 | 日志、JWT、公共工具 |
| `config` | 是 | 配置加载、环境变量替换 |
| `http` | 是 | HTTP 服务和中间件 |
| `storage` | 是 | MySQL 和 Redis，后台底座必须使用 |
| `consul` | 否 | 服务注册发现；确有服务发现需求再选。compose 内置的 Consul 是 dev 模式、没有 ACL，只适合联调 |
| `opentelemetry` | 否 | 链路追踪、指标上报；默认关闭，需要另备 collector |
| `tcp` | 否 | TCP 服务基础设施；默认关闭，需要自己注册业务 handler |
| `grpc` | 否 | gRPC 服务基础设施；默认关闭，需要自己注册业务 service |
| `milvus` | 否 | 向量数据库客户端池；启用后连不上即启动失败。Docker 编排不内置对象存储，**必须接你们自己有人维护的外置 S3**（只支持公共 CA 签发证书的 HTTPS 端点，不支持私有 CA、自签证书或 HTTP），本项目没有对任何真实外置端点做过兼容验收。第一次使用不建议勾选 |

- 必选组件即使在交互里取消勾选，也会被生成器补回。
- 未选的可选组件会从 `go.mod`、配置目录、组件注册代码、Docker 编排以及生成项目的文档里一起去掉，不只是关闭开关。以后需要时，参照已有组件的写法手工补，或用同样参数在新目录生成一份对照项目再迁移。
- 组件版本由脚手架固定，生成的 `backend/go.mod` 只 require 所选组件的已发布版本，不带 replace。

## 3. 准备环境

使用脚手架本身只需要 **Go 1.27.4 或更高版本**（安装 taurus-x，生成时在后端执行 `go mod tidy` 和 Wire 代码生成）和**能访问 Go 依赖源的网络**（可通过 `GOPROXY` 指定代理）。从源码构建时另需 Git。

```bash
go version
```

运行生成出来的项目还需要 MySQL、Redis、Node.js 或 Docker 等，见生成项目 README 的「准备环境」。生成项目不要求全局安装 pnpm 或 Wire。

## 4. 安装

### 4.1 安装最新发布版或指定版本

```bash
go install github.com/stones-hub/taurus-x@latest
```

要固定版本时写明版本号，所有版本见 [Releases](https://github.com/stones-hub/taurus-x/releases)：

```bash
go install github.com/stones-hub/taurus-x@v0.8.0
```

### 4.2 确认安装

命令装在 Go 的 bin 目录（通常是 `$(go env GOPATH)/bin`，设置了 `GOBIN` 时是 `GOBIN`），该目录需要在 `PATH` 中：

```bash
go env GOPATH
taurus-x version
taurus-x help
```

### 4.3 从源码构建（使用尚未发布的改动时）

把 CLI 编译到临时目录，不往仓库根目录放二进制：

```bash
git clone https://github.com/stones-hub/taurus-x.git
cd taurus-x
mkdir -p /tmp/taurusx-bin
go build -o /tmp/taurusx-bin/taurus-x .
```

之后用 `/tmp/taurusx-bin/taurus-x` 代替下文的 `taurus-x`。模板是编译进程序的，改了模板必须重新构建。`taurus-x version` 依次优先显示构建时注入的版本、Go 构建信息里的 module 版本，只有 module 版本为空或 `(devel)` 时才显示 `dev (<提交号>[-dirty])`；源码构建显示带 `+dirty` 的版本号不代表该改动已经发布。

## 5. 更新脚手架

### 5.1 更新到最新版，或更新 / 退回到指定版本

重新执行安装命令即可覆盖旧的 `taurus-x`；升级和退回旧版本都是写明版本号的同一条命令：

```bash
go install github.com/stones-hub/taurus-x@latest
go install github.com/stones-hub/taurus-x@v0.8.0
taurus-x version
```

### 5.2 `@latest` 装到的还是旧版本

刚发布的新版本，Go 依赖代理（例如 `goproxy.cn`）可能还缓存着旧的 latest。直接写明版本号安装，或只对这一条命令绕过代理，装完再用 `taurus-x version` 确认：

```bash
GOPROXY=direct go install github.com/stones-hub/taurus-x@latest
```

### 5.3 已生成的项目不会跟着更新

- 升级脚手架只影响以后新生成的项目。已生成的项目是独立代码，不会随之改变。
- 想把新版本的改进带到已有项目：先读该版本的 Release 说明；用新版本在**一个新的空目录**里，以相同的项目名、module 和组件生成一份对照项目；用比较工具（例如 `diff -ru 旧项目目录 对照项目目录`）逐项查看差异，人工挑选需要的改动迁移到已有项目；最后在已有项目里按它自己 README 的「更新与失败处理」发布。
- **不要往已有项目目录里重新生成**（生成器本来就拒绝非空目录），也不要用对照项目整体覆盖已有目录：会冲掉你的业务代码、配置和 Wire 生成文件。
- 对照项目的 `scripts/sql/init.sql` 里是另一个随机初始管理员散列，只用于新库，不要拿它去导入或覆盖已有数据库。

### 5.4 v0.8.0 升级说明（用 v0.7.0 及更早版本生成的项目必读）

v0.8.0 修复了一个**高危越权**：旧版本生成的项目里，持有「分配角色」接口权限的普通管理员可以把权限比自己大的普通角色分给自己，持有「修改角色」接口权限的可以往自己所在的角色里加权限，并且立即生效。**升级脚手架不会修复已有项目**，按 5.3 的方法生成对照项目后，至少迁移下面第一组改动。本版本没有数据库结构变更，`init.sql` 不需要执行任何增量。

迁移时各组改动对应的文件（均在 `backend/app/` 下，前端在 `frontend/src/` 下，对应的测试文件一并迁移）：

| 改动 | 文件 | 必要性 |
|---|---|---|
| 授权上限（防横向提权） | `service/role_guard.go`、`service/user_guard.go`、`service/role_service.go`、`service/user_service.go`、`controller/role_controller.go`、`controller/permission_controller.go`、`controller/common.go`、`repo/admin_role_permission_repo.go`、`repo/admin_role_repo.go`、`repo/admin_user_role_repo.go`、`wire_gen.go` | **必须** |
| 数据库卡住时登录限时、断开不丢登录日志、访问 / 操作日志合批写库 | `controller/auth_controller.go`、`service/auth_service.go`、`middleware/request_log_queue.go`、`middleware/access_log.go`、`middleware/operation_log.go`；`.env` 的 `DB_DSN` 补 `&timeout=10s&readTimeout=30s&writeTimeout=30s` | 强烈建议 |
| 登录防账号枚举、拒绝新旧密码相同 | `service/auth_service.go`、`helper/crypto.go`、`controller/auth_controller.go`；前端 `views/profile/index.vue` | 建议 |
| 前端刷新跨标签页串行、过滤 ResizeObserver 告警 | 前端 `store/session.ts`、`store/auth.ts`、`utils/frontError.ts` | 可选 |
| MySQL root 只允许容器内登录 | `docker-compose.yml` 的 `MYSQL_ROOT_HOST`（只对新数据卷生效，已有库按生成项目 README「已知风险与待办 → 安全」第 6 条删除 `root@'%'`） | 建议 |
| Go 标准库漏洞 GO-2026-6859（`net/http` 的 HTTP/1 服务端可被打崩，Go 1.27.3 受影响） | 把 Go 升到 1.27.4：`backend/go.mod`、`scripts/loadtest/go.mod`、`scripts/sbomcheck/go.mod` 的 `go` 行，`Dockerfile` 的 `golang:1.27.4-alpine`，构建机的 Go 一并升级后重新构建 | **必须** |
| 选了 consul 且用 Docker 部署：注册地址是 `127.0.0.1`，Consul 健康检查失败，约 60 秒后服务被摘除 | `docker-compose.yml` 的 app `environment` 加 `CONSUL_SERVICE_ADDRESS: app`，然后按生成项目 README 6.1 重建 app 容器使其生效 | **必须**（未选 consul 可忽略） |

升级后行为上的变化，需要提前告知使用者：

- 非超级管理员只能授予、管理**不超过自己权限**的角色和账号，超出回 403「超出你自己的权限范围」；原来靠「分配角色 / 修改角色」接口权限给自己或他人加权的操作会被拒绝。修改角色权限、启停角色时，持有该角色的账号也必须都在操作人权限之内。
- 删除角色时「是否已绑定用户」改在事务内加锁检查：旧版本与并发的分配角色同时发生时会留下指向已删除角色的关联行，升级后建议执行 `SELECT ur.* FROM admin_user_roles ur LEFT JOIN admin_roles r ON r.role_id = ur.role_id WHERE r.role_id IS NULL` 检查，有结果时按业务确认后删除。
- 权限定义（新增 / 修改 / 删除 / 启停权限）只允许超级管理员。
- 禁用账号在密码错误时提示「用户名或密码错误」，密码正确才提示「账号状态非法」；自助改密不能把新密码设成与原密码相同。
- 数据库卡住时登录约 8 秒内回 503，不再一直挂起。

### 5.5 v0.9.0 升级说明（审计日志不丢）

v0.8.0 及更早版本生成的项目，访问日志和操作日志走异步队列：队列满时新日志**直接丢弃**（只计数、告警），压测中请求超过每秒约 400 次即开始丢；写库失败、退出排空超时同样会丢。v0.9.0 起默认不丢。**升级脚手架不会修复已有项目**，审计要求日志不能丢的项目需要手动迁移：

| 改动 | 文件 |
|---|---|
| 请求返回前日志已写库（合批提交、队列满时等待）；写库失败或退出时没写完的落本机补录文件，数据库恢复后自动补录 | `backend/app/middleware/request_log_delivery.go`（新增，连同测试）、`request_log_queue.go`、`access_log.go`、`operation_log.go`；`backend/config/autoload/http/http.yaml` 的 `http.request_log.delivery`、`.env` 的 `REQUEST_LOG_DELIVERY` |

升级后行为上的变化：

- 每个被记录的请求多等一到两次数据库提交：SSD 上几毫秒；同步写很慢的磁盘上会慢 100～500 毫秒。超过数据库写入能力时请求排队变慢，而不是丢日志。
- 写库失败的日志落在 `backend/logs/request-log-unsaved.jsonl`（Docker 部署在宿主机的 `docker-data/logs/` 下），数据库恢复后自动补录，这个目录不要清理。
- 仍然会丢的情况只有进程被强杀 / 断电时内存里还没写完的日志，详见生成项目 README「已知风险与待办 → 安全」第 4 条。
- 能接受丢日志、要更低延迟时设 `REQUEST_LOG_DELIVERY=async` 恢复旧行为。

同一版本还有两处与 TCP / gRPC 组件有关的变化：

- **TCP 组件库升到 `taurus-pro-tcp` v0.2.1**：v0.2.0 会把每条收到的消息完整内容写进进程标准输出（消息体里的密码、令牌会明文进日志，日志体积也随消息量膨胀）。已有项目选了 tcp 组件的，在 `backend/` 下执行 `go get github.com/stones-hub/taurus-pro-tcp@v0.2.1 && go mod tidy` 后重新构建即可，无需改代码。
- **补上 gRPC service 的注册说明**：在 `app/hooks/hook.go` 的 `StartHook()` 里注册到 `taurus.Container.GRPC.Server()`，见 `backend/config/autoload/grpc/grpc.yaml` 顶部注释。只是文档，行为没有变化。

### 5.6 v0.10.0 升级说明（部署脚本与 systemd 模板）

v0.10.0 起生成的项目自带部署、更新、回退脚本和 systemd 服务模板，原来 README 里要逐条执行的命令可以用一条 `make` 完成。都是新增文件，不改变已有行为；已有项目需要时按 5.3 的方法生成对照项目后复制：

| 新增 | 文件 |
|---|---|
| Docker 首次部署、更新、回退；原生部署更新、回退 | `scripts/deploy/`（整个目录）、根目录 `Makefile` 的 `deploy-docker` / `update-docker` / `rollback-docker` / `update-native` / `rollback-native` 五个目标 |
| systemd 服务模板（非 root 运行、45 秒停止等待、异常退出自动重启） | `deploy/systemd/app.service` |
| 根目录 `.env`（Docker 的数据库密码、JWT 密钥）不进版本库 | `.gitignore` 加一行 `/.env`。**旧项目请检查 `git ls-files .env` 有没有输出**：有输出说明它已经被提交过，需要从版本库移除并更换里面的密码和密钥 |

脚本只把生成项目 README 第六、九节的命令按顺序串起来：**不备份、不执行 SQL、不回滚数据库**，这三件事仍然要人来做。

## 6. 生成项目

### 6.1 运行与交互

以下统一使用项目名 **`my-admin`**，默认数据库名为 **`my_admin`**（项目名里的 `-` 换成 `_`）。项目名只能使用字母、数字、下划线、短横线。在你存放代码的目录执行；从源码构建的，**不要在 taurus-x 仓库内部执行**：

```bash
taurus-x new my-admin
```

| 提示 | 第一次测试怎么填 |
| --- | --- |
| Go module 路径 | 可接受默认 `github.com/stones-hub/my-admin`；正式项目换成自己的仓库路径 |
| 输出目录 | 接受默认 `./my-admin`。目录必须不存在或为空，否则会提示重新输入，生成器不会覆盖已有内容 |
| 组件选择 | 只保留四个必选组件；上下移动，空格勾选，回车确认 |
| 汇总确认 | 核对项目名、module、输出目录、组件后确认生成 |

在提问阶段按 `Ctrl+C` 或在汇总处选择不生成，都会提示「已取消，未生成任何文件」，不会写出任何文件。

### 6.2 生成过程

确认后，生成器依次：渲染前后端、配置、Docker 文件与文档；生成数据库初始化 SQL（初始管理员只保存随机密码的 bcrypt 散列）；在 `backend/` 执行 `go mod tidy`；扫描 provider 并执行 Wire 代码生成（通过 `go run`，不需要全局安装 Wire）；全部成功后打印下一步提示和初始管理员账号密码。

### 6.3 保存初始管理员密码

**务必保存终端打印的初始密码。** 初始用户名 `admin`；初始密码每次随机生成，只在生成成功时打印这一次，不会写进生成项目的 README、配置或 SQL（SQL 里只有散列）。不要把包含初始密码的截图、终端记录公开或提交到 Git。首次登录后立即修改密码；忘记了按生成项目 README 的「初始管理员」一节重置。

### 6.4 生成之后

进入生成项目（`cd my-admin`），打开它的 `README.md`，按「本机开发」一节准备独立的 MySQL / Redis、导入初始化 SQL、配置并启动。生成结束时终端打印的「下一步」只是最简提示，其中的 `pnpm install`、`make dev` 需要全局安装的 pnpm；没有全局 pnpm 时，按生成项目 README 用 `npm exec --yes pnpm@10.34.7 -- ...` 临时调用固定版本。

```text
my-admin/
├── backend/                 Go 后端、配置、Wire、后端 Makefile
├── frontend/                Vue 前端
├── scripts/sql/init.sql     初始表、角色、权限、初始管理员散列（只用于全新空库）
├── scripts/db/              MySQL 备份 / 恢复脚本
├── scripts/loadtest/        登录 / 列表接口压测工具（独立 Go module）
├── docs/                    开发规范、前后端开发流程、运维手册（高级）
├── Dockerfile / docker-compose.yml / Makefile
└── README.md                生成项目的使用、部署与运维说明
```

建议把生成项目当作独立项目管理：自行初始化 Git、配置自己的远程仓库；生成器不会替你提交或发布。

## 7. 生成失败怎么办

### 7.1 先判断失败发生在哪一步

| 现象 | 说明 | 处理 |
| --- | --- | --- |
| 提示「已取消，未生成任何文件」 | 在提问阶段取消，或在汇总处选择不生成 | 没有写任何文件，重新运行即可 |
| 输出目录被拒绝 | 目录已存在且非空 | 换一个不存在或为空的目录；不要为了生成去清空一个已有项目 |
| 项目名被拒绝 | 含空格、`/` 等非法字符 | 只用字母、数字、`_`、`-` |
| 打印 `✗` 加错误信息、命令非 0 退出 | 写文件、`go mod tidy` 或 Wire 失败 | 见 7.2 |

### 7.2 写出文件之后失败

写文件、`go mod tidy` 或 Wire 任一步失败时，**已经写出的文件保留在原地，不会自动删除**，方便排查；这样的目录不算生成成功。因为失败发生在打印下一步提示之前，**这次的初始管理员密码不会显示**。

1. **先看错误原因**：常见的是网络或代理拉不到 Go 依赖、本机 Go 低于 1.27.4、Go 缓存目录没有写权限、磁盘空间不足。
2. **修好原因后，推荐在新的空目录重新生成**（输出目录填一个新的空目录，例如 `./my-admin-2`），会得到完整的项目和新的随机初始密码。
3. 确实要沿用失败目录时，在它的后端目录补跑依赖整理和 Wire 并确认能编译。这种做法下初始密码从未显示过，`init.sql` 里的散列对应的密码无人知道：首次登录前必须按生成项目 README「初始管理员」一节重置管理员密码，或者干脆重新生成。

```bash
cd my-admin/backend && go mod tidy && make wire && go build ./...
```

4. 失败目录确认不再需要后自己删除；删除前核对路径确实是这次失败生成的目录，不要删错已有项目。

### 7.3 网络、代理和缓存

只对这一次生成指定 Go 依赖代理（生成过程中的 `go mod tidy` 会继承它），或在本机 Go 缓存目录有权限问题时换一个缓存目录，不改系统配置：

```bash
GOPROXY=https://goproxy.cn,direct taurus-x new my-admin
GOCACHE=/tmp/gocache-taurusx taurus-x new my-admin
```

## 8. 常见问题

| 问题 | 处理 |
| --- | --- |
| 提示找不到 `taurus-x` 命令 | 安装目录不在 `PATH` 中。用 `go env GOPATH` 找到目录，把其中的 `bin` 加入 `PATH`；不必重复安装 |
| `taurus-x version` 显示 `dev (...)` 或带 `+dirty` | 这是从源码构建的程序（4.3）；要用发布版，用 `go install ...@版本` 安装 |
| 生成卡在依赖整理很久 | 首次生成要下载全部 Go 依赖，按 7.3 指定可用代理；不要中途强行结束后直接使用这个目录 |
| 想修改模板再生成 | 从源码构建，修改 `templates/project/` 后重新构建再生成；只有 `.tmpl` 后缀的文件做模板替换 |
| 生成出来的项目怎么跑、部署、备份 | 都在生成项目的 `README.md` |

## 9. 安全提醒

- 初始密码只在生成成功时显示一次；密码、JWT 密钥、数据库密码、Token、Cookie 不进 Git、不写进公开的问题报告。
- 生成项目里本机的 `.env.local`、Docker 用的 `.env`、数据库备份文件都含秘密或业务数据，生成项目的 `.gitignore` 已忽略它们；处理方式见生成项目 README。
- 生成的是后台底座，**不是“所有场景都已验证的生产成品”**。上线前按生成项目 README 的「已知风险与待办」逐项评估，并在你自己的环境用真实数据库、HTTPS 和浏览器验收；不要沿用旧版本或他人环境的通过结论。
- 各版本的变化与验证边界写在对应的 [Release](https://github.com/stones-hub/taurus-x/releases) 说明里，升级前先读。
- 反馈问题时提供操作步骤、期望结果、实际提示和脱敏后的日志，**不要提供密码、JWT、Cookie 或完整的 `.env.local` / `.env`**。

## 许可证

本项目以 [Apache License 2.0](LICENSE) 发布。
