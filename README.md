# android-ai-gateway

[English](README.en.md)

把一台已 root 的 Android 手机变成内网模型出口：手机通过 Tailscale 加入 tailnet，在手机上常驻
[New API](https://github.com/QuantumNous/new-api) 网关，其它设备（macOS / Windows / 任意 tailnet 成员）
只需填一个 OpenAI 兼容的 `base_url` 就能访问内网模型。

## 两种形态

| 形态 | 说明 | 目录 |
| --- | --- | --- |
| **Magisk 模块（推荐）** | 单模块、安装零联网；内置 tailscaled/tailscale 静态二进制、new-api、glibc 运行时；开机自启 + 60s 看门狗 | `module/`、`pack.sh` |
| Termux + proot（备用） | 网关以非 root 身份运行，更安全但步骤多；由 `install.sh` 部署 | `termux/`、`root/`、`mac/`、`templates/` |

## 功能

- **Tailscale 组网**：模块内置 tailscaled 1.106.6 静态 arm64 二进制，不占 VpnService，不显示 VPN 图标
- **New API 网关**：OpenAI 兼容聚合，按模型名路由到上游渠道；自带 glibc 2.36 运行时，用加载器直接跑 glibc 动态链接二进制
- **防火墙**：iptables 只放行 `tailscale0` 入站的网关端口
- **自愈**：`boot.sh` 每 60 秒检查 tailscaled 与 new-api，掉线自动拉起
- **运维脚本**：`ops.sh status|ip|login|logs|restart|restart-ts|diag`

## 环境要求

- arm64 Android 设备，已 root，已安装 Magisk（建议 v20.4+）
- 一个 Tailscale 账号（或自建 Headscale），以及一个 preauthkey / 浏览器授权
- 需要访问内网模型服务的能力由手机所在的网络提供

## 安装（Magisk 模块）

从 Releases 下载 `ai-gateway-module.zip`，或按下方「从源码打包」自行构建。

1. Magisk → 模块 → 从本地安装 → 选择 `ai-gateway-module.zip`
2. 重启手机
3. 授权 Tailscale（二选一）：
   - **preauthkey**：`su -c 'echo "tskey-auth-xxxx" > /data/adb/gw/authkey && chmod 600 /data/adb/gw/authkey && sh /data/adb/gw/scripts/ops.sh restart-ts'`
   - **浏览器授权**：`su -c 'sh /data/adb/gw/scripts/ops.sh login'`，打开打印出的授权链接
4. 体检：`su -c 'sh /data/adb/gw/scripts/ops.sh status'`，应看到 `gateway: OK` 与 `tailscale: OK 100.x.y.z`
5. 手机浏览器打开 `http://127.0.0.1:9983`，首次进入是初始化向导，按提示创建管理员账号
6. 「渠道」里添加上游（类型 OpenAI、Base URL 填内网地址，不带 `/v1`），「令牌」里创建 `sk-...`
7. 客户端填 `base_url = http://<手机tailnetIP>:9983/v1` 与上一步的令牌

> 首次进入的登录链接若通过浏览器授权，打开 `https://login.tailscale.com/a/…` 页面即可；
> 若你看到的是 controlplane 的 JSON，说明拿到了非授权链接，用 `ops.sh login` 重新获取。

## 常用命令

```sh
su -c 'sh /data/adb/gw/scripts/ops.sh status'      # 三项体检
su -c 'sh /data/adb/gw/scripts/ops.sh ip'          # 手机 tailnet IP
su -c 'sh /data/adb/gw/scripts/ops.sh logs'        # 两端日志
su -c 'sh /data/adb/gw/scripts/ops.sh restart'     # 只重启网关
su -c 'sh /data/adb/gw/scripts/ops.sh restart-ts'  # 重建 tailscaled
su -c 'sh /data/adb/gw/scripts/ops.sh diag'        # glibc 加载器自检
```

改端口：`su -c 'echo 3001 > /data/adb/gw/port && sh /data/adb/gw/scripts/ops.sh restart'`

数据都在 `/data/adb/gw`（`one-api.db` 存渠道与令牌，`ts-state` 存 Tailscale 登录态）；卸载模块不会删数据。
备份请连同 SQLite WAL 文件一起拷：`su -c 'cp /data/adb/gw/one-api.db* /sdcard/Download/'`。

如果内网上游也用了 `100.64.0.0/10`（和 Tailscale CGNAT 网段重叠），
Tailscale 的 `ts-input` 会丢掉这些来源的回包；把上游地址写进 `/data/adb/gw/allow-src`
（每行一个 IP/CIDR），`allow-src.sh` 会在 `ts-input` 链最前面放行，再
`su -c 'sh /data/adb/gw/scripts/ops.sh restart-ts'` 即可。

## 目录结构

```
android-gateway-kit/
├── module/                     Magisk 模块源码
│   ├── customize.sh            安装脚本（解包载荷到 /data/adb/gw，不启动服务）
│   ├── module.prop
│   ├── service.sh              开机入口（等 sys.boot_completed）
│   ├── uninstall.sh
│   ├── README.md               模块使用说明
│   └── scripts/                boot.sh / start-ts.sh / start-gw.sh / ops.sh
├── glibc/                      aarch64 glibc 2.36 运行时（new-api 依赖）
├── META-INF/                   Magisk 模块安装器桩
├── pack.sh                     合成 dist/ai-gateway-module.zip
├── .github/workflows/release.yml  打 tag 自动拉取依赖并发布模块 Release
├── termux/                     Termux 侧启动、运维、批量导入脚本
├── root/                       旧版 tailscaled-daemon 模块
├── templates/channels.example.json  批量导入渠道模板
├── mac/push-to-phone.sh        macOS adb 推包辅助
├── install.sh                  Termux 备用方案安装脚本
├── bin/                        （不入库）tailscale、tailscaled、new-api 二进制
└── dist/                       （不入库）打包产物
```

## 从源码打包

`bin/` 与 `dist/` 不入库（`new-api` 约 133 MB，超出 GitHub 单文件 100 MB 限制）。自行打包需准备：

- `bin/tailscale`、`bin/tailscaled`：Tailscale 官方静态 arm64 二进制（1.106.6，`pkgs.tailscale.com/stable/`）
- `bin/new-api`：New API v1.0.0-rc.53 linux arm64
- `glibc/`：aarch64 glibc 2.36（`ld-linux-aarch64.so.1`、`libc.so.6` 等，已在本仓库）

然后：

```sh
./pack.sh          # 生成 dist/ai-gateway-module.zip
```

## 版本记录

- **v1.0.5**：新增 GitHub Actions 自动发布流程（打 `v*` tag 或手动触发），
  自动拉取 Tailscale、New API arm64 并校验 SHA-256，合成模块 zip 发布到 GitHub Releases；
  仓库采用 MIT-NC（非商业）许可证。
- **v1.0.4**：默认网关端口从 3000 改为 9983，自动清理旧 3000 端口防火墙规则。
- **v1.0.3**：修复防火墙误拦回环导致手机浏览器打不开 `127.0.0.1:3000` / `ops.sh status` 误报；
  清理旧版防火墙规则；`ops.sh status` 增加 HTTP 健康检查；已上线时清掉过期授权链接；
  升级安装时先停旧进程；文档更正 SQLite 文件名为 `one-api.db`、
  rc.53 首次部署为创建管理员向导（无默认密码）、备份需带上 WAL 文件；
  新增 `/data/adb/gw/allow-src`：内网上游与 Tailscale `100.64.0.0/10` 冲突时放行回包。
- **v1.0.2**：修复 new-api 进程检测（经 glibc 加载器启动后 `pidof new-api` 无效，改用 `ps` 匹配命令行）；
  授权链接抓取排除 JSON 引号。
- **v1.0.1**：安装阶段不再启动服务（避免无 authkey 时 `tailscale up` 阻塞刷机）；
  `tailscale up` 后台执行并限时抓取授权链接；无 authkey 时自动写 `login-url.txt`。
- **v1.0.0**：首个可用版本（安装期自检 glibc 加载 new-api 通过）。

## 已知限制

- 网关与 tailscaled 以 root 运行；安全边界依赖 iptables 仅放行 tailscale0 入站和手机锁屏密码
- tailscaled 启动时需要修补 Android netd 路由（`start-ts.sh` 已处理，WiFi 重连后由看门狗重试）
- 仅支持 arm64
- 仓库不包含第三方二进制与构建产物，请从 Releases 下载成品 zip 或自行准备 `bin/`

## 第三方组件

- Tailscale（BSD-3-Clause）
- New API（Apache-2.0 等项目许可，详见上游）
- glibc 2.36（LGPL-2.1）
- DSH 仅作为开发工具出现，本仓库与上述上游无隶属关系

## 许可证

本仓库自有代码与打包脚本采用 [MIT Non-Commercial License（MIT-NC）](LICENSE)，
仅限非商业用途；`bin/` 中打包的 Tailscale、New API 及 `glibc/` 运行时遵循各自上游许可证。
