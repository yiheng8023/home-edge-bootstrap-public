# Home Edge Bootstrap

[English](README.md) | 简体中文

本指南指向 v0.1.19；下载链接需要该发行版已发布，克隆命令需要对应标签已建立。v0.1.8 保留为未发布候选，不能当作已发布版本。

**已有路由器升级**　先看[本版变更](docs/zh-CN/RELEASE_NOTES.md)。只更新项目时，电脑仅发送适配器清单内的文件，保留已安装内核。自动选路须另行验证控制器能力和当前配置，手动选择仍可用。

## 首次进入：取得文件、打开向导、保存入口

**以下获取方式任选一种即可，不需要依次完成下载、克隆和安装。** 已有完整项目目录或可用桌面入口时直接复用。取得电脑上的文件、打开 TUI、向路由器部署是三个不同环节；打开向导不会自动安装或覆盖路由器。

| 你的情况 | 选择的方式 | 完整流程 |
|---|---|---|
| 首次使用，或需要准备离线运行时（推荐） | [发行版离线包（offline）](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/tag/v0.1.19) | 选对应系统的一个包与 `SHA256SUMS` → 校验 → 全部解压 → 打开下表入口 → 选择 **1**，按检测结果继续 |
| 路由器已有运行时，只需项目脚本与文档 | [发行版源码包（source）](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/tag/v0.1.19) | 选 `-source.zip` 或 `-source.tar.gz` 与 `SHA256SUMS` → 校验并解压 → 同样打开入口；该包不含运行时 |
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
| Windows | [ZIP 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.19/home-edge-bootstrap-v0.1.19-offline.zip) | 双击 `start.cmd` |
| macOS | [tar.gz 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.19/home-edge-bootstrap-v0.1.19-offline.tar.gz) | 双击 `start.command` |
| Linux | [tar.gz 启动包](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/download/v0.1.19/home-edge-bootstrap-v0.1.19-offline.tar.gz) | 打开 `start.sh`，可选择“在终端运行” |

下载完在浏览器的下载记录中选择“在文件夹中显示”（Windows 常用 **Ctrl+J**），再**解压整个包**。可将解压文件夹保存在“文档”或自己的常用目录；不限定盘符、用户名或路径。不要在压缩包窗口内运行，也不要只取一个脚本。安装只需对应系统的一种包；校验文件和复制即用的校验步骤见 [发布说明](docs/zh-CN/RELEASE_NOTES.md)。

下载条件不足时，可以在可访问发布页的设备上下载并校验完整包，再离线转移。clone 也是有效取得方式，但不是普通用户的前提。上述系统是操作电脑；离线运行载荷仍面向当前参考设备适配器，不代表已支持所有设备架构。

### 打开并核实目录

在解压或 clone 的文件夹里，找到同时包含 `PROJECT`、`README` 和 `scripts` 的那一层，打开上表的入口。入口自动定位自身所在目录，核实项目标记与启动所需文件，并显示实际使用的 `project_dir`；不依赖当前终端目录，不要求 `.git` 存在。它检查的是启动结构，不是代码签名或整仓安全认证。

macOS 若系统要求确认来源，核对下载来源后按系统提供的“打开”流程处理；如果执行权限没有保留，可通过终端运行。Linux 不同桌面的脚本关联不同：没有“在终端运行”时，打开终端，输入 `sh `（末尾保留空格），把 `start.sh` 拖进去，再按回车。macOS 也支持这个替代入口，均无需先 `cd`。

初始语言按显式参数、有效的 HOME_EDGE_LANGUAGE 和系统界面语言选择；无信息时使用中文。需要非交互参数时，可使用完整路径，例如 Windows 的 `& "D:\实际项目目录\start.cmd" -Language en`，或 macOS/Linux 的 `sh "/实际项目目录/start.sh" --lang en`。可将文件拖入终端自动填入路径，不必手抄。Windows 用户也可以在项目文件夹的资源管理器地址栏输入 `powershell` 并回车，终端会直接位于该目录。

### Git 克隆：保存在哪里，如何启动

只在选择克隆方式时执行。需要已安装 Git；没有 Git 就选发行包。下面固定到当前用户主目录下的 `home-edge-bootstrap`，执行后保留该目录。也可将目标改成自己的完整路径。目标已存在且非空时 Git 会拒绝克隆；复用已有项目或另选一个新目录，不要删除或覆盖已有内容。

