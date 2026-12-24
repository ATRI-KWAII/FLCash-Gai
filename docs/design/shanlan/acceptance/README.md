# 山岚桌面整页验收

[整页联调 #9](https://github.com/ATRI-KWAII/FLCash-Gai/issues/9) · [父规格 #1](https://github.com/ATRI-KWAII/FLCash-Gai/issues/1) · 联调基线 `484a3f3`

在 Windows 上用 Flutter 的 `TestApp` 和 `HomePage` 完成整页验收。先核对 #4 至 #8 的交付与父规格。#8 的实现已包含在基线中，验收时工单仍开放。**父规格 8 项在模拟环境下核对通过**。相关功能回归通过 1,948 项，静态分析无问题。另有 9 项仓库规则测试在基线和本次代码上均失败，详见下文。

## 整页与设计对照

下表的实现图来自同一套模拟配置。每种主题从仪表盘点击进入代理页，再聚焦仪表盘并按 Enter 返回。中文、标准字号、1240 × 800、像素比 1。设计图仅用于对照。

| 页面 | 设计图 | 浅色实现 | 深色实现 | 纯黑实现 |
| --- | --- | --- | --- | --- |
| 仪表盘 | [参考](../dashboard-print.png) | [查看](screens/light-jp.png) | [查看](screens/dark-jp.png) | [查看](screens/black-jp.png) |
| 代理 | [参考](../proxies.png) | [查看](screens/light-proxies.png) | [查看](screens/dark-proxies.png) | [查看](screens/black-proxies.png) |

![中文浅色仪表盘](screens/light-jp.png)

![中文浅色代理页](screens/light-proxies.png)

- 顶栏高约 70，正文两侧各留 48。选中项带下划线，窗口置顶和控制按钮在右侧。入口按实际可见性排列。
- 仪表盘左侧保留出口质量、组织、刷新和原有启停文案，右侧山景避开文字。下载与上传分列，概况四项并排，底部连接和策略组各显示四行。图中的速率、节点、时长和网络均为模拟数据。
- 代理页保留搜索、视图、定位、延迟测试和更多操作。分组栏下方的 15 个节点排成两列，协议跟随名称，勾选标记与当前节点一致，延迟靠各列右缘对齐。

## 风景与适配

[浅色 11 幅](all-light.png) · [深色 11 幅](all-dark.png) · [纯黑 11 幅](all-black.png)

三张图均按实际显示尺寸截取，顺序从上至下为日本、中国香港、新加坡、韩国、澳大利亚、英国、法国、德国、美国、未连接、通用。三种背景下未见明显硬边、亮框或摩尔纹。离线解码检查覆盖全部 11 个 WebP、3∶1 比例、最小宽度 1290 像素和四边全透明。

| 场景 | 观察结果 |
| --- | --- |
| [900 × 800](screens/narrow.png) | 节点名含 Tokyo 01，出口为 SG，标题显示新加坡，超级树及水面可辨，操作键未被插画覆盖。 |
| [法语 140%](screens/large.png) | 980 × 850，顶栏可横向滚动，趋势图换至数字下方，概况改为两列，明细可向下滚动查看。 |
| [自选字体与颜色](screens/custom.png) | 蓝色强调、字体与默认样式可区分，主要操作位置稳定。 |
| [隐藏地址与服务异常](screens/masked.png) | 出口及内网地址遮罩，长配置名截断，服务异常保留文字和计数。 |
| [无配置](screens/empty.png) | 停止时显示月下山景，启动禁用，无数据、添加配置和空分组可辨。 |
| [加拿大](screens/canada.png) | 已知但无专属插画的地区保留地区名，使用通用风景。 |
| [420 × 860](screens/mobile.png) | 窄屏使用原有卡片、编辑入口和底部导航。 |

## 父规格逐项核对

| 项目 | 证据与结果 |
| --- | --- |
| 1　标准窗口 | 上方两张浅色实现图可见顶栏、出口、流量、概况、完整明细行和双列节点。标准窗口未见文字被遮挡或溢出。 |
| 2　适配与焦点 | 深色和纯黑、长节点名、法语长译文、IPv6、字体放大、宽窄切换均有覆盖。检查键盘焦点、勾选、下划线及错误文字，恢复宽屏时保留页面。 |
| 3　导航与窗口 | 点击进入代理页，键盘返回仪表盘。核对导航选中语义、方向键、日志入口显隐及其他页面返回路径。窗口测试覆盖标题拖动、双击、窗口按钮和导航热区。 |
| 4　状态与隐私 | 覆盖运行、暂停、停止、无配置、探测中、失败、零流量、单位与禁用状态。核对地址详情、节点名、明细、悬停提示和辅助语义中的已知地址遮罩，缺失结果时不补造地点。 |
| 5　出口联动 | 同一主页依次注入 JP → HK → 未知 → 停止，停止优先于后来到达的 JP。连续切换以最新地区为准，同地区换地址及刷新流量复用图像元素。核对减少动画、资源缺失时回退和通用图也失败时控件可用。探测记录无额外刷新。 |
| 6　动作与回退 | 每次有效操作触发一次，重复选中或禁用时无多余动作。模拟启停被拒后恢复状态。模式、系统代理与 TUN 在回写原配置后恢复显示。单节点测速显示 59 ms 或失败，切换被拒保留原节点且不关闭连接，成功时仪表盘与代理页同步。 |
| 7　代理列表 | 普通选择、自动选择、故障转移、偏好与当前标记、未测、超时和有效延迟均有覆盖。验证两种视图、空组、40 组溢出、2,000 节点按需构建、定位及切组后滚动位置。 |
| 8　回归与范围 | 审查从设计基线 `a49457a` 起的实现差异。本次产品代码仅涉及仪表盘和代理页的 6 个展示文件。没有改动内核、网络请求、探测、订阅、配置读写、存储或服务逻辑。截图与报告未使用用户配置、订阅或日志。 |

### 联调中修复的问题

1. 从仪表盘打开另一组后，已经挂载的桌面代理页仍停在原组。现在分组栏跟随现有的当前组状态。
2. 节点名包含已知出口地址时，隐藏地址后仍可能从仪表盘明细看到。出口、策略组和连接出口列统一处理已知出口及内网地址，提示和语义同步遮罩。保留原始节点值用于操作。遮罩范围不包含任意域名或未知地址。
3. 出口节点的旗帜可能显示为缺字方框。现在使用现有的表情文字组件。
4. 标准窗口会露出第五行连接的一部分。按扣除标题和列头后的高度分配完整行，保留滚动访问。

## 检查结果与边界

| 检查 | 结果 |
| --- | --- |
| Flutter 3.47.6 | `flutter pub get --offline` 成功，`flutter analyze --no-pub --no-fatal-infos` 未发现问题，8 个 Dart 文件通过格式检查。 |
| 相关 Flutter 回归 | 144 个文件，1,948 项通过，0 失败、0 跳过。其中主页 39 项、代理整页 12 项、仪表盘明细整页 7 项，合计 58 项，包含新增 6 项。 |
| 单独截图检查 | 3 种主题 × 11 幅风景及 7 个边界布局，共 40 个场景通过。另在三个日本场景中切到代理页，合计 43 张整页实现图。3 张风景汇总图单独生成，截图检查未计入回归数。 |
| 额外仓库规则检查 | Windows 下按相同方法运行 `test/lint`，基线 `484a3f3` 和本次均为 18 项通过、9 项失败。忽略行号变化后，失败用例、文件及诊断内容相同。 |

9 项既有失败涉及设计包导入、资源释放、动态翻译键、平台依赖、长列表、拖动装饰、底部弹层滚动、输入建议和字号。底部弹层滚动规则在基线中已标出仪表盘明细的两个列表。本次没有放宽规则或修改豁免项。

<details>
<summary>展开查看相关回归的执行命令</summary>

```sh
dart run tool/test.dart test/widgets test/l10n test/pages/home_test.dart test/pages/desktop_proxies_test.dart test/pages/dashboard_details_test.dart test/views/dashboard test/views/proxies_group_offsets_test.dart test/views/proxies_list_test.dart test/providers/proxies_action_test.dart test/manager/proxy_manager_test.dart test/common/proxy_test.dart test/ui/shanlan_assets_test.dart test/manager/window_header_test.dart test/manager/window_manager_test.dart test/manager/theme_manager_test.dart test/views/theme_test.dart test/views/navigation_test.dart test/icons/glyph_painter_test.dart test/providers/outbound_ip_test.dart test/providers/ip_quality_test.dart test/providers/route_state_test.dart test/providers/routed_probe_test.dart test/providers/service_status_test.dart test/views/requests_test.dart test/views/logs_view_test.dart test/views/dns_queries_view_test.dart test/views/resources_view_test.dart test/views/connections_test.dart test/views/proxy_providers_view_test.dart -- --no-pub -j 5 -r expanded
```

</details>

- 运行测试时本机缺少 Cargo 和 rustc，按仓库说明在独立工作树临时关闭原生构建钩子并指定同版预编译 Rust 库。测试后恢复原始构建配置并重新解析依赖。没有从源码重建原生组件、打包或安装客户端。
- 使用模拟出口、配置、节点、连接与流量。内存读数来自 Flutter 测试进程，会随运行变化。截图加载 Windows 本地字体，将中文衬线字体回退到宋体。没有启动真实代理、接入真实订阅或改变宿主机网络。
- 窗口、键盘、启停与开关验证至组件和模拟动作层，模式及接管开关的失败场景通过回写状态模拟。移动布局在 Windows 测试窗口中验证。没有执行系统级窗口操作、手机真机或读屏软件测试，也未测量引擎实际解码次数及设备帧耗时。
