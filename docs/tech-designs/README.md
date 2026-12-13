# 技术设计索引

实现细节都放在这里。用户视角的需求见 [`../../specs/`](../../specs/README.md)。

本目录**只记录决策**：关键决策、理由、硬约束与刻意简化。已被代码定下来的实现细节不在这里重复，以代码为准。

| 文档 | 内容 |
| --- | --- |
| [01-architecture.md](01-architecture.md) | 分层与依赖方向、模块划分、并发模型、错误传播、沙箱与签名 |
| [02-persistence.md](02-persistence.md) | 连接配置、凭据文件、查询历史、Console Log、偏好、日志的存储决策与硬约束 |
| [03-mysql-layer.md](03-mysql-layer.md) | C shim 边界与 Swift 封装：设计原则、类型映射与字面量生成、取消与超时、保活、错误映射 |
| [04-ssh-tunnel.md](04-ssh-tunnel.md) | 基于系统 `ssh` 子进程的本地端口转发：方案取舍、命令拼装、认证、生命周期 |
| [05-session-management.md](05-session-management.md) | 连接会话与多连接管理：作用域、连接流程、空闲回收、重连、标签现场还原 |
| [06-ui-layer.md](06-ui-layer.md) | SwiftUI 与 AppKit 的边界、状态归属、标签模型、桥接与刷新约定 |
| [07-data-grid.md](07-data-grid.md) | 网格实现决策：为何用 AppKit、大字段两阶段加载、顺序稳定性、显示条数限制、行数估算、性能预算 |
| [08-pending-changes.md](08-pending-changes.md) | 暂存的作用域、合并规则、SQL 生成、提交与回滚、可编辑性判定 |
| [09-filtering.md](09-filtering.md) | 过滤器到 SQL 的映射决策与交互约束 |
| [10-query-editor.md](10-query-editor.md) | 编辑器文本视图、语法高亮、语句拆分、执行、只读拦截 |
| [11-schema-and-import-export.md](11-schema-and-import-export.md) | 元数据读取与缓存、CSV 编解码、流式导出、导入 |
| [12-build-and-deps.md](12-build-and-deps.md) | 技术选型、Homebrew 依赖、静态链接、版本控制、构建入口开销 |
| [13-open-questions.md](13-open-questions.md) | 已知限制、刻意简化、待定事项 |
| [14-row-inspector.md](14-row-inspector.md) | 右侧字段栏：技术选型、提交路径、大字段按需加载与暂存联动 |
| [15-testing.md](15-testing.md) | 支持的服务器版本、测试分层、可测试性注入点、依赖方向校验、CI、性能排查方法、应用内滚动基准、Agent 自测基建（隔离实例 / 启动原语 / AX 驱动）、测试 suite 运行成本 |

## 与需求文档的对应

| 需求 | 技术设计 |
| --- | --- |
| [specs/01-connections.md](../../specs/01-connections.md) | 02、04、05 |
| [specs/02-workspace.md](../../specs/02-workspace.md) | 06 |
| [specs/03-data-browsing.md](../../specs/03-data-browsing.md) | 07、11、14 |
| [specs/04-data-editing.md](../../specs/04-data-editing.md) | 08、14 |
| [specs/05-filtering.md](../../specs/05-filtering.md) | 09 |
| [specs/06-query-editor.md](../../specs/06-query-editor.md) | 10 |
| [specs/07-schema-view.md](../../specs/07-schema-view.md) | 11 |
| [specs/08-import-export.md](../../specs/08-import-export.md) | 11 |
| [specs/09-readonly-mode.md](../../specs/09-readonly-mode.md) | 01、10 |
| [specs/10-ssh-tunnel.md](../../specs/10-ssh-tunnel.md) | 04 |
| [specs/11-preferences.md](../../specs/11-preferences.md) | 02 |

## 关键决策索引

这些结论不得轻易推翻，改动前先问用户。正文与理由在各文档里，本表只做定位。