Windows PowerShell:

```powershell
$GitCommand = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($GitCommand) {
  $ProjectDirectory = Join-Path $env:USERPROFILE "home-edge-bootstrap"
  & $GitCommand.Source clone --branch v0.1.19 --single-branch https://github.com/yiheng8023/home-edge-bootstrap-public.git $ProjectDirectory
  if ($? -and $LASTEXITCODE -eq 0) { & (Join-Path $ProjectDirectory "start.cmd") }
} else {
  Write-Host "未找到 Git；请改用上方发行包下载方式。"
}
```

macOS / Linux:

```sh
project_dir="$HOME/home-edge-bootstrap"
git clone --branch v0.1.19 --single-branch https://github.com/yiheng8023/home-edge-bootstrap-public.git "$project_dir" &&
  sh "$project_dir/start.sh"
```

克隆输出的目录就是项目位置；不需要先 `cd`。这里选择发行标签 `v0.1.19`，并非自动跟随开发分支；后续更新由你有意选择。电脑上已有项目不等于路由器已安装，实际安装状态仍由向导探测。

### 以后从固定入口进入

三种系统均可在向导里选择 **8：创建或更新本机桌面启动入口**。也可从文件夹直接打开对应的 `create-desktop-shortcut.cmd`、`create-desktop-shortcut.command` 或通过 `sh` 运行 `create-desktop-shortcut.sh`。

独立入口保存你选择的项目位置和目录实例身份，启动时重新检查；项目移动、删除、注册记录失效或旧路径被另一副本占用时，会引导重新选择，并再次核验。可用时使用系统文件夹选择器，否则提示输入路径；取消或输入结束不会执行项目。多个 clone 可以并存：目录内入口使用自身副本，独立入口使用你明确登记的副本，不进行全盘扫描或随便选择。Linux 若桌面要求“允许启动”，核对入口后按桌面提示完成；无桌面环境仍可使用终端入口。

登记目标与缓存启动文件均匹配当前副本且桌面指向该登记入口时，桌面设置报告 `shortcut_state=reused`。更新另一项目自有目标、不完整登记或已变化的缓存启动文件，须先输入 **REPLACE** 再输入 **APPLY**。无所有权的存储与无关桌面文件不能覆盖。此操作更新本机入口，不是重装路由器。

没有 Git、不能联网、没有桌面、缺少工具/权限、可选功能未安装等情况，按 [条件与恢复说明](docs/zh-CN/LAUNCHER.md) 选择可行路径。核心入口不要求华硕或梅林适配器存在；设备操作需要相应实现和目标能力，条件不足时说明缺项。打开菜单不会自动部署、更新运行时或改路由器；可写操作沿用明确确认和原有恢复流程。

### 帮助、语言与已有安装

输入 **H** 查看帮助，**L** 切换中英文。**0** 在子菜单返回，在主菜单退出。要查看或调整 AI 服务分流，在主菜单输入 **A**。

选择 **1** 开始或接续，先读取所选路由器和路径的当前证据；已有项目默认诊断并复用会话。项目存在不等于健康验收；只有正面确认不存在才允许首次部署，未知所有权、外来内容、链接或异常探测会阻断。

**7 → 1** 刷新本项目，旧快捷键 **R** 仍直接进入刷新计划；审查目标、计划与可能替换旧备份的 `<项目路径>.prev` 后，精确输入 **REPLACE**、**APPLY**。刷新保留运行时／core 载荷，但可能改变受管集成和配置。**7 → 2** 审查项目退出，执行需 **DECOMMISSION**。

缺少工具或找不到项目时，按提示修复后重试。详见[完整菜单与恢复方法](docs/zh-CN/LAUNCHER.md)。

最短路径：[快速开始](QUICKSTART.zh-CN.md)。

