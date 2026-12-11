# 快速开始

[English](QUICKSTART.md) · [首页](README.zh-CN.md)

这是 Home Edge Bootstrap 最短的可执行路径。当前已实现的参考适配器面向运行官方
Asuswrt-Merlin、ShellCrash/ShellClash 与 Mihomo 兼容运行时的华硕网关；这不等于取得
“已验证”成熟阶段。

查看帮助和运行操作员预检通常只需数秒到几分钟。固件安装、运行时准备、部署和恢复会随
设备、网络和离线转移需求变化，不承诺固定完成时间。完整本地验证对首次只读探测是可选的，
可能需要数分钟，也可能明显更久。

本指南指向 v0.1.15；下载链接需要该发行版已发布，克隆命令需要对应标签已建立。v0.1.8 保留为未发布候选，不能当作已发布版本。

## 1. 取得文件并打开向导

**以下获取方式任选一种即可，不需要依次完成下载、克隆和安装。** 已有完整项目目录或可用桌面入口时直接复用。取得电脑上的文件、打开 TUI、向路由器部署是三个不同环节；打开向导不会自动安装或覆盖路由器。

| 你的情况 | 选择的方式 | 完整流程 |
|---|---|---|
| 首次使用，或需要准备离线运行时（推荐） | [发行版离线包（offline）](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/tag/v0.1.15) | 选对应系统的一个包与 `SHA256SUMS` → 校验 → 全部解压 → 打开下表入口 → 选择 **1**，按检测结果继续 |
| 路由器已有运行时，只需项目脚本与文档 | [发行版源码包（source）](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/tag/v0.1.15) | 选 `-source.zip` 或 `-source.tar.gz` 与 `SHA256SUMS` → 校验并解压 → 同样打开入口；该包不含运行时 |
| 已有 Git，想保留本地仓库 | Git 克隆 | 按下方命令明确保存位置 → 打开克隆目录中的同一入口；无需再下载另一份项目包 |
| 已有完整解压目录或克隆目录 | 复用现有目录 | 跳过获取，直接执行下方“打开并核实目录”；不同副本不要混用 |
| 已创建本机桌面入口 | 复用桌面入口 | 打开 `Home Edge Bootstrap` → 入口核实登记目录；目录失效时重新选择并核实 → 选择 **1** 接续 |
| 本机无法访问下载站 | 离线转移完整包 | 在可访问的设备上下载并校验发行包 → 转移包与校验文件 → 在本机校验、全部解压 → 打开同一入口 |

**公仓克隆与 source 包均不含 ShellCrash/Mihomo 离线载荷。** 可以打开向导、运行适用的诊断或管理已有运行时；若目标缺少运行时，应改选 offline 包并按向导准备，不要把源码下载当成运行时已安装。

**当前没有 npm、pnpm 或 npx 安装入口，也不要求 Node.js。** 每个包只取一种压缩格式；manifest、SBOM 和第三方完整对应源码用于审计，并不是要依次安装的部件。GitHub 自动生成的 `Source code` 归档不是契约发行包，优先使用项目明确命名的资产。具体包与校验步骤见[发布说明](docs/zh-CN/RELEASE_NOTES.md)。

### 按电脑系统打开同一入口

发行包、已有目录和桌面入口不需要 Git。**下表下载列仅供选择发行包的用户使用；已克隆或已有完整目录时只看启动文件，不必再次下载。**

| 你的电脑系统 | 下载哪个包 | 解压后打开哪个文件 |
|---|---|---|
| Windows | [ZIP 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.15/home-edge-bootstrap-v0.1.15-offline.zip) | 双击 `start.cmd` |
| macOS | [tar.gz 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.15/home-edge-bootstrap-v0.1.15-offline.tar.gz) | 双击 `start.command` |
| Linux | [tar.gz 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.15/home-edge-bootstrap-v0.1.15-offline.tar.gz) | 打开 `start.sh`，可选择“在终端运行” |

