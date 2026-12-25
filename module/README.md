# AI Gateway（Magisk 模块）

一台 root 手机当内网模型出口。刷入 → 重启 → 授权一次 → 配模型，**安装过程零联网**。

## 它装了什么

- `/data/adb/gw/bin/tailscaled`、`tailscale`：Tailscale 官方静态二进制 1.106.6
- `/data/adb/gw/bin/new-api`：网关本体（OpenAI 兼容聚合，按 model 名路由）
- `/data/adb/gw/glibc/`：ld-linux + libc 2.36，new-api 靠它才能跑（bionic 加载不了）
- `/data/adb/gw/scripts/`：启动、自愈、运维脚本
- `/data/adb/gw/logs`、`ts-state`：日志与登录状态

## 装完三步

### 1. 授权 tailscale

有 preauthkey（推荐，免交互）：

```sh
su -c 'echo tskey-xxxx > /data/adb/gw/authkey && chmod 600 /data/adb/gw/authkey'
su -c 'sh /data/adb/gw/scripts/ops.sh restart-ts'
```

自建 Headscale 再加一行：

```sh
su -c 'echo https://你的控制面 > /data/adb/gw/login-server'
```

没有 key 也行：`su -c 'sh /data/adb/gw/scripts/ops.sh login'` 会打印授权链接，
手机浏览器打开点一下即可；状态存在 `/data/adb/gw/ts-state`，重启不掉。

### 2. 打开网关

手机浏览器 `http://127.0.0.1:9983`，首次进入是初始化向导，按提示创建管理员账号。

加渠道：类型 `OpenAI`，Base URL 填 `http://内网IP:端口`（不带 `/v1`），
密钥填上游 key（不校验就填 `sk-local`），模型点「获取模型列表」。

### 3. 发令牌

网页「令牌」里建一个 `sk-...`，客户端用它。

客户端 base_url：`http://<手机tailnetIP>:9983/v1`

## 常用命令

- `ops.sh status` — 三项体检
- `ops.sh ip` — 手机 tailnet IP
- `ops.sh diag` — glibc 自检 + 文件检查
- `ops.sh logs` — 两端日志
- `ops.sh restart` — 只重启网关
- `ops.sh restart-ts` — 重建 tailscaled（带 netd 路由补丁）

全部形如 `su -c 'sh /data/adb/gw/scripts/ops.sh status'`。

改端口：`echo 3001 > /data/adb/gw/port` 然后 `ops.sh restart`（防火墙规则下一轮自动更新）。

如果内网上游也在 `100.64.0.0/10` 网段（和 Tailscale CGNAT 重叠），
把上游 IP 写进 `/data/adb/gw/allow-src`（每行一个 IP/CIDR），
`allow-src.sh` 会在 `ts-input` 链最前面放行这些来源的回包，然后 `ops.sh restart-ts` 生效。

## 数据与备份

`/data/adb/gw/one-api.db` 里是全部渠道、令牌、上游 key；SQLite 开了 WAL，备份时连同 `-wal`、`-shm` 一起拷：

```sh
su -c 'cp /data/adb/gw/one-api.db* /sdcard/Download/'
```

## 卸载

Magisk 里移除模块：停进程、删模块目录，`/data/adb/gw` 数据保留；
要清干净再 `su -c 'rm -rf /data/adb/gw'`。

## 已知点

- 网关以 root 运行（一键的代价）。安全边界靠 iptables 只放行 tailscale0 + 手机锁屏密码；
  介意就改走 Termux + proot 那套（非 root）。
- v1.0.1：安装阶段不再启动任何服务（避免 `tailscale up` 无 authkey 时卡住刷机）；
  `start-ts.sh` 里 `up` 改为后台执行并限时抓取授权链接。
- 首次登录必须授权一次，之后靠 ts-state 自动续。
- 真机已确认 glibc 加载 new-api 正常（v1.0.0 安装日志自检打印 1.0.0-rc.53）。
- v1.0.2：new-api 经 glibc 加载器启动后进程名不是 new-api，`pidof` 判不到，
  状态/自愈/重启改用 `ps` 匹配命令行；授权链接抓取排除 JSON 引号。
- v1.0.3：防火墙改为放行回环（修复手机浏览器打不开 `127.0.0.1:3000`），
  旧的误拦规则自动清理；`ops.sh status` 增加 HTTP 健康检查；升级先停旧进程；
  rc.53 首次部署是创建管理员向导，备份需连同 `-wal`/`-shm`。
- v1.0.4：默认端口改为 9983（旧 3000 规则由 `harden` 自动清理）。
