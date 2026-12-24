# 山岚 · 桌面出口绢印风景

[父规格 #1](https://github.com/ATRI-KWAII/FLCash-Gai/issues/1) · [素材工单 #3](https://github.com/ATRI-KWAII/FLCash-Gai/issues/3)

在仓库内直接打开 [离线模拟仪表盘](preview.html)，用右上角的菜单切换场景和背景。也可以在本地地址末尾加 `?scene=HK&theme=black`。页面使用固定示例数据和本地 WebP，按钮不控制代理。

| 窗口 | 整页样例 | 全部 11 幅，从左至右依次为浅色、深色和纯黑 |
| --- | --- | --- |
| 1240 × 800 | [富士山 · 浅色](dashboard-1240.png) | [645 × 215 显示尺寸](comparison-1240.webp) |
| 900 × 800 | [超级树 · 深色](dashboard-900.png) | [约 435 × 145 显示尺寸](comparison-900.webp) |

## 文件清单

对照图从上到下与表格同序。日本沿用父规格指定的 [原画版本](https://github.com/ATRI-KWAII/FLCash-Gai/blob/a49457ab3092e2c03d8b46cea07e4b9091565070/docs/design/shanlan/fuji-print.png)，其余十幅由 OpenAI ImageGen 以它为风格参考生成，分幅后统一墨色，陶土橙限于落日、反光和局部光源。参考 PNG 只在此处留档。桌面端仅打包 [11 份透明 WebP](../../../assets/images/shanlan/)，每幅 1290 × 430，共 2,303,958 字节，约 2.20 MiB。

| 出口或状态 | 风景 | 高清 PNG | PNG 字节 | 桌面 WebP | WebP 字节 |
| --- | --- | --- | ---: | --- | ---: |
| JP | 日本富士山与落日 | [2172 × 724](fuji-print.png) | 2969951 | [jp.webp](../../../assets/images/shanlan/jp.webp) | 214640 |
| HK | 中国香港维港 | [1536 × 512](prints/hk.png) | 1540666 | [hk.webp](../../../assets/images/shanlan/hk.webp) | 210694 |
| SG | 新加坡滨海湾超级树 | [1536 × 512](prints/sg.png) | 1587487 | [sg.webp](../../../assets/images/shanlan/sg.webp) | 231820 |
| KR | 韩国南山塔 | [1536 × 512](prints/kr.png) | 1467049 | [kr.webp](../../../assets/images/shanlan/kr.webp) | 202518 |
| AU | 澳大利亚悉尼海湾 | [1536 × 512](prints/au.png) | 1416825 | [au.webp](../../../assets/images/shanlan/au.webp) | 206634 |
| GB | 英国泰晤士河与大本钟 | [1536 × 512](prints/gb.png) | 1530356 | [gb.webp](../../../assets/images/shanlan/gb.webp) | 215462 |
| FR | 法国埃菲尔铁塔 | [1536 × 512](prints/fr.png) | 1371896 | [fr.webp](../../../assets/images/shanlan/fr.webp) | 224298 |
| DE | 德国法兰克福河畔 | [1536 × 512](prints/de.png) | 1611359 | [de.webp](../../../assets/images/shanlan/de.webp) | 218904 |
| US | 美国加州棕榈海岸 | [1536 × 512](prints/us.png) | 1539432 | [us.webp](../../../assets/images/shanlan/us.webp) | 209262 |
| 未启动 | 月下山景 | [1536 × 512](prints/offline.png) | 1615309 | [offline.webp](../../../assets/images/shanlan/offline.webp) | 179754 |
| 无可用地区或其他地区 | 抽象山脉与经纬线 | [1536 × 512](prints/default.png) | 1400612 | [default.webp](../../../assets/images/shanlan/default.webp) | 189972 |

## 接入与验收

- 未启动优先选 `offline`。运行中按探测到的地区码选图。无可用地区显示「当前出口」，已知但未收录的地区保留当地名称，两者都用 `default`。预览中的「加拿大」用来验证后者。
- 保持 3∶1 等比完整显示，接入时按容器尺寸和像素密度解码当前一幅。图层不参与朗读。墨线、雾层和纸纹用透明度表现，四边渐隐，纸色由页面提供。
- 预览底色为浅色 `#f8f7f2`、深色 `#24231f` 和纯黑。深色与纯黑对墨层应用 `invert(1) hue-rotate(180deg)`，保留陶土橙。未连接图在变换前以径向渐变补亮反相后的月面，位置与半径见 [预览样式](preview.html)。
- 在 Windows Edge 离线模式下逐一打开两种尺寸、三种背景、11 个场景和额外的加拿大回退样例。72 次加载均成功，页面无溢出，文字区和插画最小间隔分别约 122 和 18 像素。检查两张对照图，未见明显摩尔纹、矩形接缝或主体裁切。
- 在仓库根目录运行 `flutter test test/ui/shanlan_assets_test.dart`，从 Flutter 资源包解码全部场景并检查宽高比、分辨率和四边透明度。此工单用模拟仪表盘验收，实际出口探测、状态联动和切换动画由后续界面工单接入。