下载完在浏览器的下载记录中选择“在文件夹中显示”（Windows 常用 **Ctrl+J**），再**解压整个包**。可将解压文件夹保存在“文档”或自己的常用目录；不限定盘符、用户名或路径。不要在压缩包窗口内运行，也不要只取一个脚本。安装只需对应系统的一种包；校验文件和复制即用的校验步骤见 [发布说明](docs/zh-CN/RELEASE_NOTES.md)。

下载条件不足时，可以在可访问发布页的设备上下载并校验完整包，再离线转移。clone 也是有效取得方式，但不是普通用户的前提。上述系统是操作电脑；离线运行载荷仍面向当前参考设备适配器，不代表已支持所有设备架构。

### 打开并核实目录

在解压或 clone 的文件夹里，找到同时包含 `PROJECT`、`README` 和 `scripts` 的那一层，打开上表的入口。入口自动定位自身所在目录，核实项目标记与启动所需文件，并显示实际使用的 `project_dir`；不依赖当前终端目录，不要求 `.git` 存在。它检查的是启动结构，不是代码签名或整仓安全认证。

macOS 若系统要求确认来源，核对下载来源后按系统提供的“打开”流程处理；如果执行权限没有保留，可通过终端运行。Linux 不同桌面的脚本关联不同：没有“在终端运行”时，打开终端，输入 `sh `（末尾保留空格），把 `start.sh` 拖进去，再按回车。macOS 也支持这个替代入口，均无需先 `cd`。

初始语言按显式参数、有效的 HOME_EDGE_LANGUAGE 和系统界面语言选择；无信息时使用中文。每层输入 **L**、**language** 或 **9** 可切换中英文并留在当前页，详见 [语言规则](docs/zh-CN/LAUNCHER.md)。需要非交互参数时，可使用完整路径，例如 Windows 的 `& "D:\实际项目目录\start.cmd" -Language en`，或 macOS/Linux 的 `sh "/实际项目目录/start.sh" --lang en`。可将文件拖入终端自动填入路径，不必手抄。Windows 用户也可以在项目文件夹的资源管理器地址栏输入 `powershell` 并回车，终端会直接位于该目录。

### Git 克隆：保存在哪里，如何启动

只在选择克隆方式时执行。需要已安装 Git；没有 Git 就选发行包。下面固定到当前用户主目录下的 `home-edge-bootstrap`，执行后保留该目录。也可将目标改成自己的完整路径。目标已存在且非空时 Git 会拒绝克隆；复用已有项目或另选一个新目录，不要删除或覆盖已有内容。

Windows PowerShell:

```powershell
$GitCommand = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($GitCommand) {
  $ProjectDirectory = Join-Path $env:USERPROFILE "home-edge-bootstrap"
  & $GitCommand.Source clone --branch v0.1.15 --single-branch https://github.com/yiheng8023/home-edge-bootstrap-public.git $ProjectDirectory
  if ($? -and $LASTEXITCODE -eq 0) { & (Join-Path $ProjectDirectory "start.cmd") }
} else {
  Write-Host "未找到 Git；请改用上方发行包下载方式。"
}
```

macOS / Linux:

```sh
project_dir="$HOME/home-edge-bootstrap"
git clone --branch v0.1.15 --single-branch https://github.com/yiheng8023/home-edge-bootstrap-public.git "$project_dir" &&
  sh "$project_dir/start.sh"
```

克隆输出的目录就是项目位置；不需要先 `cd`。这里选择发行标签 `v0.1.15`，并非自动跟随开发分支；后续更新由你有意选择。电脑上已有项目不等于路由器已安装，实际安装状态仍由向导探测。

### 以后从固定入口进入

三种系统均可在向导里选择 **8：创建或更新本机桌面启动入口**。也可从文件夹直接打开对应的 `create-desktop-shortcut.cmd`、`create-desktop-shortcut.command` 或通过 `sh` 运行 `create-desktop-shortcut.sh`。

