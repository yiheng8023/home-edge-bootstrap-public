# 公开发布契约

英文文件为规范真源；本文件是简体中文阅读映射。

## 目的

公开发布将项目源码包与完整离线恢复包分开。两种归档格式都从同一个干净的公开 Git
提交生成，并由同一离线契约验证。运行时载荷、GPL 许可证副本和完整对应源码不会进入
公开 Git 历史；它们只出现在已验证的离线发布包及独立的对应源码资产中。

发布验证只证明归档完整性和已声明的本地契约，不保证服务商可用性，也不保证敏感操作、
账号、支付、注册、金融或地区验证结果。路线可达、低延迟、国家标签或自动选中的节点，
都不能作为出口身份稳定的证据。

## 精确发布表面

每个版本化发布恰好包含九个契约文件。`v0.1.19` 对应：

- `home-edge-bootstrap-v0.1.19-source.zip`
- `home-edge-bootstrap-v0.1.19-source.tar.gz`
- `home-edge-bootstrap-v0.1.19-offline.zip`
- `home-edge-bootstrap-v0.1.19-offline.tar.gz`
- `mihomo-v1.19.35-source-complete.tar.gz`
- `shellcrash-1.9.4-source-complete.tar.gz`
- `SBOM.spdx.json`
- `RELEASE-MANIFEST.json`
- `SHA256SUMS`

`SHA256SUMS` 覆盖其余八个分发文件；它无法为自身记录摘要。
`RELEASE-MANIFEST.json` 记录公开提交、确定性构建时间、支持限制、组件锁、资产大小和
摘要。`SBOM.spdx.json` 是发布专用 SBOM，与 `config/sbom.json` 中的源码 checkout
SBOM 分离。

发布者应保留契约文件名，并采用 `docs/zh-CN/RELEASE_NOTES.md` 中的精确人类可读资源标签。
发布前，每个上传资源的标签都必须非空。

普通用户不需要下载全部九个文件，最小下载组合是一个归档加 `SHA256SUMS`。只有在运行时
已存在、仅需脚本或文档时，才选择相应格式的源码包。manifest、SBOM 与独立完整源码归档
用于审计和保障源码可获得性，不是额外安装部件。GitHub 自动生成的 **Source code** 归档
不属于上述精确发布表面，也不能替代契约内归档。`docs/zh-CN/RELEASE_NOTES.md` 中的版本
专用已知限制优先于资源的一般预期角色。

## 源码包与离线包分离

源码归档只包含由 `config/public-release-files.txt` 选择的已提交路径，以及 `VERSION`、
`PUBLIC-COMMIT` 和 `CONTENT-SHA256SUMS`。它排除运行时载荷、完整对应源码归档、从 GPL
组件复制的许可证、Git 历史、发布输出、缓存、日志、本地策略和凭据。

离线归档从相同的已验证项目源码开始，并另外包含：

- `bundle/mihomo-linux-arm64`、`bundle/ShellCrash.tar.gz`、manifest 和摘要；
- `third-party/licenses/` 下的 GPL-3.0-only 许可证副本；
- `third-party/sources/` 下的完整对应源码。

ZIP 和 tar 必须只有一个安全包根目录，不得包含路径穿越或链接条目；两种格式的文件列表
和字节必须一致，并且必须具有完整有效的 `CONTENT-SHA256SUMS`。

## 构建与验证

先使用 `scripts/prepare-public-sources.ps1` 或 `.sh`，在 Git checkout 外准备已验证的
第三方材料。然后构建到一个尚不存在的输出目录：

```powershell
.\scripts\build-public-release.ps1 `
  -Repo (Get-Location) `
  -Version vX.Y.Z `
  -PreparedDir C:\path\to\verified-prepared-material `
  -Output C:\path\to\dist
```

```sh
sh scripts/build-public-release.sh \
  --repo . \
  --version vX.Y.Z \
  --prepared-dir /path/to/verified-prepared-material \
  --output /path/to/dist
```

验证过程不接触路由器或网络：

