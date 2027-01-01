# ExitBar

**[下载 ExitBar 1.3 · Download DMG](https://github.com/NY-WaKeUp/ExitBar/releases/download/v1.3/ExitBar-1.3.dmg)** · macOS 14.0+ · Apple silicon & Intel · [SHA-256](https://github.com/NY-WaKeUp/ExitBar/releases/tag/v1.3)

Check the IP address that ChatGPT sees, pin a reference IP, and track iPhone USB traffic from your Mac menu bar.

ExitBar checks once a minute by default. Choose 30 seconds, 1 minute, 2 minutes or 5 minutes in the menu.

当浏览器、终端和不同网站走不同代理时，通用查 IP 工具看到的地址可能与 ChatGPT 看到的地址不同。ExitBar 直接向 ChatGPT 的检测地址发起请求，在菜单栏显示地区代码和完整的 IPv4 或 IPv6 地址。

[工具合集](https://github.com/NY-WaKeUp/macOS-MenuBar-Tools) · [SoundStrip 音乐频谱](https://github.com/NY-WaKeUp/SoundStrip) · [MIT](LICENSE)

![ExitBar 面板，使用文档示例地址和模拟流量](preview.png)

## 安装 / Install

打开 DMG，将 ExitBar 拖入「应用程序」，推出安装盘后从「应用程序」启动。在菜单栏中使用，无需安装 Xcode。

Open the DMG, drag ExitBar to Applications, eject the disk image and launch the app from Applications. Look for it in the menu bar.

此版本使用临时签名，未经 Apple 公证。若 macOS 拦截首次启动，请先核对上方 SHA-256，确认信任来源后参阅 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。

This build is ad hoc signed and has not been notarized by Apple. If macOS blocks it, verify the checksum and follow [Apple’s guidance](https://support.apple.com/102445) only if you trust the source.

## 从源码构建（可选）

需要 macOS 14 或更新版本、Swift 6 编译器和 macOS SDK。使用 Xcode 16 或更新版本，或安装对应的 Command Line Tools。无需安装第三方包。

```sh
git clone https://github.com/NY-WaKeUp/ExitBar.git
cd ExitBar
./build.sh
open build/ExitBar.app
```

也可以从 GitHub 的 **Code → Download ZIP** 下载源码，解压后在项目目录执行最后两条命令。需要长期保留时，把生成的 App 拖到「应用程序」。

## 如何使用

1. 点击菜单栏里的 IP，查看地址、地区和最近一次检测时间。点击「复制」即可复制完整地址。
2. 确认当前线路正确后，点击「设为基准 IP」。以后每次检测都会对比地址。出口变化或检测失败时，状态点变红。想换基准时先清除，再重新设定。
3. 连接 iPhone USB 个人热点后，面板显示今天和本月的上传、下载合计。只累计应用运行期间的接口增量，包含该接口上的其他流量。运营商账单以运营商计量为准。

在「IP 检测间隔」中选择 30 秒、1 分钟（默认）、2 分钟或 5 分钟。设置会保存在本机。间隔从上次检测完成时算起，实际时间受定时器和网络延迟影响。间隔越短，请求越多。失败后约 1 分钟重试，也可以手动刷新。

IPv4 和 IPv6 是不同地址，切换地址族也会触发变化提示。菜单栏空间不足时，长 IPv6 地址可能被 macOS 隐藏。

## 分流与隐私

应用默认跟随系统网络设置，使用临时 HTTPS 会话读取 [ChatGPT 的 trace 页面](https://chatgpt.com/cdn-cgi/trace)。无需 ChatGPT 账号，不携带浏览器 Cookie。请求会让目标服务看到本次连接的公网 IP。基准 IP 和流量计数保存在本机。菜单栏会显示完整 IP，分享屏幕时请留意。

检测结果仅代表本次请求。如果代理规则按应用、网址或进程分流，其他客户端可能走不同路径。ExitBar 不修改代理或路由。

### 可选的 FlClash 支持

默认不读 FlClash 数据库。需要自定义时，在 [Network.swift](src/Network.swift) 顶部的 `Settings` 修改对应选项，再重新构建。

| 设置 | 用途 |
| --- | --- |
| `proxyPort` | 设为本机 HTTP CONNECT 或混合代理端口，默认 `nil` 跟随系统 |
| `interfaceOverride` | 默认查找名为 `iPhone USB` 的系统服务。若已改名，填写实际 BSD 接口名，可用 `networksetup -listnetworkserviceorder` 查看 |
| `usbNodePrefix` 和 `wifiNodePrefix` | 填写分别对应 USB IPv6 和 Wi-Fi 的节点名前缀，例如 `USB-` 和 `WIFI-`。两者必须非空且无前缀重叠 |

启用节点匹配后，应用只读本机 FlClash 的用量数据库，比较 ExitBar 对 chatgpt.com 发起请求前后的计数变化。线路识别取决于你的节点命名和实际绑定，不能单凭 IP 判断。统计有延迟，数据库不可用、记录不足或线路不明确时会显示「待确认」。FlClash 数据库结构变化可能影响这项功能。

## 验证

在有图形桌面的 Mac 上运行 `./test.sh`，检查检测间隔、设置保存、失败重试、地址解析、基准对比、线路匹配、流量累计、重连和跨月重置，并生成 `build/preview.png`。测试使用示例数据，不向 ChatGPT 发出请求。