独立入口保存你选择的项目位置和目录实例身份，启动时重新检查；项目移动、删除、注册记录失效或旧路径被另一副本占用时，会引导重新选择，并再次核验。可用时使用系统文件夹选择器，否则提示输入路径；取消或输入结束不会执行项目。多个 clone 可以并存：目录内入口使用自身副本，独立入口使用你明确登记的副本，不进行全盘扫描或随便选择。Linux 若桌面要求“允许启动”，核对入口后按桌面提示完成；无桌面环境仍可使用终端入口。

登记目标与缓存启动文件均匹配当前副本且桌面指向该登记入口时，桌面设置报告 `shortcut_state=reused`。更新另一项目自有目标、不完整登记或已变化的缓存启动文件，须先输入 **REPLACE** 再输入 **APPLY**。无所有权的存储与无关桌面文件不能覆盖。此操作更新本机入口，不是重装路由器。

没有 Git、不能联网、没有桌面、缺少工具/权限、可选功能未安装等情况，按 [条件与恢复说明](docs/zh-CN/LAUNCHER.md) 选择可行路径。核心入口不要求华硕或梅林适配器存在；设备操作需要相应实现和目标能力，条件不足时说明缺项。打开菜单不会自动部署、更新运行时或改路由器；可写操作沿用明确确认和原有恢复流程。

### 帮助、语言与已有安装

菜单按 **1–9** 显示：1–3 常用操作，4–6 工具与帮助，7 维护，8 本机入口，9 语言。**6 / H / ? / help** 进入帮助子菜单；**0** 在主菜单退出，在子菜单返回。帮助、切换语言和导航不联网、不写项目，切换保留路由器和会话；EOF 退出整个向导。完整菜单和实际文档说明见 [启动契约](docs/zh-CN/LAUNCHER.md)。

选择 **1** 开始或接续，先读取所选路由器和路径的当前证据；已有项目默认诊断并复用会话。项目存在不等于健康验收；只有正面确认不存在才允许首次部署，未知所有权、外来内容、链接或异常探测会阻断。

**7 → 1** 刷新本项目，旧快捷键 **R** 仍直接进入刷新计划；审查目标、计划与可能替换旧备份的 `<项目路径>.prev` 后，精确输入 **REPLACE**、**APPLY**。刷新保留运行时／core 载荷，但可能改变受管集成和配置。**7 → 2** 审查项目退出，执行需 **DECOMMISSION**。

向导发现项目／目录／工具退化时阻断受影响动作，保留帮助、语言和退出；按报告恢复后再重试。详细边界见 [启动契约](docs/zh-CN/LAUNCHER.md)。

在 macOS 与 Linux 上，本地验证需要 Python 3。可使用 `python3`；仅当 `python` 指向 Python 3 时才可使用 `python`。不支持 Python 2。