```powershell
.\scripts\verify-public-release.ps1 -Repo (Get-Location) -Version vX.Y.Z -Dist C:\path\to\dist
```

```sh
sh scripts/verify-public-release.sh --repo . --version vX.Y.Z --dist /path/to/dist
```

稳定成功标记为 `public_release_state=ready`。构建失败不会留下部分输出。构建和验证都不会
创建 Git 标签、发布 GitHub Release、改变仓库可见性或接触路由器。

创建或编辑 GitHub Release 前，应针对目标仓库和版本，使用
`scripts/render-release-body.py` 渲染 `docs/RELEASE_NOTES.md`。生成器会保留文档前言，只选择
精确的 `## <version>` 章节，并把仓库链接转换为固定到 tag 的 URL。若直接把完整文档作为
Release 正文，历史下载矩阵会混入当前发布，相对链接也可能从错误目录解析。

生成器的 `--source-ref` 选择包含 Release 正文的已审阅提交/tag，`--version` 选择用于校验
仓库链接的发布 tag。正常新版本中两者应是同一个新 tag。勘误现有正文时必须显式指定后续
已审阅 `--source-ref`，且不得暗示旧资源包含后续修复。

## v0.1.19 受限发行契约

沿用 v0.1.18 的运行组件、来源锁和发行边界。用可重复的业务响应与限量下载验证主线路质量判定，覆盖低延迟慢线路、无法确认的结果、隔离候选、冷却、固定项、切换后复核与回退。在设备上另行确认定时入口和辅助程序的版本、当前有效出口和手动选择。匿名抽测不能证明登录后业务或持续视频播放可用。

## v0.1.18 受限发行契约

分别核对发行文件、运行能力和设备状态。验证离线内核与来源锁、下载摘要、解压摘要、许可证和完整源码一致。核对部署归档只含适配器清单、许可和来源记录，单独请求的离线载荷另计。验证定时任务就绪、延后和错误三种结果，缺少能力时保留手选。控制器绑定须检查重载前后状态、外部重载失效和手动选择保护。OpenWrt 只验证本地设备信息导出。以下版本记录按各自发布日期解读。

## v0.1.12 有限验收合同

保留下方 v0.1.11 的检查要求。在各支持平台验证客户端代理与网关检测，覆盖缺少 DNS 或路由证据的情况。
本版及后续版本新增的检查见[发布就绪指南](RELEASE_READINESS.md)。

## v0.1.11 有限验收合同

保留 v0.1.10 及更早门禁。Linux、macOS、Windows 与 subscription-behavior CI 必须绑定最终公开源码提交，再核验其具体九资产、标签、摘要及双语发行链接。原生部署、源码 CI、归档验证与发布收据分别成立；本文不构成其中任何一项证据。

核验[服务路由](SERVICE_ROUTING.md)中的策略与 driver／observer 边界：每服务所有权、保留无关路线、unknown／manual／能力降级及隔离 core 的取消与清理。自动 Mihomo 控制必须具备 v1.19.34 inline-only 受控 reload 绑定、新的配置观测与持续实例身份。绑定缺失或漂移、外部 reload 以及 proxy-provider 目标均不授权选择。controller 采用守卫读取，不具备原子 CAS。

核验宿主安装器默认 PLAN 且默认仅选择 Gemini，须显式 APPLY，并支持显式选择其他 profile。验证 parser 摘要、原生能力检查和一代 tools 恢复材料。仅工具刷新须保留路线及不透明节点名称。原生 Windows 临时目录短名／jq launcher 与 macOS Bash 3.2 fixture 必须覆盖，且不得放宽生产所有权检查。未知或失败效果保留收据，不据此授权重放。

明确保留 `frontend_only` 探测范围与缺少认证 canary 的限制。Gemini 网页后端路线对齐后，单个参考现场浏览器人工成功不等于自动账号／生成检测。不能推导通用设备、服务商或安全验收。离线 Mihomo v1.19.32、ShellCrash 1.9.4 载荷／源码／许可锁保持不变；支持 v1.19.34 控制绑定不授权升级离线 core。保留全部旧发行章节、标签与资产。

