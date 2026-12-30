# IP Bar

[English](README.md)

[**下载 IP Bar 1.0 通用版 DMG**](https://github.com/soqt/ip-bar/releases/download/v1.0/IP-Bar-1.0-universal.dmg) · macOS 14 及以上 · 支持 Apple 芯片和 Intel Mac

打开 DMG，把 **IP Bar** 拖入「应用程序」，推出磁盘映像后从「应用程序」启动。无需安装开发工具。

1.0 版采用本地临时签名，未经 Apple 公证，首次打开时可能被 macOS 拦截。请先查看[发布说明与 SHA-256 校验值](https://github.com/soqt/ip-bar/releases/tag/v1.0)，并参考 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。

## 使用方法

原生 macOS 菜单栏应用，从左到右显示网络出口所在国家或地区的旗帜、公网 IP 和城市。国家或地区未知时显示 🌐。点击菜单栏可以复制 IP、查看地区和运营商、立即重测或退出。应用只在菜单栏运行，不显示 Dock 图标。

首次打开会根据系统语言偏好选择英文或简体中文。点击「Language → 简体中文」或「语言 → English」可立即切换，应用会记住选择。

在菜单中勾选「登录时自动启动」，macOS 就会在当前用户登录后启动 IP Bar。取消勾选即可关闭。手动退出不会更改登录项。

启动、网络路径变化、Mac 唤醒时会查询，平时约每 5 分钟刷新一次。使用 VPN 或分流代理时，城市对应查询服务看到的网络出口。IP 定位只能估算城市。

## 网络属性

下拉菜单用彩色圆点标记 IP 类型、数据中心和代理检测结果。红色表示数据中心或代理类命中，绿色表示移动网络、互联网服务商或对应检测未命中。橙色表示按托管类 ASN 推断，灰色表示等待、信息不足或其他中性类型。颜色只表示分类，不评价 IP 安全性。

在菜单中可以查看和复制 ASN、数据中心分类、代理检测结果、自治系统类型、运营商、所属组织、关联域名和注册机构。运营商和组织同名时合并为一行。将鼠标停在菜单栏标题上也可以查看摘要。

应用通过 HTTPS 请求 [ipwho.is](https://ipwhois.io/documentation) 获取地理位置和网络归属，无法获取完整结果时尝试 ipinfo.io，仍无 IP 时请求 api64.ipify.org。同时请求 [IPQuery](https://ipquery.io/developers/fields/) 查询当前出口的网络分类，仅在两边的 IP 一致时采用。各服务能看到请求的出口 IP。应用不申请定位权限，不把查询历史写入磁盘。

- 数据中心显示「是」表示 IPQuery 将该地址识别为数据中心。显示「未检出」只表示数据库未命中，不能据此认定为住宅 IP。
- 如果没有该地址的分类结果，托管类自治系统显示「疑似（按 ASN 推断）」，其他情况显示「未知」。
- 代理检测反映 IPQuery 对 VPN、代理、Tor 出口的标记，无法据此确定本机是否开启了代理。

## ASN 流量

ASN 下方显示 [Cloudflare Radar](https://developers.cloudflare.com/api/radar/http/methods/summary/) 近 7 天观测到的该自治系统 HTTP 请求占比。Human 和 Bot 分别表示可能由真人和自动化程序发起的请求。百分比描述整个 ASN，无法据此推断单个地址的访问行为。点击可复制占比，悬停可查看来源。

默认构建不启用流量统计。如需启用，先安装 Node.js 和 Wrangler 并登录有权读取 Radar 的 Cloudflare 账户，然后运行 `IPBAR_RADAR=1 ./build.sh "$HOME/Applications"`。构建时会记录本机工具路径。查询助手使用当前用户的 Wrangler 登录会话，仅向 Cloudflare 官方接口请求对应 ASN 的统计，应用包内不保存令牌。成功结果按 ASN 在内存中缓存一小时。工具路径失效、未登录、权限不足或缺少样本时会显示「暂无数据」，其他功能仍可使用。更换 Node.js 或 Wrangler 路径后请重新构建。

## 在本机构建

需要 macOS 14 或更新版本和 Swift 6 工具链。更新前先退出正在运行的 IP Bar。

```sh
git clone https://github.com/soqt/ip-bar.git
cd ip-bar
./build.sh "$HOME/Applications"
open "$HOME/Applications/IP Bar.app"
```

不传目录时，构建产物位于 `.build/IP Bar.app`，使用本地临时签名。

## 实测

运行 `swift test` 可执行离线测试。在 macOS 图形登录会话下运行以下命令可分别检查英文和中文版本。应用会执行一次真实网络查询，输出菜单栏标题和菜单项，检查状态项是否可见，然后退出该次测试进程。

```sh
"$HOME/Applications/IP Bar.app/Contents/MacOS/IPBar" --check -IPBarLanguage en
"$HOME/Applications/IP Bar.app/Contents/MacOS/IPBar" --check -IPBarLanguage zh-Hans
```