短路径操作员预检使用菜单 **2：运行诊断**。下文直接命令属于高级接口：应在已核实项目目录内打开的终端
运行，或将每个相对脚本路径替换为该脚本的完整路径。退出向导不会改变原终端当前目录；选择副本前核对
入口显示的 `project_dir`。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\doctor.ps1
```

```sh
sh scripts/doctor.sh
```

仅检查宿主机且健康时，预期终态是 `doctor_state=local_ready_router_not_checked`；提供路由器
目标后，应按实际报告的 doctor 状态和下一步行动继续，不能把宿主机就绪当成路由器已验证。
缺少必需工具时先修复，再碰路由器。可选的深度离线 fixture checkout 检查使用
`scripts\verify-local.ps1` 或 `sh scripts/verify-local.sh`。成功时最后输出
`local_verification_state=ready`；失败会指出应先检查的门禁。fixture 不会对具体路由器、
固件构建、服务商或网络形成现场认证。

## 自动管理与手动选择

主菜单顶部的 **GitHub** 链接指向本发行版对应的仓库。彩色括号区分操作组，窄窗口会改为单列。**A → 4** 查看最近的匿名业务检查，**A → 8** 立即检查。先按[服务分流指南](docs/zh-CN/SERVICE_ROUTING.md)启用观察。无需独立策略组，检查不会切换线路，也无法确认登录后的对话是否成功。

**已安装，想单独设置 AI 服务？** 打开向导按 **A**，选 **4** 只读检查。换设备或订阅后，选 **2** 保存地区偏好，再选 **1** 逐项审查。选 **5** 可联网核对厂商地区列表。支持保留现有线路，详见[服务分流指南](docs/zh-CN/SERVICE_ROUTING.md)。此入口在当前源码中提供。

订阅刷新与线路自愈的权限分开。刷新验证节点变更、保留已选节点，并在准备期间选择发生变化时取消；它不替你判断哪个节点适合某项业务。低延迟和 `[AI]` 标签都不能保证应用可用。

自愈保留可达的当前路线。允许实写后，可在探测失败或显式地区约束不满足时，为明确受管的主选择器做故障切换。用 **准确且可写的选择器名称**设置 `HEAL_GROUP` 来限定权限；指定组不存在或不可写时停止。自动主组发现排除含中文“手动”或英文单词 `Manual` 的名字；显式指定这样的组，即表示有意授权自动管理它。嵌套切换默认关闭，角色策略另有启用与匹配控制；这些显式功能仍可能授权主组之外的变更。每次切换及补偿回滚前重新核对当前选择和候选成员，发现计划变化就取消。控制器没有已确认的原子比较交换 API，所以这不能消除读取到写入间的短竞态及同值 ABA。

当前 Merlin 参考适配器的现场覆盖设置位于 `/jffs/home-edge-bootstrap-state/policy.local`。如果其他组要保持人工控制，应保留嵌套切换关闭并关闭角色修改。本地源码、登记桌面入口、设备项目文件、活跃 helper 和实际加载规则是不同状态：只更新有差异的一层，并逐层验证。README 或 Git 提交变化本身不要求重装路由器；仅项目刷新保留运行时／内核载荷，但可能改变受管集成与配置，应用前应预览并保留恢复材料。


## 2. 准备路由器与恢复边界

声明目标前：

- 阅读[兼容性](docs/zh-CN/COMPATIBILITY.md)和[路由器基线](docs/zh-CN/ROUTER_BASELINE.md)。
- 保留独立软路由或端点回退，以及厂商恢复路径。
- 完成路由器首次登录，开启局域网 SSH 和 JFFS custom scripts/configs，并在预期局域网内管理。
- 订阅 URL 属于凭据，不得放入命令历史、issue 或支持归档。
- 运行时不存在时，使用单独校验过的离线发布物，不能让未验证代理路径成为自身安装前提。

先按准确型号和硬件修订版核对
[Asuswrt-Merlin 官方支持型号页](https://www.asuswrt-merlin.net/about)，再到
[官方下载页](https://www.asuswrt-merlin.net/download)确认当前构建；型号专属手册、原厂固件和
恢复工具以[华硕官方下载中心](https://www.asus.com/global/support/download-center/)为准。
华硕仍提供资料不代表梅林当前仍支持。刷写遵循
[梅林官方安装指南](https://github.com/RMerl/asuswrt-merlin.ng/wiki/Installation)；本项目不会下载或刷写固件。

当前 ASUS 手动更新页在选定固件文件后，可能无需再次点击“应用”便立即上传并重启。应把
“选定文件”视为写入边界：先导出路由器设置与 JFFS 备份，核对准确型号和官方摘要，保留
局域网管理路径，并在选定文件前预期一次临时断网。

代理可用前无法访问官网时，使用官方
[SourceForge 发布区](https://sourceforge.net/projects/asuswrt-merlin/files/)，或官方下载页当前列出的
其他官方入口。第三方社区或支持网站可能只面向某个国家或地区，也可能分发改版固件；不要
假定它是官方来源或在其他地区存在。可信来源均不可达时，在另一条可信网络取得并校验压缩包后
离线带回，否则停止。

## 3. 设置实际目标并核验 SSH 身份

请用路由器实际配置的 SSH 账户和局域网 IP 替换整个目标。下例既不是本项目创建的账户，也
不是发现路由器 IP 的办法：

```powershell
$Router = "<router-admin-user>@192.168.50.1"
```

```sh
router="<router-admin-user>@192.168.50.1"
```

变量只在当前终端有效；新开 PowerShell、Terminal 或 SSH 窗口后，必须重新设置 `$Router` 或
`router`。

首次探测前，通过独立可信渠道取得路由器 SSH 主机密钥指纹，例如本地控制台、固件提供的
指纹显示或可信操作员记录。不同界面并不一致，无法取得可信指纹时应停止。
`ssh-keyscan -t ed25519 192.168.50.1` 可以采集网络对端展示的密钥用于比对，但它本身不能证明身份。
指纹不一致时停止；不要为了继续而删除已保存密钥或关闭主机密钥检查。

## 4. 启动可接续、先只读的会话

编号式 `tui` 是菜单和导览入口；`run-bootstrap` 是可接续执行循环。两者都可启动流程，但绝不
能针对同一路由器同时运行两个可写会话。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run-bootstrap.ps1 -Router $Router -NoPause
```