发布下载：[GitHub Releases](https://github.com/yiheng8023/home-edge-bootstrap-public/releases) ·
[应该下载哪些文件](https://github.com/yiheng8023/home-edge-bootstrap-public/releases/tag/v0.1.19) ·
[发布契约](docs/zh-CN/PUBLIC_RELEASE.md)。

Home Edge Bootstrap 是面向家庭与中小组织网络边缘的能力驱动型启动、恢复与韧性框架。
它将未准备好的边缘网关渐进式引导为可观测、可恢复、可自愈的代理路径，同时把必须由人
判断的事项保留为明确边界。

当前已实现的参考适配器面向运行官方 Asuswrt-Merlin 的华硕路由器，并使用
ShellCrash/ShellClash 与 Mihomo 兼容运行时。这是首个已实现适配器，不是永久架构边界，
也不代表该适配器已经取得“已验证”成熟阶段。Windows、macOS 与 Linux 是当前声明能力
边界内的操作宿主机系列。

框架复用成熟代理运行时及其既有管理界面，不重复实现代理核心或仪表盘。未来可通过独立
适配器接入其他设备、固件和运行时系列，但必须先明确并验证相应能力、安全、恢复、证据和
维护契约。

## 系统各部分如何协作

操作者电脑运行引导器；受支持的路由器运行受管脚本及既有代理运行时。实线表示操作流程或网络路径，虚线表示观测或在已配置权限内的管理关系。

```mermaid
flowchart TB
  subgraph Local["操作者电脑：Windows / macOS / Linux"]
    Files["完整项目目录<br/>发行包、克隆、离线传递任选一种"]
    Entry["目录内启动入口或已登记桌面入口"]
    Guide["TUI 引导器<br/>帮助、诊断、会话与计划"]
    Confirm{"审查目标与计划<br/>确认所选操作？"}
    Device["设备操作<br/>当前 Merlin 参考实现"]
    Files --> Entry --> Guide --> Confirm
    Confirm -->|取消| Guide
    Confirm -->|精确确认| Device
  end
  subgraph Router["受支持的路由器"]
    Kit["项目自有脚本、策略与恢复状态"]
    Observe["健康检查<br/>按配置启用的自愈与订阅更新"]
    Runtime["既有外部运行时<br/>ShellCrash / Mihomo"]
    Gateway["路由器网络路径<br/>按规则直连或代理"]
    Kit --> Observe
    Observe -.->|只读或受限管理| Runtime
    Runtime -.->|路由策略| Gateway
  end
  Device -->|已确认的项目操作| Router
  Guide -.->|只读诊断| Observe
  Clients["家庭终端"] --> Gateway --> Internet["互联网服务"]
```

打开引导器不等于部署路由器。本机帮助不需要路由器；所选诊断可能联系路由器。设备写入必须输入对应操作的精确确认词，自动管理则按其独立启用策略执行。图表达职责分工；既有部署、回滚和自愈流程仍含 Merlin 集成，不声称已完全隔离所有适配器或支持尚未实现的设备。详见[架构说明](docs/zh-CN/ARCHITECTURE.md)与[启动和恢复](docs/zh-CN/LAUNCHER.md)。

## 自动管理与手动选择

主菜单顶部的 **GitHub** 链接指向本发行版对应的仓库。彩色括号区分操作组，窄窗口会改为单列。**A → 4** 查看最近的匿名业务检查，**A → 8** 立即检查。先按[服务分流指南](docs/zh-CN/SERVICE_ROUTING.md)启用观察。无需独立策略组，检查不会切换线路，也无法确认登录后的对话是否成功。 **A → C** 可在本机逐项核对客户端能否实际收发，无需提供账号信息。

**已安装，想单独设置 AI 服务？** 打开向导按 **A**，选 **4** 只读检查。换设备或订阅后，选 **2** 保存地区偏好，再选 **1** 逐项审查。选 **5** 可联网核对厂商地区列表。Antigravity 的登录、账号和模型接口单独检查，需明确指定地区才会提出分流方案。支持保留现有线路，详见[服务分流指南](docs/zh-CN/SERVICE_ROUTING.md)。此入口在当前源码中提供。

v0.1.11 引入[语义服务健康](docs/zh-CN/SERVICE_ROUTING.md)：产品中立策略与只读 HTTP/S 代理观察器共用策略判断；独立 Mihomo/梅林控制适配器保留手动选择，默认仅选 Gemini，须明确启用 auto 并具备有效加载绑定。匿名登录／挑战／限流保持 unknown，不触发故障切换；一次已登录人工回复验收不证明已经实现账户或生成能力的自动检测。

订阅刷新与线路自愈的权限分开。刷新验证节点变更、保留已选节点，并在准备期间选择发生变化时取消；它不替你判断哪个节点适合某项业务。低延迟和 `[AI]` 标签都不能保证应用可用。

`HEAL_GROUP` 限定要管理的**准确且可写的选择器名称**，指定组不可写或不存在时停止。自动发现跳过含“手动”或英文单词 `Manual` 的组。启用[主线路质量检查](docs/zh-CN/SERVICE_ROUTING.md#主线路质量检查)后，先确认当前线路连续异常，再隔离检查候选的业务响应和下载速度。切换后重新验证，失败时核对选择再回退。质量模式保护手动组及 `pinned_routes`，旧版可达性模式仍允许显式指定手动组。普通受管成员需加入固定名单才能长期保持。控制器缺少原子比较交换，最后一次读取与写入之间的改选或同值 ABA 仍可能无法识别。

当前 Merlin 参考适配器的现场覆盖设置位于 `/jffs/home-edge-bootstrap-state/policy.local`。如果其他组要保持人工控制，应保留嵌套切换关闭并关闭角色修改。本地源码、登记桌面入口、设备项目文件、活跃 helper 和实际加载规则是不同状态：只更新有差异的一层，并逐层验证。README 或 Git 提交变化本身不要求重装路由器；仅项目刷新保留运行时／内核载荷，但可能改变受管集成与配置，应用前应预览并保留恢复材料。


## 从这里开始

选择或刷写路由器前，先按准确型号和硬件修订版核对
[Asuswrt-Merlin 官方支持型号页](https://www.asuswrt-merlin.net/about)，再到
[官方下载页](https://www.asuswrt-merlin.net/download)确认当前确有对应构建；型号专属的
手册、原厂固件和恢复工具以[华硕官方下载中心](https://www.asus.com/global/support/download-center/)
为准。华硕仍提供该型号资料，并不等于 Asuswrt-Merlin 当前仍支持。修改设置前先阅读
[路由器基线](docs/zh-CN/ROUTER_BASELINE.md)。

刷写步骤遵循[梅林官方安装指南](https://github.com/RMerl/asuswrt-merlin.ng/wiki/Installation)；本项目
不会下载或刷写路由器固件。项目官网不可达时，使用官方
[SourceForge 发布区](https://sourceforge.net/projects/asuswrt-merlin/files/)，或梅林官方下载页当前
列出的其他官方下载入口。第三方社区或支持网站可能只面向某个国家或地区，也可能分发改版固件；
不假定其他国家或地区存在对应站点，也不要把它当作官方来源。

三种系统的下文相对脚本示例均适用于已核实 `project_dir` 的项目内终端；否则使用各脚本完整路径。
启动或退出向导不会改变原终端当前目录。普通使用继续通过菜单完成。

高级命令入口（可选）：在文件资源管理器中打开解压后的项目文件夹，点击地址栏输入 `powershell` 并回车，终端会直接位于正确目录。然后运行：

```powershell
.\start.cmd -Language en
.\start.cmd -Help
```

如果已经打开了别处的终端，使用完整路径，不要假定当前目录：

```powershell
& "C:\你的解压文件夹\start.cmd"
```

```sh
sh "/你的解压目录/start.sh"
```

将示例路径换成实际解压目录，或直接将启动文件拖入终端自动填入路径。开发者仍可 clone 仓库；普通使用者不需要先安装 Git。

在 macOS 与 Linux 上，本地验证需要 Python 3。可使用 `python3`；仅当 `python` 指向 Python 3 时才可使用 `python`。不支持 Python 2。

## 完成标准

只有目标自身的证据同时满足以下条件，才可将该目标视为可用：

- 已具备必需的宿主机、SSH、固件、持久化存储、shell 与运行时能力。
- 路由器基线不存在尚未处理、也未由操作者明确接受的行动项。
- 任何写入前，dry-run 计划都已明确目标、受管路径、备份和回滚路径。
- 运行时已消费通过校验的订阅或配置，且没有暴露订阅凭据。
- 健康检查能够发现并查询运行时，而不是依赖固定 controller 端口。
- 在理解路线选择与回退行为之前，自愈保持 dry-run。
- 客户端侧检查确认了预期拓扑，没有把终端代理静默当成路由器路径证据。
- 声明目标及已接受边界的最终安装门禁通过。

合成 fixture 证明的是脚本行为，不会认证具体路由器、固件构建、服务商或网络。应用变更前
请阅读[兼容性](docs/zh-CN/COMPATIBILITY.md)。

独立客户端代理与受管网关分开；用户可以在单台设备优先使用它，同时保留路由器服务。只读检查报告能力和不确定性，不停止客户端或修改手动选择。进程／端口存在不证明应用流量归属或自动回退，见[客户端共存](docs/zh-CN/ARCHITECTURE.md#独立客户端代理与网关共存)。

## 引导式 TUI

零新增依赖的 TUI 是常规交互入口。它是编号式向导，不是仪表盘：路由器固件、ShellCrash、
软路由和终端代理继续使用各自管理界面。向导调用已有诊断、启动、离线恢复、回滚和支持包
导出脚本，不复制这些脚本的状态机。

引导按以下顺序渐进执行：

1. 不连接路由器，先检查本机前置条件与文档。
2. 声明目标，再通过 SSH 执行只读能力探测。
3. 审查 `--dry-run` 部署计划，包括备份与回滚信息。
4. 只有计划可接受时，才输入精确令牌 `APPLY`。
5. 先验证运行时和客户端拓扑；只有确实准备开启真实自愈时，才输入精确令牌 `ENABLE`。
6. 只有确实准备执行提示中的回滚时，才输入精确令牌 `ROLLBACK`。
7. 生成脱敏支持包后，逐个检查文件，再决定是否共享。

EOF、中断、无效输入或任何不符合要求的确认内容都会取消可写动作。

## 架构与产品边界

框架将通用控制契约与适配器实现分离：

- 通用层定义任务入口、能力检查、plan/apply 分离、备份、回滚、恢复、秘密处理、证据和
  收官行为。
- 适配器把这些契约映射到具体设备、固件、文件系统、服务管理器与运行时组合。
- 成熟第三方运行时继续负责流量处理和自身运维界面。
- 回退路径保持运维独立；回退成功不能证明路由器路径工作正常。

| 领域 | 当前公开范围 | 边界 |
| --- | --- | --- |
| 已实现参考适配器 | 运行官方 Asuswrt-Merlin 的华硕网关 | 仅为首个实现；不是永久产品边界，也不是“已验证”成熟度声明 |
| 代理运行时 | ShellCrash/ShellClash 与 Mihomo 兼容运行时 | 项目负责协调并验证路径，不替代运行时或其仪表盘 |
| 操作宿主机 | Windows、macOS 或 Linux | 不同宿主机的命令与可用能力不同 |
| 离线恢复 | 源码 checkout；存在时另用经过独立校验的离线发布物 | 源码 checkout 不代表已经包含运行时载荷 |
| 回退路径 | 独立软路由或端点回退 | 用于保留恢复访问能力，但不会认证路由器路径 |
| 自动化 | 对安全、边界明确且可验证的动作自动化 | 刷固件、购买服务、凭据、信任判断与最终接受仍由人负责 |

详见[架构](docs/zh-CN/ARCHITECTURE.md)、[无代理前置约束](docs/zh-CN/NO_WALL_BOOTSTRAP.md)
与[威胁模型](docs/zh-CN/THREAT_MODEL.md)。

## 适配器与支持模型

适配器成熟度和目标支持分类是两个独立维度：

- 适配器成熟度描述实现责任与证据：外部集成、实验性适配器、社区维护适配器或已验证适配器。
- 目标支持分类描述适配器对某一目标的判断：`supported`、`supported_needs_manual`、
  `accepted_modified`、`unknown` 或 `unsupported`。

当前 Merlin 实现是已实现参考适配器；这一角色不等于取得“已验证”成熟阶段。公开兼容性
矩阵当前只包含政策声明与合成 fixture 证据，现场证据集合有意保持为空，因此其中列出的目标
路径保持为 `unknown`，直到目标专用证据能够建立其他分类。

未来适配器在具备明确维护者，以及边界清晰的能力、安全、恢复、证据、维护、迁移和项目退出契约，
并具备合成 fixture、回滚行为、不含敏感信息的诊断、
双语操作说明和与支持声明相匹配的证据路径之前，应保持为外部实现。接纳与成熟度调整由维护者
通过审查决定；受欢迎程度或与现有代理方案相似不能替代证据。

## 稳定状态与安全项目退出

可替换项目代码位于 `/jffs/home-edge-bootstrap`；保留的操作者与恢复状态位于
`/jffs/home-edge-bootstrap-state`。部署、回滚和项目退出都会保留稳定状态。项目退出默认先生成
计划，只删除经审查的项目辅助脚本、精确注册、经过校验的 kit 变体和默认可再生缓存；它不会
删除订阅、本地策略、恢复备份、Asuswrt-Merlin 固件或外部 ShellCrash/Mihomo 运行时。准确命令见
[快速开始](QUICKSTART.zh-CN.md)。运行时卸载和固件恢复仍是彼此独立的维护者/厂商操作。

## 源码 checkout 与离线恢复

本仓库是项目源码 checkout，包含脚本、文档与合成离线 fixture。它可以配置既有受支持
运行时，但不代表全新安装所需的运行时载荷已经包含在源码中。

单独发布的离线发布物可以包含受校验和约束的运行时载荷、第三方许可证、完整对应源码、
SPDX SBOM 与发布清单。解压前必须校验发布物摘要。制品可用性不会扩大已声明的设备、固件、
架构或支持边界。

下载时从 [GitHub Releases](https://github.com/yiheng8023/home-edge-bootstrap-public/releases)
开始。普通用户只需按操作电脑选择一个归档，并同时下载 `SHA256SUMS`，不需要把 GitHub
显示的所有文件全部下载。[发布说明](docs/zh-CN/RELEASE_NOTES.md)提供
Windows/macOS/Linux 下载矩阵，以及只校验所选资源的命令；[公开发布契约](docs/zh-CN/PUBLIC_RELEASE.md)
说明源码包与离线包的区别、manifest、SBOM、完整对应源码文件，以及 GitHub 自动生成的
**Source code** 为什么不是安装包。

这一区分用于保护无代理前置路径：在 `proxy_state=verified` 之前，必需步骤不能依赖代理已经
可用。应使用本地 checkout、局域网管理、局域网 SSH、目标上已有文件，或此前已校验的离线
发布物。互联网下载只能作为可选准备来源，不能成为必需恢复步骤。

## 安全与人工边界

- 自行核验 SSH 主机密钥；不要关闭主机密钥检查。
- 测试网关变更时，保留独立管理或恢复路径。
- 输入 `APPLY` 前，审查 dry-run 目标、路径、备份与回滚命令。
- 只有理解 dry-run 和回退行为后，才开启真实自愈；该写入需要精确令牌 `ENABLE`。
- 订阅 URL 属于凭据。绝不能提交到仓库、粘贴到 issue 或放入支持归档。
- 分享脱敏支持包前，逐个检查其中的文件。
- 不要把 fixture 成功、品牌知名度或单个目标成功扩展为更宽泛的兼容性声明。

对于账号、支付、注册及其他身份敏感操作，普通连通性或最低延迟出口不能证明出口身份稳定、
适用。自动选路与自愈可能在多次尝试之间改变出口。本项目可以暴露并约束这一连续性边界，
但不承诺平台接受、地区资格或交易成功。

## 渐进式操作路径

1. 阅读[快速开始](QUICKSTART.zh-CN.md)与[兼容性](docs/zh-CN/COMPATIBILITY.md)。
2. 运行 TUI 帮助和本地验证；这些路径不会连接路由器。
3. 确认宿主机工具，并准备独立回退或管理路径。
4. 声明目标，执行只读能力与基线检查。
5. 审查部署 dry-run 与明确的回滚路径。
6. 只有输入 `APPLY` 后才应用，并保留报告的备份。
7. 通过文档定义且不暴露敏感信息的路径提供订阅。
8. 验证运行时、路由器与客户端拓扑。
9. 自愈 dry-run 证据可接受后，再开启真实自愈。
10. 运行最终安装门禁，并保留恢复所需的非秘密证据。

任何阶段不能建立所需证据时，都应停在该边界，不得把证据缺失改写成接受结论。

## 本地验证

本地验证不会连接路由器或网络：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify-local.ps1
```

```sh
sh scripts/verify-local.sh
```

这些命令验证公开 checkout 与合成 fixture，不会替代目标能力检查、现场观察或
[发布就绪边界](docs/zh-CN/RELEASE_READINESS.md)中的发布专用门禁。

## 支持、安全与贡献

- 使用与设计问题：[支持说明](SUPPORT.zh-CN.md)
- 兼容性证据与未来适配器提案：
  [结构化 Issue 表单](https://github.com/yiheng8023/home-edge-bootstrap-public/issues/new/choose)
- 机密漏洞报告：[安全政策](SECURITY.zh-CN.md)
- 聚焦且可复现的变更：[贡献指南](CONTRIBUTING.zh-CN.md)
- 维护者权责与证据规则：[治理](GOVERNANCE.zh-CN.md)
- 第三方许可：[第三方声明](THIRD_PARTY_NOTICES.md)
- 可复用项目图文与无障碍文本：[媒体包](media/MEDIA_KIT.md)

社区支持按力所能及原则提供。赞助不会形成服务级承诺、保证、响应优先级、发布承诺或功能权利。

## 自愿赞助

如果 Home Edge Bootstrap 对你有帮助，并且你愿意支持项目的持续维护、文档、测试与社区工作，
诚挚感谢任意金额的自愿赞助。赞助完全自愿，不购买支持优先级、功能、发布决策或技术影响力。

- 人民币赞助可以扫描下方微信支付或支付宝收款码。
- 跨境赞助或其他受支持币种可以使用
  [PayPal 付款链接](https://www.paypal.com/ncp/payment/LNTF8KXGJXMZY)。实际可用币种、付款方式、
  换汇与手续费以 PayPal 结算页为准，并可能因国家或地区而异。

付款前请核对结算页面显示的收款方。感谢你对项目的支持。

<table>
  <tr>
    <td align="center"><strong>微信支付（人民币）</strong><br><img src="docs/assets/sponsoring/wechat-pay.png" alt="微信支付自愿赞助收款码" width="280"></td>
    <td align="center"><strong>支付宝（人民币）</strong><br><img src="docs/assets/sponsoring/alipay.png" alt="支付宝自愿赞助收款码" width="280"></td>
  </tr>
</table>

完整的自愿赞助与治理边界见[赞助说明](SPONSORING.zh-CN.md)。

## 仓库结构

```text
adapters/    设备与固件适配器；当前实现面向 Asuswrt-Merlin
bundle/      离线运行时契约与发布时填充的载荷位置
config/      可移植策略、兼容性、锁与 SBOM 数据
docs/        架构、恢复、兼容性、威胁与发布说明
media/       可复现公开图文、源文案、清单与无障碍文本
scripts/     引导操作、部署、恢复、验证与 fixture 入口
```

项目原创内容采用 Apache-2.0。打包或引用的第三方组件继续适用各自许可证与对应源码义务；
参见[第三方声明](THIRD_PARTY_NOTICES.md)。

## 订阅刷新与面板默认值

当前源码新增可选的周期与按需节点更新：每五分钟检查，正常每天获取一次；可用率连续
三次明显下降时可提前刷新，但须通过上网、冷却和退避检查。内容未变不重载；有变化时
保留本地规则、策略组和手动选择，先隔离验证，再取得不强制重建监听器的同步重载确认，
网络验证失败自动回退。订阅删除手动选中节点时报告冲突，不静默换选择。

Yacd-meta 初始默认：延迟从小到大、隐藏不可用节点、关闭自动断开旧连接；已保存的
浏览器选择优先。解析桥在操作电脑编译，路由器不安装 Go。
本地面板自动连接所在路由器：首次只填面板访问密钥，同一浏览器再次打开直接进入，
无需 Add 或选择 IP。控制器认证保持开启；固定使用同一地址并保留网站存储。

节点更新只排除持久和运行配置中都没有、且要求跳过证书校验的新增节点。已有节点降低校验或手动选择丢失时，保留原配置。
详见[订阅自动化](docs/SUBSCRIPTION_AUTOMATION.md)。已发布 v0.1.4 下载包不会追溯包含
这个源码功能；本站点验证与离线夹具证据分开，不扩大为全部固件或供应方的支持声明。

v0.1.19 包含上述源码及 helper，Mihomo 离线载荷固定为 v1.19.35。
节点订阅自动更新仍需宿主编译 yamlbridge（可信网络或预备模块缓存），包内没有预编译 parser；
HTTPS 订阅、controller key、本地组过滤和站点显式启用是独立前提。详见[发布说明](docs/zh-CN/RELEASE_NOTES.md)。

OpenAI 的登录、会话与依赖域名需要一致的服务策略。普通延迟测试和服务商 [AI] 标签不能证明服务可用。请依照[服务规则步骤](docs/zh-CN/SERVICE_ROUTING.md)保留已验证的手动选择，分别核验持久规则与运行规则后再确认修复完成。
