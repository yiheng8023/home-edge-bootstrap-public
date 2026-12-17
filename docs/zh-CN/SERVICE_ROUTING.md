# 服务分流与登录恢复

[English](../SERVICE_ROUTING.md) · [首页](../../README.zh-CN.md)

登录凭据仍在，并不能证明认证或刷新请求能到达服务。如果换代理出口后恢复，应先检查分流与服务响应，再考虑清理凭据。普通延迟测试、服务商 `[AI]` 节点标签只能提供线索，不能保证登录、流式连接或未来可用性。

先在面板确认当前策略组及所选路线，保留已能工作的手动选择。应一起核对登录、会话、静态资源和文件域名；不同服务组可能选到不同出口。原有 `HEAL_ROLE_ROUTE_GROUP_MATCH_REGEX` 和 `HEAL_ROLE_ROUTE_TARGET_REGEX` 选择的是组内已有候选，不会重写组成员，也不是下述独立语义服务健康流程的启用开关。

## 换设备、换订阅或调整地区

在电脑上打开完整源码目录的引导器，按 **A**。需要 Python 3.9 或更新版本，无需安装第三方 Python 包。已有独立代理的优先级和设置保持不变。核验路由器实际效果时，请区分设备直经网关的请求和已被本机代理接管的请求。

1. **4 只读检查**。输入已验证 SSH 身份的 `user@router`。工具读取当前服务规则、可用性和组成员。前端、API 和资源域名可能分流不同。出现持久与运行规则不一致、无法确认规则顺序或既有 `Edge-*` 管理时，先检查原配置，工具不会接管。无需 SSH 的本机操作可直接选 2 或 5。
2. **2 设置偏好**。可选 `keep` 保留当前分流，或按顺序输入地区代码，例如 `SG,JP`。有独立地区资料的服务也可选 `recommend`，无偏好文件时默认使用该项。其余服务和已有文件省略的服务按 `keep` 处理。回车沿用原值，输入 `SAVE` 才写入本机。
3. **5 联网复核**。逐一核对下面的官方来源和增减项，确认后输入 `SAVE`，每家单独保存。仅更新已覆盖的地区，下载或解析失败保留旧日期。超过 90 天或日期在未来时暂停该服务推荐。地区表没有列出、未覆盖或没有可辨识候选时，不会擅自改到其他地区。
4. **1 审查并应用**。按当前设备重新找组和节点，优先保留符合偏好的现有规则，再看同地区组和单节点。混合、循环、未知成员以及离线线路不会作为可靠的地区候选。延迟仅参与排序。检查服务、目标和具体域名后输入大写 `APPLY` 才写入，其他输入取消。一次只选一个服务。**3** 或 **0** 返回。**H** 查看文档位置，**L** 切换语言。
5. **6 恢复上一版**。只恢复本工具上一次修改前的受管规则，需再次确认。原目标已消失或规则被外部改写时停止。中断或报错后先选 4 核对，遇到 `recovery_required` 请检查设备上的保留现场，勿重复写入。
6. **7 移除单项服务覆盖**。输入 `APPLY` 后恢复下层规则。偏好中的 `keep` 会跳过变更，不会自动保存快照。若要更换规则管理工具，请先逐项移除这些覆盖。

换电脑时只需带走 `~/.config/home-edge-bootstrap/routes.json`，Windows 的 `~` 表示用户主目录。该文件优先于可选的站点偏好，内容示例为 `{"version":1,"services":{"openai":"recommend","anthropic":["SG","JP"],"gemini":"keep","antigravity":"keep"}}`。无需复制订阅、控制器凭据、节点名或旧设备状态。换路由器先完成受支持的项目安装并核对 SSH 主机身份。换订阅后再选 4、1，旧节点或地区不存在时保留原配置并提示复核。新偏好不会在后台定时应用。订阅自动更新另行管理，合并时拒绝移除规则直接引用的节点或清空原本有成员的 URL 测试组、故障转移组。

在项目根目录也可运行以下命令。Windows 可将 `python3` 换成 `python`。默认只读，`--review` 和 `--restore` 仍需交互确认。使用 `--preferences 文件` 或 `--catalog 文件` 可显式选择本地资料。

```sh
python3 -B scripts/service-routes.py --router user@router --lang zh-CN
python3 -B scripts/service-routes.py --check-regions
```