```sh
sh scripts/run-bootstrap.sh --no-pause "$router"
```

循环会在 `logs/bootstrap/<router-id>/` 下保存 `state.env` 和日志，收官前保留会话。
SSH 默认用持久的 `~/.ssh/known_hosts`（Windows 为 `%USERPROFILE%\.ssh\known_hosts`）核验路由器，
也可用 `KNOWN_HOSTS_FILE` 指定已经核实的记录。连接新路由器前，请从可信渠道核对指纹，再用交互式
SSH 保存匹配的密钥。旧会话的可信指纹文件可通过该变量继续使用。预期暂停或终态标记：

- `bootstrap_state=waiting_prerequisite`：修复所列宿主机/路由器前置条件，再运行同一命令。
- `bootstrap_state=waiting_manual`：同时阅读 `next_action_code` 和 `next_action_command`，完成
  所列人工动作，再运行同一 bootstrap 命令。
- `bootstrap_state=pass`：最终安装门禁通过。
- `bootstrap_state=accepted_boundary`：仍有已审阅人工例外；证据弱于完整通过。

需要操作者行动时，循环会输出两个下一步字段；它先执行只读能力探测，并在可写动作前准备
`--dry-run` 行为。

## 5. 审查每次写入并保留回滚

检查准确目标、受管路径、能力不匹配、已接受边界、备份和回滚命令。部署写入要求精确令牌
`APPLY`，开启真实自愈要求 `ENABLE`，提示式回滚要求 `ROLLBACK`。EOF、中断、无效输入或其他
回答都会取消动作。

当前项目 kit 位于 `/jffs/home-edge-bootstrap`；存在旧 kit 时保留到
`/jffs/home-edge-bootstrap.prev`，并报告 `rollback_available=0|1` 和准确回滚命令。运行时配置
备份是另一类制品，默认位于 `/jffs/home-edge-bootstrap-state/backups/runtime`。apply 健康失败时不要开启自愈。

### 项目退出是独立生命周期操作