## v0.1.10 有限验收合同

Linux、macOS、Windows 与 subscription-behavior CI 必须精确绑定新源码提交，再验证公开九资产具体交付和双语发行链接。保留既有宿主、安装所有权、两次确认刷新、入口元数据、仅源码 parser、许可及固定运行时门禁。

追加精确 HEAL_GROUP 权限、自动主组发现排除手动名称、显式手动组授权及 nested／role 独立启用边界、PUT 前新观测及回滚守卫核验，并披露 controller 缺少原子 CAS。核验 active service-helper 来源、缺 command 检测回退、短 argv UTF-8/LF 部署传输（含原生 PowerShell 5/7 和 16K）、归档失败作用域及非 Git／缺 Git／首个 Git 的来源边界。另行授权的仅项目采用须保留用户当前策略组选择、profiles 与 core。

v0.1.8 标签／草稿保留为未发布历史候选。此源码／宿主／归档合同不认证全部设备、服务商或 GUI 现场，不升级广泛 blocked 声明，也不将仅版本文档提交当作新的现场／core 部署收据。保留运行时／源码锁及全部旧资产。

## v0.1.8 有限验收合同

v0.1.8 在既有个人／可信分发的有限范围交付当前源码与不变的已审阅运行时。发布必须满足：

- 保留全部旧标签、资产及历史发布章节，新建九项已验证且精确标签正确的 v0.1.8 资产。
- 通过精确提交的 Linux、macOS、Windows 和 subscription-behavior 门禁，再核验匹配的具体归档及中英文渲染链接。
- 验证本机帮助／会话语言切换、新的路由器／路径观测、已有项目诊断／复用、正面不存在才允许首装、拒绝未知／外来／链接、`REPLACE` 后再 `APPLY` 刷新及持锁所有权复核。
- 验证相同目标／当前缓存／正确桌面指向的复用、自有更新两次确认、无所有权内容保护，以及事件边界的已知结构／目录／工具退化；帮助／语言／退出继续可用。
- 仅项目刷新保留运行时／core 载荷，并披露可能的受管集成／配置变化。仅替换运行时保留已有 core，除非另行明确选择。不得声称完整运行时回滚或穷尽未知故障检测。
- 按已审阅锁重新校验不变的 Mihomo v1.19.32／ShellCrash 1.9.4 载荷和完整源码；保留许可证、SPDX、校验和、manifest、二进制元数据、安全审查及 v32 三控制源码回归边界。
- 保留仅源码 yamlbridge 的准备与显式启用前提、缺少维护者签名／可复现构建证据、TUN 采用注意事项和广泛声明上限。
- 发布后匿名核验 README、Release 页面、校验和、manifest 及一个源码包下载。

本次不包含真实路由器访问、部署、重启、随包 core 执行或原生 GUI 现场验收。通用、宿主与设备观测分别成立；Merlin 是唯一已实现的真实设备参考。既有私有现场观测保留为历史证据。

## v0.1.6 有限验收合同

v0.1.6 在个人/可信分发的有限范围内交付当前项目源码及已审阅的 v1.19.32 离线载荷，
不新增真实路由器或广泛支持验收。发布必须满足：

- 保留全部旧标签与资产，新建九项已验证且标签正确的 v0.1.6 资产。
- 发包前通过精确提交的 Linux、macOS、Windows 校验及 subscription-behavior job。
- 核验新二进制元数据与摘要、v32 完整 tag 源码及 vendor 模块、GPL 许可证、组件锁、
  SPDX 库存、归档字节、校验和及中英文渲染链接。
- 将新的 CVE-2025-56499 三控制源码回归绑定到 v32，原 v28 记录保持不变。
- 披露 Go TLS 影响版本处置、TUN 默认变化、无维护者签名、新 ARM64 运行时/现场回滚未验收
  以及继续有效的广泛声明上限。
- 明确 yamlbridge 在此只交付源码；宿主编译器、模块可用性和显式站点启用仍是前提，
  可选 parser 不是第三个随包运行时组件。