地区资料来自 [OpenAI](https://help.openai.com/en/articles/7947663-chatgpt-and-openai-api-supported-countries-and-territories)、[Anthropic](https://www.anthropic.com/legal/supported-regions) 和 [Gemini 网页版](https://support.google.com/gemini/answer/13575153?hl=en)。项目仅维护 `config/service-regions.json` 覆盖的部分地区。每个服务使用随附资料和本机 `regions.json` 中复核日期较新的记录，同日以本机为准。名称和旗帜只能提示地区，实际位置、产品、账户资格和厂商规则仍需分别确认。请用本人账号验证登录、发送及收到回复。工具不读取浏览器登录状态，也不代发消息。

当前写入适配器要求已部署本项目的 Merlin、ShellCrash、规则模式内核、原生校验、控制器、jq 和 OpenSSL。仅支持标准块状规则列表。它只在首部维护自己的域名块，不改系统代理、既有选择器或其他域名。Gemini 覆盖指定前后端，不接管 Google 共用登录。Claude 包含 `claudeusercontent.com`。受管规则会优先于下方旧规则。热加载可能短暂影响连接，应用前需准备恢复通道。发现设备、规则、选择或成员已变化时停止，校验失败尝试回退。下文的独立服务组和健康探测需另外启用，勿同时用多个工具管理同一服务。

### 网页正常，桌面端却登录失败或加载不出模型

**A → 4** 分别核对持久和运行配置里首条匹配的规则。Antigravity 单独检查七个精确域名。Gemini 网页能用，仍需核对桌面端的账号和模型请求。项目选取了实测相关的部分端点，完整网络要求见[厂商说明](https://antigravity.google/docs/business/networking/)。看到 EOF 时，连接可能在收到 HTTP 响应前就已断开。

| 阶段 | 按检查顺序排列的域名 |
|---|---|
| 账号和套餐 | `oauth2.googleapis.com`、`www.googleapis.com`、`businessaicode.googleapis.com` |
| 模型列表与通信 | `daily-cloudcode-pa.googleapis.com`、`cloudcode-pa.googleapis.com`、`aicode.googleapis.com`、`jetski-webchannel.googleapis.com` |

1. 保留登录状态，对比网关和独立代理这两条路径。把[可选观察示例](../../config/service-watch.antigravity.example.json)中的代理地址改成要检查的入口，用新的输出文件执行 `yamlbridge service-watch config/service-watch.antigravity.example.json client-check.json`。匿名请求只检查 HTTPS 是否有响应。要加入已有观察配置，先检查两个服务条目，再合并并核对下文的请求数和总时长上限。两份示例合计 13 次请求，每次设 6 秒可以满足预算。
2. 需要方案时，在 **A → 2** 为 Antigravity 填写自己确认的地区代码和顺序。项目没有它的独立地区表，支持状态保留为未知，**A → 5** 不会套用 Gemini 的名单。在 **A → 1** 逐项核对后再确认。OAuth 和 `www.googleapis.com` 是共享接口，同网其他应用也可能受影响。此方案不接管 Google 搜索、Play 或整个 `googleapis.com` 后缀。
3. 检查账号信息、模型列表，再用 **A → C** 核对完整回复。已有同地区组符合偏好且选中路径健康时，备用成员暂时离线仍可保留原组。新选组仍需全员可用。已符合要求的外部规则继续由原工具管理。此配置不会开启自动换线或新增定时任务。

### 怎么确认重启后仍走原来的线路

在 **A → 4** 记录各域名的首条命中规则和当前选择。网页、消息后端和静态资源可能分别走不同策略组。按域名分流可以是预期行为。若提示“持久与运行规则不一致”，即使偏好是 `keep`，也请先核对启动配置。菜单按顺序比较每个已知域名的首条可识别持久规则与运行规则，包括单列的 API 和登录域名。精确域名规则不覆盖子域名。重启效果仍需实测。

ShellCrash 1.9.4 用 `- name:` 或 `- {name:` 识别策略组。旧版独立服务组可能以 `include-all` 开头，启动时缩进错位，导致整批自定义规则校验失败并回退。先备份规则、策略组、服务健康配置和选择记录。若有 `error.yaml`，在设备上核对错误行，勿公开含凭据的原文件。

更新路由端解析器后，需要独立组时显式重配对应服务，写入前会模拟合并并拒绝成员变化。若要保留当前原生分流，先在隔离副本中确认移除旧服务块、配套组及其失效绑定后的结果，再按备份逐项处理。不要整文件清空，也不要把所有域名指向首页的节点。核对原生配置校验、规则顺序、默认成员和已保存选择，在下次实际重启后复查并用本人账号收发。

## 定期检查实际分流，不接管选择器

**看结果**。引导器 **A → 4** 显示当前规则和 30 分钟内的最近观察。**A → 8** 通过已配置的代理重新发起匿名 HTTPS GET，直接展示本次结果。即使控制器不可用或本机偏好文件有误，也可单独执行。它不使用浏览器登录状态，不发送对话，也不修改线路。设备上的独立代理优先级保持原样。路由器观察到的路径可能与该设备不同。

**人工验收**。进入 **A → C**，选择网关、独立代理或未知。在已登录客户端自行发送一句无敏感信息的短消息。逐项输入 Y（完整回复）、N（失败）或回车（跳过）。结果仅在终端展示，不读取账号，不保存或上传，不参与换线。路径由你声明。任一失败返回 1，全部跳过或取消保留上次状态。若失败，先对照 4 和 8，分别核实网页、登录及消息后端。

**升级**。既有 Merlin 安装应一起更新项目脚本、计划入口和配套工具。仅更新工具不会改写计划入口。服务健康和订阅安装脚本会在替换共用工具前确认它同时支持 `service-watch` 和 `route-quality`。保留当前订阅、手动组和最近一次可恢复备份。

**启用**。先在可信设备上取得与源码配套的 `yamlbridge` 和 `service-health.sh`。在仓库根目录审查 `config/service-watch.example.json`，将 `proxy_url` 改为实际的本机或私网 HTTP/S 代理地址。示例端口仅供参考。可在任意有相应二进制的宿主上执行以下一次性检查，使用尚不存在的输出文件。

```sh
yamlbridge service-watch config/service-watch.example.json watch-result.json
```

使用已部署的 Merlin 适配器时，将审查后的文件以仅管理员可读的权限保存为路由器上的 `/jffs/home-edge-bootstrap-state/service-watch.json`。若同名文件已存在，先备份并核对。执行 `sh /jffs/scripts/home-edge-service-health.sh --watch` 检查一次，`--watch-status` 查看。已有自愈计划每次触发时检查是否距上次观察至少 600 秒，无需新常驻进程。报告仅存于 `/tmp/home-edge-service-health/watch.json`。修改定义后旧结果失效，移走观察配置即可停用，独立修复注册不受影响。换设备后重新确认代理地址、检查目标和计划。

定时检查执行失败时会返回非零退出码，将本次配置摘要记在报告旁的 `watch.failed`。**A → 4** 会隐藏同一配置的旧结果。可用 **A → 8** 重试，成功后清除对应失败标记。已独立注册的修复仍按原计划运行。两项任务都失败时，计划脚本保留主自愈任务的错误码。

**扩展**。`gemini`、`openai`、`anthropic` 使用内置入口识别。其他服务可添加 `{"name":"other","host":"app.example.org","dependencies":["api.example.org"]}`，将示例域名替换成自己已核实的公共 DNS 名称。只检查 HTTPS 根路径，不跟随跳转。地址由所选代理解析，请仅使用可信配置。最多 8 项服务、每项 3 个依赖、共 16 个请求，每次超时 1 至 15 秒，累计预算不超过 90 秒。

**读懂证据**。`frontend_available` 仅表示识别到入口。`region_denied` 表示明确拒绝，`transport_failed` 表示未能连通目标。代理建立隧道时返回 502、503 或 504 会标明 `proxy_gateway_error`。代理要求认证、策略拒绝或限流时保持 `unknown`，不会据此换线。登录、浏览器验证、限流及模糊响应保留 `unknown`。依赖和自定义服务只报告传输，根路径 404 也可以是 `http_response`，无法证明消息 API 正常。依赖按配置顺序列出。明确拒绝、传输失败或服务端错误会标出 `needs_attention`。配置过期或结果不确定时用本人账号核对收发。

`--status-env` 的 `service_health_scope` 表示已配置的检查范围。仅检查内置入口为 `frontend_only`，仅检查自定义主机为 `transport_only`，入口与自定义主机或依赖同时存在为 `mixed`。三种范围都不能证明登录后能收发消息。

**修复权限**。共享代理不能证明具体出口。观察结果不会驱动切换、写入修复计数或改动其他服务。下文的独立控制适配器另行验证服务归属、自动授权、连续失败、候选和回滚条件。新增服务若要自动修复，还需实现相应的业务识别与出口验证。不要通过改名套用其他服务的授权。

## 通过既有标准代理观察

当前宿主原生 `yamlbridge` 另有产品中立的协议观察适配器。它使用显式 loopback／私网 IP 上的既有 HTTP/S 代理，无需 controller、具名节点、内核可执行文件、运行配置或路由器安装。保存请求，例如：

```json
{"adapter":"http-proxy-observe","profile":"gemini","proxy_url":"http://127.0.0.1:7890","timeout_sec":15}
```

使用针对该宿主 OS 构建的当前二进制运行 `yamlbridge service-probe request.json report-new.json`（PowerShell：`.\yamlbridge.exe service-probe request.json report-new.json`）。报告必须是新文件。可选服务为 `gemini`、`openai`、`anthropic`；端点必须是带明确端口的本机／私网 IP 字面量，不含 URL 凭据、查询参数或自定义路径。这里支持 HTTP/S 代理传输，不增加 SOCKS 或客户端控制能力。

结果标记 `route_binding=proxy_endpoint_only`、`egress_bound=false`、`verification_scope=frontend_only`、`account_verified=false`。即使观察到明确地区拒绝，也不能据此授权具名节点故障切换：代理实际出口尚未证明，适配器没有选择／恢复 API。控制能力缺失时只观察，证据未知则保持 unknown，不要求更换运行时或客户端产品。

该观察器与运行时驱动调用同一纯 `internal/healthpolicy` 决策包。观察器提供固定 observe 模式和仅观察能力，`policy_action`／`policy_reason` 报告其决策，`egress_unbound` 保留具名路线证据缺口。共用策略不授予控制能力。见[架构边界](ARCHITECTURE.md#产品中立的服务健康决策与具体适配器)。

## 当前 Merlin/Mihomo 分流适配器

对于已经实现的 Merlin/ShellCrash 参考适配器，下面是在部署项目 helper 后，进入**路由器 SSH 终端**执行的命令。将占位符换成面板中已确认存在的精确策略组名：

```sh
HOME_EDGE_SERVICE_PROFILE=openai \
HOME_EDGE_SERVICE_GROUP='填入已有服务策略组的精确名称' \
sh /jffs/scripts/home-edge-configure-service-rules.sh
```

这是受限依赖规则包的计划。精确 OpenAI/ChatGPT 关键词规则参与策略组推断；关键词和依赖域名指向不同组时，必须显式给出组。规则覆盖 `openai.com`、`chatgpt.com`、`oaistatic.com`、`oaiusercontent.com` 等服务域名及精确的共享依赖主机，包括 `frontend-apps-multi-region.workos.com`。

设置 `HOME_EDGE_SERVICE_RULES_ACTION=apply` 仅写入持久 ShellCrash 规则覆盖文件及恢复记录，并报告 `runtime_reload_state=pending`，这不表示运行内核已采用这些规则。普通 Mihomo `PUT /configs {}` 只重读绑定的配置，不执行 ShellCrash 的规则合成。须另行安排经过校验的合成或仅规则热应用；重载前核对候选配置、已保存与当前选择及恢复路径。ShellCrash 重启可能中断流量，并在之后恢复保存的选择。

分别验证当前 controller 的 `/rules`、新连接链和持久规则；旧连接可能仍沿用原路线。保留能工作的节点、运行时／内核及无关配置，不用旧选择快照覆盖用户后续选择。`status` 只检查持久标记，并将运行生效报告为 `not_checked`。局部分流修正也不能单独证明原 OAuth 异常的完整原因。

## 当前源码的语义服务健康流程

当前源码为 Merlin/ShellCrash 适配器增加可选的按服务配置与健康流程。这里说明已实现的源码行为，不表示现有发布包或路由器已经包含、部署或运行这些 helper。前述 `configure-service-rules` 仍是只管理受限覆盖规则的工具；下述新配置流程另行验证并应用其受管运行配置、覆盖文件和登记，保留恢复回执。

下表列出可选配置。默认 `SERVICE_HEALTH_PROFILES=gemini` 仅选择 Google/Gemini，保留其他服务的现有规则与选择。增加其他配置必须显式选择，并分别确认其当前初始化路线，不能假定各服务使用同一出口。

| 服务配置 | 用户外层选择器 | 私有自动选择器 |
|---|---|---|
| Gemini／指定 Google 端点 | `Edge-gemini` | `Edge-gemini-Auto` |
| OpenAI／ChatGPT | `Edge-openai` | `Edge-openai-Auto` |
| Anthropic／Claude | `Edge-anthropic` | `Edge-anthropic-Auto` |

各服务独立管理，Gemini 失败不授权修改 OpenAI、Anthropic 或其他选择器。Gemini 配置使用精确服务端点，不接管全部 Google 流量；其中共享的 `accounts.google.com` 规则也影响 Google 登录。其前端探测不验证 Gemini API、AI Studio 或 Antigravity。配置期间核对并保留原有选择器值。初始化路线发现有歧义时停止，不把一个公共出口自动赋给所有服务；有意共用初始化组须由操作者另行明确选择。

Gemini 配置包含网页后端 `geminiweb-pa.clients6.google.com`，使页面与该后端走同一专用路线。安装流程支持完整已知六条旧规则块迁移到七条规则配置；修改过或不完整的旧块会被拒绝，不会因同属 `clients6.google.com` 而接管其他服务。

2026-11-17，参考现场用户在停止本机代理客户端后，已实测浏览器正常生成回复；路由器连接记录也确认页面与网页后端走专用路线。这只是一例人工终端验收，匿名探测仍返回 `authentication_required`，依赖账号／生成状态的自动检测尚未实现。

安装扩展解析工具不需要启用订阅自动化，可在任意工作目录使用主机入口。设备须已部署当前项目 helper；缺少时停止并提示先部署／刷新对应层。主机需要 SSH/SCP，以及用于模块验证、测试和按路由器 arm64/amd64 架构构建静态 Linux 工具的 Go；不会自动安装 Go 或盲目下载预编译工具：

```sh
sh /path/to/project/scripts/enable-service-health.sh USER@ROUTER
APPLY=1 sh /path/to/project/scripts/enable-service-health.sh USER@ROUTER
```

```powershell
& 'C:\path\to\project\scripts\enable-service-health.ps1' -Router USER@ROUTER
& 'C:\path\to\project\scripts\enable-service-health.ps1' -Router USER@ROUTER -Apply
```

第一条是 PLAN：只使用私有暂存并做设备原生验证，不安装受保护工具或配置。显式 APPLY 才安装已核验的压缩解析工具及原始 SHA256，保留一代自有工具备份，再仅配置 Google/Gemini 自动模式。SSH 默认严格沿用已有主机信任，并接受 `SSH_OPTS`（PowerShell 还支持 `-SshOptions`）。操作者也可用原始二进制及预期摘要代替 Go 构建：`SERVICE_HEALTH_PREBUILT`、`SERVICE_HEALTH_PREBUILT_SHA256`，或 PowerShell 的 `-PrebuiltBinary`、`-ExpectedSha256`；仍须通过设备原生哈希和能力检查。远端结局未知时保留私有暂存供核对；配置失败时保留其恢复回执和工具备份，不报告完成。

**仅在这些源码 helper 和已编译解析桥已经部署后**，进入**路由器 SSH 终端**执行：

```sh
sh /jffs/scripts/home-edge-configure-service-health.sh --plan
```

默认值是 `SERVICE_HEALTH_GOOGLE_MODE=manual`、`SERVICE_HEALTH_OPENAI_MODE=manual`、`SERVICE_HEALTH_ANTHROPIC_MODE=manual` 和 `SERVICE_HEALTH_MODE=observe`。计划只验证候选，不应用。确认计划后，按默认手动／观察模式应用：

```sh
SERVICE_HEALTH_CONFIRM=APPLY \
sh /jffs/scripts/home-edge-configure-service-health.sh --apply
```

启用 Google/Gemini 自动修复必须**同时**选择该服务的自动分支和健康引擎的实写模式。预览与应用须使用相同的显式设置：

仅有这两个模式还不够：下述受支持的已加载定义绑定也必须持续有效，否则驱动只观察，不自动选择。

```sh
SERVICE_HEALTH_GOOGLE_MODE=auto SERVICE_HEALTH_MODE=auto \
sh /jffs/scripts/home-edge-configure-service-health.sh --plan

SERVICE_HEALTH_GOOGLE_MODE=auto SERVICE_HEALTH_MODE=auto \
SERVICE_HEALTH_CONFIRM=APPLY \
sh /jffs/scripts/home-edge-configure-service-health.sh --apply
```

此例未选择 OpenAI、Anthropic，因此保留它们的现有分流；选择对应配置及模式均须另行显式启用。在任一外层 `Edge-*` 选择器中直接选择具体节点，即使引擎处于 auto，也保持该服务人工控制。选择对应 `Edge-*-Auto` 分支后，才允许已登记的自动化在该私有组内处理。准备期间用户选择、成员或配置改变时取消动作，不用旧快照覆盖后续选择。分别核对配置回执与实际加载规则；计划、源码更新或文件写入成功都不是部署或服务验收。

```sh
sh /jffs/scripts/home-edge-service-health.sh --check
sh /jffs/scripts/home-edge-service-health.sh --run
sh /jffs/scripts/home-edge-service-health.sh --status
```

`--check` 只观察并生成报告，不切换生产选择器。`--run` 遵守已登记的 observe/auto 模式和各服务手动保持，不自行授权实写。`--status` 显示上次报告，不重新探测。周期检查复用既有自愈 cron 生命周期，默认间隔 600 秒，不新增守护进程。默认要求连续三次合格失败、冷却 1,800 秒，并共享每小时两次写入预算（包含预留的回滚写入）；每项服务单次最多探测三个其他具体候选。这不保证每小时能成功修复两次。

`SERVICE_HEALTH_PROFILES` 选择一个或多个业务。已有 `Edge-*` 路由时优先沿用；否则可分别设置 `SERVICE_HEALTH_GEMINI_SEED_GROUP`、`SERVICE_HEALTH_OPENAI_SEED_GROUP` 或 `SERVICE_HEALTH_ANTHROPIC_SEED_GROUP` 解决发现歧义。`SERVICE_HEALTH_SEED_GROUP` 是有意指定共用初始组，避免据此误把其他厂商迁到同一出口。

后续只维护工具时，使用 `TOOLS_ONLY=1 APPLY=1 sh scripts/enable-service-health.sh USER@ROUTER`，或 PowerShell 的 `-ToolsOnly -Apply`；这只更新已验证工具，不重新配置／重载业务路由，也不修改手动选择。移除 APPLY 即预览同一范围。

## 探测证据与兼容边界

`mihomo-isolated` 是旧式 core／config／node 探测请求的默认适配器。每个候选使用现有 Linux 内核启动独立短时实例，采用私有目录和带认证的 loopback 监听器，固定绑定具体出站。这是 Mihomo 能力，不是通用代理控制契约。探测不轮换生产选择器、不刷新订阅、不共享生产缓存或 controller、不启动 TUN/DNS 监听器，也不改防火墙。只复制受支持的内联节点或已有 provider 缓存节点及可解析的 dialer 依赖；未知依赖保守停止。前述 `http-proxy-observe` 不启动内核，也不提供具名出口或自动控制证据。

结果归因于候选之前，适配器必须验证路由器自身出站的绕行条件。当前参考检查要求运行配置已有非零 routing mark、无 nftables 可执行程序，且 IPv4 的 `nat`／`mangle` OUTPUT 链为空并接受。源配置启用 IPv6 时，还检查对应 IPv6 OUTPUT 链，再提供双栈已核验前提。后端保留源 IPv6 选择；mark／IPv6 证据缺失或不一致时返回 unknown，不关闭用户 IPv6，也不尝试新防火墙标记。其他拦截拓扑需要经过验证的适配器。

自动控制还需要 `loaded_binding_file` 引用的私有回执。无需按版本改代码。离线包的版本锁仅用于交付和校验文件。

1. PLAN 调用 `service-bind-check`，只读核对控制器身份与版本、规则模式、`GET /configs`、内联节点实例 ID、源文件和内核。预检结果不授予写权限。
2. 只有获授权的 APPLY 才能调用 `service-bind-reload`。在写入前再次核对预检摘要。重载后检查新实例、设置和既有手动选择。实例 ID 只能证明连续性。
3. 缺少能力时仅观察。请求或输入不可信时停止。绑定缺失或变化时报告 `loaded_definition_unverified` 或 `loaded_definition_changed`，保持 observe-only／unknown。重启或外部重载后，即使文件和节点名称相同，也须重新确认受控绑定。

`proxy-providers` 不具备该绑定资格。`rule-providers` 须通过静态目标和所有权检查。通用代理观察器没有选择权限，不需要此回执。升级工具不会自动升级内核、验证已登录对话或开启自动切换。

探测通过有限时长、校验 TLS 的 GET 检查响应正文，因此 HTTP 200 的明确 Gemini 国家限制页仍可判为 `region_denied`。未收到响应或代理上游网关出错时可判为 `transport_failed`。取消、正文过大或不完整、鉴权、浏览器挑战、HTTP 429、泛化策略错误及无法识别的页面均保持 unknown，不据此发起切换。unknown 会打断连续失败序列。合格的重复失败仍须先找到独立正向验证的候选，才允许切换；切换后核验及所有权检查约束回滚／恢复，未确认的写入保留 pending 状态。

报告标记 `verification_scope=frontend_only`。`frontend_available` 仅表示响应中识别到有限的入口结构，不证明 JavaScript 已执行、CSS／浏览器实际渲染、账户资格、登录成功、模型生成或流式会话。入口／拒绝标记与 template、hidden、aria-hidden 或行内可见性结构共存时，保守返回 unknown；helper 不实现浏览器或完整 CSS 可见性模型。`account_verified` 始终为 false。网站变化可能使保守分类器返回 unknown，须在实际客户端另行验证登录后的使用。FlClash 等本地客户端不会被修改；其代理／TUN／DNS 路线可能在流量到达路由器前优先生效，所以路由器探测不能证明该客户端的实际路线。

FlClash 只是这种优先关系的示例，不是必需产品。协议夹具、纯策略夹具及受限原生观测分别证明不同事实；任何一项都不证明已经实现另一套路由器 kit，也不代表所有 OS／客户端／运行时组合通过实际客户端验收。只有观测接口、没有安全控制适配器时，保持只观察。

默认 Gemini 匿名探测（`/app?hl=en`）**尚不能证明能够检出已登录账户的地区限制**。登录后失败的路线与可用路线，匿名访问时可能都返回 HTTP 200 登录页，因此两者都保持 unknown；改用根页面也不是已经验证的解决办法。若响应正文实际出现可见的 `Gemini 目前不支持你所在的地区。敬请期待！`，分类器会识别为地区拒绝，但夹具通过不证明匿名端点会展示该内容。隐藏 JavaScript 能力标志或仅查询位置的 RPC 都不作为前端或账户成功证据。覆盖依赖登录状态的故障，需要另行明确配置并授权的认证探针，同时限定凭据、范围和维护责任；这里尚未实现该认证探针，helper 也不捕获浏览器 cookie。

## 主线路质量检查

延迟很低的线路也可能频繁断开或下载很慢。启用质量检查后，`scripts/self-heal.sh` 只为**一个主选择组**判断是否需要换线。它复用原有定时任务，抽测时才临时启动隔离的监听端口。测试候选期间，全家的流量仍走原线路。独立客户端代理、应用专用组、订阅内的自动测速和上文的服务健康检查各自保留控制权。

### 选择检查方式

在现场的 `policy.local` 中设置 `HEAL_QUALITY_MODE`。当前参考适配器支持以下三种模式。

| 模式 | 行为 |
| --- | --- |
| `auto`（默认） | 辅助程序支持隔离抽测时使用质量检查。尚未配置且没有安装辅助程序，或只装了可识别的旧版时，记录 `scope=reachability_only`，沿用原来的可达性恢复逻辑。 |
| `required` | 辅助程序、实际出口、运行配置、旁路校验或测量结果无法确认时保留当前选择。需要杜绝仅凭延迟切换时选它。 |
| `off` | 显式恢复原来的可达性检查和延迟排序。质量配置文件及其中的固定名单不生效。 |

已有专用配置或本次启动后已记录质量检查状态时，`auto` 也不会静默降级。安装损坏、配置无效、线路无法唯一确定或测量证据不足时，质量检查不会切换。部署时需同时更新脚本和原生辅助程序，可沿用仅更新工具的流程。仅更新源码不会改变设备。当前参考实现需要本地控制器处于规则模式，能确认 Linux 内核进程和出站隔离。节点提供方须使用可读的绝对路径缓存或内联数据，并且没有覆盖选项。探测不会刷新订阅。

默认检查 `https://cp.cloudflare.com/generate_204`，并从 `https://speed.cloudflare.com/__down?bytes=131072` 下载 128 KiB，校验已知 SHA-256。结果仅覆盖这一条路径，无法证明登录后的对话、某个应用更新或持续直播一定正常。请按主组实际承载的业务选择可信的公开检查地址。目标网站能看到出口地址，探测不会携带用户 Cookie、账号令牌或对话。

Merlin 上可将仅管理员可读的 JSON 保存为 `/jffs/home-edge-bootstrap-state/route-quality.json`，也可用 `HEAL_QUALITY_CONFIG` 指向绝对路径。启用前请替换示例中的两个网址。文件会替换默认目标，未填写的数值采用下列默认值。

```json
{
  "schema_version": 1,
  "interval_sec": 3600,
  "cooldown_sec": 1800,
  "min_kib_s": 32,
  "max_candidates": 3,
  "timeout_sec": 12,
  "pinned_routes": ["My fixed route"],
  "checks": [
    {"url": "https://status.example.com/ready", "status": 200, "contains": "service ready"}
  ],
  "download": {"url": "https://cdn.example.com/sample.bin", "bytes": 131072, "range": true}
}
```

设置 1–3 个无需登录的 HTTPS 检查。可要求返回 204 且不设文本标记，或要求返回 200、正文不超过 16 KiB 且包含指定的原文。下载量为 64–512 KiB。分段模式要求返回 206，Content-Range 与请求一致，并且类型为 `application/octet-stream` 或指定小写 `sha256`。下载完整文件时要求返回 200 并指定 `sha256`。地址使用域名，不含凭据、显式端口、片段或查询参数，下载地址只允许另加与字节数一致的 `?bytes=N`。重定向、要求登录、限流、证书异常或内容变化都按无法确认处理，候选不能据此胜出，当前出口也不会仅因此被替换。

### 每轮如何决定

1. 快速检查异常时可提前抽测。线路稳定时通常每小时下载一次 128 KiB，30 天约 90 MiB，另计请求头、业务检查和异常复核。默认下限为 32 KiB/s，按这次小文件请求的总耗时计算，包含建连和停顿，不能据此推算带宽上限。
2. 传输中断、文件不完整、速度过低或地区不符，需要在同一出口上连续确认两次。两次至少间隔 60 秒，最多相隔一个抽测周期。正常或无法确认都会中断失败计数。每轮最多抽测三个不同的候选出口。失败出口默认冷却 30 分钟，指向同一出口的其他组也会跳过。没有合格候选时最多等 15 分钟，再轮换检查其他候选。
3. 候选须通过全部业务检查和速度门槛。原线路有可测的正速率但偏慢时，还须提速至少 25%。合格候选先看显式偏好，再按速度、响应时间决定。当前线路健康时不主动换线。
4. 写入前重新核对当前选择、两条线路、节点来源和进程。切换后按相同条件再抽测一次。复核失败时，仅在选择仍与本次计划一致时恢复原路线。发现用户改选即停止。控制器缺少原子比较交换时，最后一次读取和写入之间仍有短暂竞态。

`pinned_routes` 填写要固定的组名或节点名，按完整名称匹配。质量检查保留当前固定项并跳过固定候选，也保护中文“手动”、英文单词 `Manual` 或以 `Edge-` 开头的路径。临时点击普通受管成员不会自动加入永久固定名单。底层自动测速仍可能改变组内实际出口，正常轮换沿用主组的抽测时间并清空连续失败计数。若自动选回冷却中的出口，会提前复核。质量模式不改嵌套组和可选的角色路线组。独立的广告拦截保护仍受 `HEAL_ROLE_GROUPS_ENABLED` 控制。旧模式保留显式启用的嵌套和角色路线选项。

健康抽测间隔可设 600–86400 秒，冷却 300–86400 秒，速度门槛 1–1048576 KiB/s，每轮候选数 1–3，每个出口的总超时 3–20 秒。超时包含业务检查和下载，请结合样本大小与速度门槛设置。计数和冷却标识只保存在 `/tmp` 下的 `HEAL_STATE_DIR`，重启或来源变化后重新计算。手动 `HEAL_DRY_RUN=1` 只抽测当前出口，不更新这些计数。定时预演跳过下载。`HEAL_VERIFY_ONLY=1` 仍只检查快速可达性。允许实写前请查看自愈日志中的 `route_quality=`。

## 自动管理与手动选择

订阅刷新与线路自愈的权限分开。刷新验证节点变更、保留已选节点，并在准备期间选择发生变化时取消；它不替你判断哪个节点适合某项业务。低延迟和 `[AI]` 标签都不能保证应用可用。

用 `HEAL_GROUP` 指定**准确且可写的选择器名称**。组不存在或不可写时停止。自动发现跳过中文“手动”和英文单词 `Manual`。旧版可达性模式允许显式指定手动组。质量模式仍保护手动组和固定名单。控制器无法检测同值 ABA。

当前 Merlin 参考适配器的现场覆盖设置位于 `/jffs/home-edge-bootstrap-state/policy.local`。如果其他组要保持人工控制，应保留嵌套切换关闭并关闭角色修改。本地源码、登记桌面入口、设备项目文件、活跃 helper 和实际加载规则是不同状态：只更新有差异的一层，并逐层验证。README 或 Git 提交变化本身不要求重装路由器；仅项目刷新保留运行时／内核载荷，但可能改变受管集成与配置，应用前应预览并保留恢复材料。