先运行计划，审查精确删除/保留集合后才应用：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\decommission-merlin.ps1 -Router $Router -NoPause
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\decommission-merlin.ps1 -Router $Router -Apply -Confirmation DECOMMISSION -NoPause
```

```sh
sh scripts/decommission-merlin.sh "$router"
sh scripts/decommission-merlin.sh "$router" --apply --confirm DECOMMISSION
```

项目退出只删除项目辅助脚本、精确项目注册、经过校验的 kit 变体和默认可再生缓存。它保留
`/jffs/home-edge-bootstrap-state`、操作者订阅与策略文件、恢复备份、Asuswrt-Merlin 固件以及
外部 ShellCrash/Mihomo 运行时。回滚恢复上一版项目 kit；项目退出移除项目控制面；运行时卸载
遵循运行时维护者流程；固件恢复遵循[华硕官方下载中心](https://www.asus.com/global/support/download-center/)
和[梅林官方指南](https://github.com/RMerl/asuswrt-merlin.ng/wiki/Installation)。本项目不替代通用刷机教程。

## 6. 运行最终门禁

在使用该路由器的客户端上运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-client-topology.ps1 -Router $Router
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-installation-closeout.ps1 -Router $Router -RunClientCheck
```

```sh
sh scripts/check-client-topology.sh "$router"
sh scripts/check-installation-closeout.sh "$router" --run-client-check
```

纯路由器主路径通过会报告 `client_topology_mode=router_primary` 和
`installation_closeout_state=pass`。本地代理/TUN 可能产生 `client_runtime_present`；只有明确采用
兜底或混合模式时才接受。

## 7. 仅在需要时导出支持证据

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\export-support-bundle.ps1 -Router $Router
```

```sh
sh scripts/export-support-bundle.sh "$router"
```

成功时报告 `support_bundle_state=ready` 和 `support_bundle_archive=<path>`。默认归档根目录在
Windows 上是 `C:\tmp\home-edge-support-bundles`，在 macOS/Linux 上是
`/tmp/home-edge-support-bundles`。支持包会脱敏，但附加前仍须逐个检查文件。

## 术语表

- **目标（target）**：正在检查或修改的路由器账户与地址。
- **能力（capability）**：某步骤需要且已观测到的能力，例如 SSH、JFFS 或运行时端点。
- **受管路径（managed path）**：框架被允许创建、替换、备份或删除的路径。
- **目标会话（target session）**：`logs/bootstrap/<router-id>/` 下可接续的状态与证据。
- **支持分类**：某目标的声明证据级别，不代表每台设备都经过认证。
- **已接受边界**：经明确审阅的人工例外，不是强通过。

## 快速故障排查

| 现象 | 第一处理动作 |
|---|---|
| 缺少 Python 3 或其他本地工具 | 安装所列工具，再运行 `doctor` |
| SSH 不可达或认证失败 | 核对实际局域网 IP、已配置 SSH 账户、局域网 SSH 设置和可达性 |
| 主机指纹不可得或不一致 | 停止并通过独立可信渠道核验；不要绕过检查 |
| 缺少 JFFS | 开启 custom scripts/configs；固件要求时重启，再运行同一会话 |
| apply 后运行时不健康 | 不要开启自愈；使用已报告回滚并检查会话日志 |
| 自愈注册不完整 | 先检查状态，再仅修复项目自有生命周期条目 |
| `decommission_state=partial` 或 `blocked` | 停止后续写入，保留报告的稳定状态根目录，检查 `failed_action` 与 `next_action_code`；只有理解边界后才重新运行计划 |

详细诊断、架构、适配器成熟度、无代理恢复和贡献说明见
[完整 README](README.zh-CN.md)。


## 可选的节点订阅自动刷新

运行时、私有订阅和控制密钥已经配置后，在操作电脑构建解析桥并提供站点分组匹配 JSON：

```sh
sh scripts/build-subscription-parser.sh .tmp/subscription-parser
APPLY=1 sh scripts/enable-subscription-auto.sh "$router" SITE_FILTERS.json
```

开发机需要 Go；路由器不安装 Go。启用入口使用已经保存的私有订阅，不输出凭据。
核对 `home-edge-subscription-auto.sh --status` 和唯一的 `home_edge_subscription` 任务。
默认每天刷新，按需触发有冷却、退避、验证和回退；不覆盖手动选中节点。
此功能属于当前源码，不追溯修改历史 v0.1.4 下载包。