- 发布后匿名核验 README、Release 页、校验和、manifest 和一个源码包下载。

本次不访问、部署或重启路由器。既有私有现场观察保留为历史，不能替代 v32 目标验收。

## v0.1.4 验收合同

v0.1.4 交付已有订阅 HTTPS 修复及宿主验证、路由诊断修复。发布要求：

- 新 tag 与九项标签正确的资源；保留全部历史 tag 和资源。
- 精确提交的 Linux、macOS、Windows 验证，包括订阅协议锁回归；归档须与同一提交核验。
- 中英文说明、渲染后的 Release 链接、包元数据、校验和、manifest、SPDX SBOM、许可证和
  完整对应源码均与目标版本一致。
- 运行时载荷及源码锁不变。复用准备材料必须重新对照已提交锁复算摘要；不能将旧项目脚本包
  冒充为新制品。
- 匿名验证 README、Release 页、校验和、manifest 和一个源码包下载。

直接非 HTTPS 服务商订阅会被有意拒绝；独立的本地/私网 HTTP 转换器策略保留。
本次发布不访问路由器，也不执行部署。离线协议/重定向夹具不代表新的现场验收。
既有兼容性与上游公告限制继续明确保留，不声明上游漏洞已经解除。

## v0.1.3 验收合同

v0.1.3 是文档与发布合同完整性的勘误版本，发布必须同时满足：

- 创建新 tag 和九项新的版本化资源；不得替换 v0.1.2 资源。
- Release 正文只渲染已审阅的 v0.1.3 章节，任何下载 URL 的 tag 不是 v0.1.3 都必须失败。
- 对精确 tag checkout 验证完整资源清单、标签、`SHA256SUMS`、发布 manifest、SPDX SBOM、
  许可证与完整对应源码。
- 对精确 tag 运行 Linux、macOS 与 Windows 宿主验证，包括 Release 正文和公开投影 fixture。
- 证明运行时组件锁与部署行为未改变；不得把 v0.1.2 的有日期现场观测冒充本次新鲜验证。
- 发布后匿名验证 README、Release 页面、校验和、manifest 与一个有界的软件包下载。

该修订只改变文档和工具，不改变路由器载荷或部署路径，因此无需访问路由器。任何更宽的
运行时声明仍需单独授权的新鲜现场证据。

## v0.1.2 验收合同

v0.1.2 发布必须同时满足：

- 创建新 tag 和新的版本化资源；不得替换 v0.1.1 资源，也不得暗示其资源已包含后续宿主
  验证修复。
- 保留九类契约资源，验证 `SHA256SUMS`、发布 manifest、SPDX SBOM、许可证与完整对应源码，
  并为每个上传资源应用精确的非空标签。
- 从已审阅 v0.1.2 tag 生成 Release 正文，并验证所有固定到 tag 的链接。
- 使用精确 tag checkout 分别通过 Linux、macOS 与 Windows 宿主路径；路由器运行正常或单一
  宿主路径通过，不能替代另外两个宿主任务。
- 记录受支持真实官方 Asuswrt-Merlin 环境中运行内核、启动存续、controller/UI、透明与
  显式代理路径、客户端检查和安装收官证据。
- 针对精确 tag 实现验证辅助命令回退、持久 JFFS 外的临时运行时 staging、安装中断清理和
  回滚。破坏性失败分支可采用确定性离线故障注入，而不是故意中断正在使用的真实网络，但
  必须披露证据类型。
- 记录精确源码提交、现场证据与离线验证边界；仅有主机 CI 或 fixture 不能替代上述真实
  运行时证据。

发布说明记录最终证据及其限制；本合同不额外认证硬件、服务商、路线、账号或地区结果。

## 敏感出口限制

日常自愈优化的是可用性和受限恢复，不是敏感出口保障机制。在独立的连续性能力完成验证
之前，操作者不能把路线健康解释为有效叶子、ASN 类别、信誉、DNS 路径、账号风险状态或
平台接受度稳定的证明。公开发布就绪也不会升级这一限制。
