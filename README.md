# Mihu

100% 开源可控的 **HarmonyOS NEXT** 原生网络代理客户端，基于官方 [`mihomo`](https://github.com/MetaCubeX/mihomo)（`v1.19.36`）内核从源码自编译构建。

## 界面预览

| 首页 | 分流规则 | 设置 | 应用分流 | 活动监控 |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home.jpg" width="180" alt="首页" /> | <img src="docs/screenshots/rules.jpg" width="180" alt="分流规则" /> | <img src="docs/screenshots/settings.jpg" width="180" alt="设置" /> | <img src="docs/screenshots/appsplit.jpg" width="180" alt="应用分流" /> | <img src="docs/screenshots/monitor.jpg" width="180" alt="活动监控" /> |

## 核心特性

- **100% 开源可控内核与轻量化打包**：使用支持 OpenHarmony 的 Go 工具链从官方 `github.com/metacubex/mihomo` 源码交叉编译 `arm64-v8a` `libmihomo_core.so`（裁剪冷门组网模块并开启 `compressNativeLibs`，安装包约 19 MB），经轻量化 C++ NAPI（`libmihu_napi.so`）桥接 `VpnExtensionAbility` 与 gVisor TUN。
- **首页一体化管理**：连接开关、代理模式切换与节点/订阅折叠列表同页展示；支持 `vless://`、`vmess://`（兼容 V2RayN、Xray、Shadowrocket 格式）、`trojan://`、`ss://`、`hy2://`、`tuic://`、Clash/V2Ray 订阅链接与本地 YAML 导入，连接前即可浏览/切换订阅、预选节点并开启 `unified-delay` 统一延迟离线测速。
- **规则 / 全局 / 直连与双模 DNS**：
  - 默认启用 **真实 IP（`redir-host`）模式** 与 `direct-nameserver`（`223.5.5.5` / `119.29.29.29`），避免缓存 IP 的游戏、银行、IM 等应用连接异常；同时支持在设置中一键切换为 **Fake-IP** 模式（内置 `fake-ip-filter`）。
  - 国内 `cncidr` 规则集支持按解析后的真实 IP 自动直连，未收录域名也可准确分流。
- **独立规则页与可替换开源规则集**：一级「规则」页支持高优自定义规则（`DOMAIN-SUFFIX`、`DOMAIN`、`DOMAIN-KEYWORD`、`IP-CIDR`）、自由替换远程 `rule-provider` 地址（内置 Loyalsoldier / MetaCubeX 预设）与热重载即时生效。
- **活动监控与持久化诊断日志**：内置 `连接 / 日志 / 诊断` 三标签；连接列表直观标注 `直连` / `代理` / `拦截` 并支持长按一键加规则或断连；诊断日志支持 256 KB 自动轮转落盘、异常退出检测、断连后回溯查看与一键复制。
- **应用分流（Split Tunneling）**：基于 `vpnExtension.VpnConfig` 原生 `blockedApplications` / `trustedApplications`，支持全部代理、绕过已选应用、仅代理已选应用三种模式。
- **桌面服务卡片**：提供 **`1×2` / `2×2` / `2×4`** 三种尺寸桌面快捷卡片，一键开关 VPN、跳转首页或节点选择，并实时同步状态。
- **低内存保活与状态同步**：内置 Go 内存软上限与空闲内存归还、后台零轮询、冷启动自动附着运行中的 VPN 服务，以及跟随系统 / 浅色 / 深色沉浸式界面。

## 系统架构

```text
ArkTS UI / 桌面服务卡片
        │  (Unix Domain Socket IPC: mihu_ipc.sock)
        ▼
MihuVpnAbility (VpnExtensionAbility)
        │  (C++ NAPI: libmihu_napi.so)
        ▼
libmihomo_core.so (mihomo v1.19.36 + gVisor TUN)
```

## 目录结构

```text
├── AppScope/                          # 应用包名 (com.mihu.harmony) 与图标资源
├── core/                              # Go mihomo 内核封装与鸿蒙交叉编译脚本
│   ├── core.go                        # 运行时管理、DNS/规则注入、离线解析与测速
│   ├── core_dns_test.go               # DNS 模式与规则路由单元测试
│   ├── exports.go                     # CGO 导出符号 (MihuCore*)
│   ├── bridge.h                       # C 回调桥接头文件
│   └── build_ohos.sh                  # arm64-v8a / x86_64 鸿蒙 .so 构建脚本
└── entry/
    └── src/main/
        ├── cpp/                       # C++ NAPI 包装 (libmihu_napi.so)
        └── ets/
            ├── components/            # 首页(含节点与订阅)、分流规则、设置、活动监控、应用分流
            ├── entryability/          # 窗口沉浸式适配与卡片拉起路由
            ├── formability/           # 桌面卡片生命周期管理 (MihuFormAbility)
            ├── model/                 # 数据模型与状态定义
            ├── pages/                 # 主页面与状态协调 (Index.ets)
            ├── service/               # 配置存储、规则集预设、诊断日志与卡片桥接
            ├── theme/                 # 浅色 / 深色主题调色板
            ├── vpn/                   # VpnExtensionAbility 与 VPN 控制器
            └── widget/                # 1×2 / 2×2 / 2×4 桌面服务卡片页面
```

## 快速安装

### 方式一：使用 auto-installer 直接安装未签名包（推荐，免配开发环境）

1. 前往 [Releases](https://github.com/YasinTian/Mihu/releases) 下载最新 Release 中的 `Mihu-vX.Y.Z-unsigned.hap`（兼容 HarmonyOS 5.0+ / `5.0.0(12)` 及以上）。
2. 手机开启 **开发者模式** 与 **USB 调试 / 无线调试**，使用 [auto-installer（小白调试助手）](https://github.com/likuai2010/auto-installer) 连接设备。
3. 将未签名 HAP 拖入工具，按提示登录自己的华为开发者账号自动完成重签名与安装。

> Mihu 仅申请了 `INTERNET`、`GET_NETWORK_INFO`、`KEEP_BACKGROUND_RUNNING` 三项普通权限，且运行时动态读取包名，重签名后 VPN、应用分流与桌面服务卡片均可正常使用。

### 方式二：使用预编译内核 + DevEco Studio（免配 Go 环境）

1. 前往 [Releases](https://github.com/YasinTian/Mihu/releases) 下载 `libmihomo_core-arm64-v8a.so`。
2. 重命名为 `libmihomo_core.so` 并放入 `entry/libs/arm64-v8a/libmihomo_core.so`。
3. 使用 DevEco Studio 打开项目，自动签名后一键运行到真机。

### 方式三：100% 从源码构建

### 环境要求

- **DevEco Studio**（兼容 HarmonyOS 5.0+ / `5.0.0(12)`，目标编译 SDK 26+，自带 OpenHarmony NDK 与 `hvigorw` / `ohpm` / `hdc`）
- **Go 1.26+** 及支持 `GOOS=openharmony` 的 Go 工具链（如 [`ohos-go`](https://github.com/star4277/ohos-go)）

### 1. 编译 Go 内核并运行单测

```bash
cd core && go test -tags "with_gvisor,no_easytier,no_zerotier,no_tailscale,no_naive" -v ./... && cd ..
export OHOS_GO_ROOT="$HOME/.local/share/ohos-go"
./core/build_ohos.sh arm64
```

产物将生成在 `entry/libs/arm64-v8a/libmihomo_core.so`，并自动更新 `entry/src/main/cpp/include/libmihomo_core.h`。

### 2. 安装依赖并构建 HAP

```bash
ohpm install
(cd entry && ohpm install)
hvigorw assembleHap -p product=default -p buildMode=debug --no-daemon
```

### 3. 签名与真机安装

1. 在 DevEco Studio 中打开 `File -> Project Structure -> Signing Configs`，勾选 `Automatically generate signature` 为 `com.mihu.harmony` 签发调试证书。
2. 重新执行 `hvigorw assembleHap` 生成签名包后，通过 `hdc` 安装到设备：

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

## 注意事项与排查

- **切勿提交签名文件**：`.gitignore` 已排除 `.sign/`、`*.p12`、`*.p7b`、`*.cer` 等签名敏感文件及构建产物。
- **配置生效时机**：
  - **DNS 模式** 与 **分流规则** 支持在 VPN 已连接状态下热重载即时生效。
  - **IPv6**、**TUN MTU** 与 **应用分流** 修改后需重新连接 VPN 生效。

## 开源致谢与许可证

- 内核基于 [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo) 构建
- OpenHarmony Go 工具链参考 [ohos-go](https://github.com/star4277/ohos-go)
- 默认规则集预设来源：[Loyalsoldier/clash-rules](https://github.com/Loyalsoldier/clash-rules)、[MetaCubeX/meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)

本项目基于 [GPL-3.0](LICENSE) 开源。
