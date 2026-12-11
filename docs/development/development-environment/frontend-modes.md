# 本地前端运行模式

本地 Docker 环境可以在预编译前端和实时编译之间切换。两种模式都保留 Rails 的 `development` 环境；后端代码仍按开发模式重载，数据库和后台 worker 保持运行。

## 日常使用预编译前端

在已完成 Docker 开发环境初始化的仓库中，使用仓库自带的模式配置启动服务，然后一次性构建并切换。无需复制他人的本地配置：

```shell
bin/compose -f docker/dev/frontend/modes.yml up -d backend worker
bin/frontend-mode build
bin/frontend-mode static
```

继续通过 <http://localhost:3000> 使用应用。Rails 从 `public/assets/frontend/` 提供完整的前端资源，Node 和 esbuild 不再作为实时编译服务常驻。构建本身仍有短时内存峰值。

修改 TypeScript、前端样式、翻译或带前端代码的插件后，再运行 `bin/frontend-mode build`，等待 backend 启动完成后刷新页面。构建脚本会重启 backend，以更新已缓存的资源清单。纯后端改动通常不需要重新编译前端。

`static` 和 `build` 会等待后端登录页返回 HTTP 200 后再报告成功。`static` 还会核对后端实际加载的资源代理配置；原来的 frontend 会保留到这些检查成功后再停止运行。

构建使用 `development,low-memory`，显式关闭文件名哈希，保留所有动态分包和字体等资源。无哈希入口由 OpenProject 的资源查找逻辑直接读取，因此清单为 `{}`。脚本先暂存新产物，确认入口完整后替换；编译失败不会覆盖旧静态资源。如果发布后的自动回滚失败，脚本会保留备份并输出位置，供手动恢复。

## 修改前端时使用实时编译

```shell
bin/frontend-mode live
```

脚本启动 frontend，并等待样式和主脚本可访问后再切换后端的资源地址。随后修改前端代码即可自动重新编译。应用入口仍是 <http://localhost:3000>，4200 端口仅提供开发资源。

前端资源和后端页面的就绪检查各最多等待 180 秒。前端每次资源请求最多 15 秒，后端每次登录页请求最多 10 秒。后端就绪且实际资源代理配置匹配后才显示切换成功；切换失败会恢复原模式配置。如果设置了 `OPENPROJECT_DISABLE_DEV_ASSET_PROXY`，需先移除该设置才能使用实时编译模式。

完成前端开发后，重新构建当前代码并回到预编译模式：

```shell
bin/frontend-mode build
bin/frontend-mode static
```

`build` 保持调用前的运行模式；如果之前启用了实时编译，会暂时停止它以避免同时运行两套编译器，完成后恢复。

## 查看状态与配置

```shell
bin/frontend-mode status
bin/frontend-mode help
```

脚本自动在现有 Compose 配置之后加载仓库自带的模式配置：

- `docker/dev/frontend/modes.yml`：backend 读取可选的 `.env.frontend.local`，不再依赖 frontend；frontend 属于 `frontend-dev` profile，使用此配置启动时不会默认启动它。
- `docker-compose.override.yml`：仍可保存自己的端口等本机配置，模式脚本不要求此文件存在，也不修改它。
- `.env.frontend.local`：此文件被 Git 忽略，由模式脚本创建或更新。`OPENPROJECT_CLI_PROXY=` 表示预编译模式，`OPENPROJECT_CLI_PROXY=http://localhost:4200` 表示实时编译。切换时会保留文件中的其他配置。
- `frontend/angular.json`：已有 `low-memory` 配置用于关闭 Source Map。

Compose 的 `environment` 优先于 `env_file`。不要在其他覆盖配置中固定 `OPENPROJECT_CLI_PROXY`，否则脚本会检测到冲突并中止切换。模式配置使用 `!override`，需要 Docker Compose 2.24.4 或更新版本。

如果本地端口不同，执行脚本时通过 `OPENPROJECT_FRONTEND_URL` 和 `OPENPROJECT_BACKEND_URL` 指定可访问的前后端地址，默认分别为 `http://localhost:4200` 与 `http://localhost:3000`。

不要直接使用 `bin/compose start` 或 `bin/compose run` 来切换模式：它们会显式启动 frontend，但不会同步修改后端的资源地址。使用本页的 `bin/frontend-mode` 入口；需要手动启动服务时也应带上 `-f docker/dev/frontend/modes.yml`。

首次构建完成前不能直接停止 frontend，否则原有页面的样式和脚本将无法加载。无论选择哪种模式，邮件、项目复制等后台任务仍需要 worker；本脚本不会停止它。

OpenProject 官方也支持由 Rails 提供预编译资源，参见[从源码运行的说明](https://www.openproject.org/docs/development/development-environment/common-setup/#access-the-development-server-from-another-device)。此脚本针对本地 Docker 环境提供对应的低内存构建及切换入口。