| 决策 | 结论 | 位置 |
| --- | --- | --- |
| 数据库访问 | libmysqlclient（Homebrew `mysql-client`）+ 薄 C shim | [12](12-build-and-deps.md) §1 |
| 支持的数据库 | 只支持 MySQL 8.0+，不支持 MariaDB | [15](15-testing.md) §1 |
| 依赖链接方式 | **全静态链接**：`mysql-client` / `openssl@3` / `zstd` / `zlib-ng-compat` 的 `.a` 直接链进二进制；不设 rpath，不把 dylib 内嵌进 `.app`；产物只出 arm64 单架构（`.a` 没有 x86_64） | [12](12-build-and-deps.md) §3.1 |
| 部署目标 | 取链接进来的静态库中最大的 `minos`（= 依赖下限，当前 26.0）；由 `make deps` 推导并注入，不声称支持更低 macOS | [12](12-build-and-deps.md) §3.3 |
| 写入方式 | **不用 prepared statement**，生成 SQL 字面量下发 | [03](03-mysql-layer.md) §1 |
| 字符串 / 二进制转义 | 字符串走 `mysql_real_escape_string`；二进制走 `0x…` 十六进制字面量 | [03](03-mysql-layer.md) §4.2 |
| 并发模型 | 每个连接一条专用串行队列，所有 libmysqlclient 调用都在其上；`MySQLSession` 是 actor | [01](01-architecture.md) §3 |
| SSH 隧道 | 调系统 `/usr/bin/ssh` 做 `-L` 端口转发 | [04](04-ssh-tunnel.md) §1 |
| 数据网格 / 文本编辑器 | AppKit（`NSTableView` / `NSTextView`），其余用 SwiftUI | [06](06-ui-layer.md) §1、[07](07-data-grid.md) §1 |
| 编辑入口 | 网格只读，所有值修改在右侧字段栏 | [08](08-pending-changes.md) §8、[14](14-row-inspector.md) §1 |
| 编辑器智能替换 | `NSTextView` 的智能引号 / 破折号 / 文本替换 / 拼写纠正必须全部关闭 | [10](10-query-editor.md) §2 |
| 变更暂存 | 每个标签独立，切换连接保留；提交包在一个事务里 | [06](06-ui-layer.md) §7、[08](08-pending-changes.md) §1、§5 |
| 应用已编辑的连接参数 | 有待提交修改时，不把现有会话重新连接到不同配置；连接动作结束前保留凭据弹窗宿主 | [05](05-session-management.md) §3 |
| 行定位与可编辑性 | 用修改前冻结的旧值定位；没有主键的表整表只读（唯一索引不算数） | [08](08-pending-changes.md) §2.1、§7 |
| 大数据列 | 默认只取前 4 KB，点开时再取完整值；截断值绝不写回 | [07](07-data-grid.md) §3.1、[08](08-pending-changes.md) §9 |
| 元数据来源 | `information_schema` + TTL 缓存；行数用估算，不自动 `COUNT(*)` | [11](11-schema-and-import-export.md) §1、[07](07-data-grid.md) §3.4 |
| 表数据加载 | 不分页：固定 `LIMIT N` 从头取前 N 行，条数可切换；精确计数只在用户点「精确统计」时执行 | [07](07-data-grid.md) §7 |
| 网格滚动性能 | 单元格子视图惰性创建（尤其 `NSButton`，单个约 1 ms）；热路径不碰派生 `gridRows`、不线性查列；行视图复用；**超宽表按水平可视区做列虚拟化**（窗口外的列不物化视图，视区变化时局部 `reloadData`），暂存投影对 `rows` **一次赋值**而非逐元素写（每次写都是一次 Observation 通知） | [07](07-data-grid.md) §10.1、§10.2 |
| 连接信息与进度 | **窗口底部不做常驻状态栏**：连接信息（版本 / 字符集 / 只读 / 隧道端口）在工具栏连接切换器的悬停详情；查询 / 提交 / 导出进度留在各自视图；不可编辑原因挂网格底部条 | [05](05-session-management.md) §10、[13](13-open-questions.md) S39 |
| 导出方式 | 只支持 CSV；流式写出、临时文件原子替换 | [11](11-schema-and-import-export.md) §3、[13](13-open-questions.md) S9 |
| 口令存储 | 密码 / Passphrase 只进单独的 `credentials.json`（`0600`，明文），禁止写进 `connections.json` / `UserDefaults` | [02](02-persistence.md) §2、§3 |
| 连接失效处理 | 不自动重连，保留未提交改动，由用户点「重新连接」 | [05](05-session-management.md) §6、[13](13-open-questions.md) L7 |
| 当前数据库 | 服务器默认库在「切库时」同步（发 `USE`），不在「执行时」同步；失败回滚选择；编辑器拦截手写 `USE` | [05](05-session-management.md) §11、[10](10-query-editor.md) §5.5、[13](13-open-questions.md) S38 |
| 启动行为 | **每次启动都进连接列表**，不自动连接、不自动进工作区；标签现场按连接记住，连上后才还原 | [05](05-session-management.md) §8、[13](13-open-questions.md) S36 |
| 只读模式 | 语句级拦截（不是权限控制） | [10](10-query-editor.md) §10、[13](13-open-questions.md) L3 |
| 工程组织 | XcodeGen，`TableLite.xcodeproj` 不进版本控制 | [12](12-build-and-deps.md) §1 |
| 第三方依赖 | 零 Swift Package 依赖 | [12](12-build-and-deps.md) §1、[13](13-open-questions.md) T10 |
| 沙箱与签名 | 不开沙箱；签名用**本机自签名证书**稳定代码身份（**不能**让登录钥匙串的授权跨构建有效，凭据因此已移出钥匙串）（不公证、不做 hardened runtime） | [01](01-architecture.md) §5、[12](12-build-and-deps.md) §1、§3.4 |
| 时区 | 客户端零处理：日期时间原样读、原样写，不解析不换算 | [03](03-mysql-layer.md) §4.3 |
| 存储版本 | 只做向前兼容读取；破坏性变更时备份重建，不写迁移代码 | [02](02-persistence.md) §9 |
| 界面语言 | 文案硬编码中文，不引入本地化资源 | [06](06-ui-layer.md) §8 |
| 列宽 | 自动适配只采样**当前可见行**的显示值、用真实字体量、60–400pt 兜底；只有用户亲手拖过的列宽才进 `userResizedColumns`，自动值下次打开重量（排序不触发） | [07](07-data-grid.md) §4.2、[13](13-open-questions.md) S56 |
| 设计系统 | 间距 / 圆角 / 按钮三档 / 背景层级统一收敛在 `DesignTokens`；窗口工具栏与系统标题栏合一；网格的隔行底色与行列细线由**一块画布**一次性画（空白区不画） | [06](06-ui-layer.md) §10、[07](07-data-grid.md) §4.1 |
| 工作区当前项与表格焦点 | 对象树从活动标签派生当前项，标签状态槽位固定；表数据焦点轮廓与改动底色独立，只更新已物化的单元格 | [06](06-ui-layer.md) §10、[07](07-data-grid.md) §5 |
| 外观 | 亮色 / 暗色 / 跟随系统三选一，默认跟随系统；全局生效，走 `preferredColorScheme`，自定义色一律用动态语义色 | [06](06-ui-layer.md) §9、[13](13-open-questions.md) S40 |
| 可测试性 | 手写协议 + `AppEnvironment` 注入（`Clock` / `CredentialStore` / `FileSystemLocator`），不引入 DI 框架 | [15](15-testing.md) §3 |
| 性能排查 | 隔离夹具（假后端 + 真 AppKit + 程序化滚动）+ 扫参数看曲线 + `sample` + 微基准；毫秒基准不进 CI | [15](15-testing.md) §6 |
| 测试 suite 并发结构 | `setUp` / `tearDown` 必须同步（`setUpWithError` / `tearDownWithError`）；`@MainActor` 类上写 `async` 覆盖会让 XCTest 每个用例多花 ~100ms | [15](15-testing.md) §7 |
| Agent 调试通路 | **只在 Debug 构建存在**：隔离 profile（`--dev-data-dir` / `--dev-defaults-suite`）+ 启动原语 + ready 契约；交互走 AX 真实路径，不引入常驻调试桥 | [15](15-testing.md) §9、[13](13-open-questions.md) S46、S50 |
| 调试实例定位 | 调试实例与真实实例 bundle id 相同：一切按 **PID** 定位（窗口截图 / AX / 退出），禁止 `pkill` 与 `tell application id` | [15](15-testing.md) §9.7 |
| 可访问性标识 | 静态控件用 `area.control[.variant]` 形式的 identifier；数据驱动元素用容器 + 标题/索引，identifier 不塞数据 | [06](06-ui-layer.md) §11 |
| 构建入口加速 | `make gen` 按输入指纹跳过依赖解析与 `xcodegen`；`make test` 默认测试并行（`PARALLEL=0` 关闭） | [12](12-build-and-deps.md) §4.2、[13](13-open-questions.md) S43 |
| 构建产物位置 | 唯一有效产物在 `.build`（所有 make 目标显式传 `-derivedDataPath`）；Xcode GUI / 手敲 `xcodebuild` 落在 `~/Library/Developer/Xcode/DerivedData/TableLite-*` 里的那份不可信，`make clean` 一并删、`make doctor` 报告 | [12](12-build-and-deps.md) §4.3 |
| 分发 | `make run` 日常验证、`make dist` 出 Release zip；产物不依赖目标机 Homebrew（老认证插件除外，见 L41） | [12](12-build-and-deps.md) §4.1 |
| App 图标 | 脚本矢量生成、不引入外部素材；尺寸对齐苹果图标网格；小尺寸参数化简化 | [12](12-build-and-deps.md) §7 |
| 字段栏字段行 | 标题 / 字段名 / 值压在同一条 12pt 左缘线上；字段间 1pt **通栏**分隔线、无悬停底色（整条底色只表示「已修改」）；`∅` 常显淡字形于字段名行右端，值行吃满整宽；所有值左对齐，数字 / 日期时间只开等宽数字 | [14](14-row-inspector.md) §9 |

「无主键表置为只读」这类**用户可感知的行为**由 `specs/` 定义（见 [`../../specs/04-data-editing.md`](../../specs/04-data-editing.md) §2），
实现侧的判定规则与文案见 [08-pending-changes.md](08-pending-changes.md) §7，不在这里重复。

## 约定

- 文档里的「必须 / 禁止」是硬性约束，实现时不得绕过；「建议」可权衡。
- 对应代码实现完成后，删掉已被代码取代的方案细节，**以代码为准**；但上表的关键决策不删。
- 涉及数据库写入的设计，默认选更安全的方案。
- 刻意简化的地方必须在 [13-open-questions.md](13-open-questions.md) 里登记。
