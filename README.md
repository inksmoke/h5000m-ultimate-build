# Hiveton H5000M (MT7987A + MT7992E + MT5700M-CN) 2026 毕业养老包云端编译仓库

本仓库基于 **ImmortalWrt `master`（Linux 6.18）**，专为 **Hiveton H5000M + 鼎桥 MT5700M-CN 5G CPE** 打造，覆盖「内核 BTF/eBPF 能力 + 动态抗 Bufferbloat + 零开销分流 + Rust 模组/风扇栈 + 实测 3,364 万包零丢包固化调优」，推送到 GitHub 后点击 **Run workflow** 即可一键云端出包。

---

## 一、核心技术栈与预装清单

| 维度 | 组件 / 内核能力 | 核心收益 |
| :--- | :--- | :--- |
| **底层内核 (6.18)** | `BTF` + `BPF_EVENTS` + `XDP_SOCKETS` + `TCP BBR` + `CAKE` + **`DualPI2 (RFC 9332 L4S)`** | 解锁全部现代 eBPF/L4S 内核能力，彻底补齐现固件短板 |
| **透明分流** | **`daed`** (`daed` + `daed-geoip` + `daed-geosite` + `luci-app-daed` 中文界面) | eBPF 内核态零拷贝分流，**国内网游零延迟损耗**，仅海外流量走代理 |
| **DNS & 全家去广告** | **`dnsmasq-full`** + **`adblock-lean`**（预装就绪） | 零常驻额外进程，极低内存占用，与 `daed` 100% 兼容 |
| **抗 Bufferbloat / 游戏护航** | **`QoSmate`（含中文 LuCI + 内置 Autorate）** + **`cake-autorate`**（预配纯中国大陆探测节点） | 边听网易云/看直播/后台下载，边打有线网游，延迟稳如直线 |
| **实时流量监控** | **`Bandix` + `luci-app-bandix`**（Rust + eBPF） | 纳秒级单设备实时速率、连接数、DNS 可视化监控 |
| **5G 模组与硬件控制** | **Rust `mt5700d` (`luci-app-mt5700`)** + **Rust v3.x `luci-app-h5000m-fancontrol`** + **`luci-app-h5000m-netmode`** | 同步内置 **DTS 风扇补丁**（`patches/h5000m-userspace-fan-control.patch`），彻底根治 40°C 内核抢占锁死 50% 转速问题，预置静音自定义曲线 |
| **零软件远程开关机** | **`Lucky` (`luci-app-lucky`)** + **`etherwake`** + **`samba4-admin` (`net rpc shutdown`)** | **电脑不装任何第三方软件**，实现局域网/外网手机一键开机（WoL）+ 安全关机（RPC），原生免费对接巴法云 → 米家 / 小爱同学 / 微信 / iOS 快捷指令 |
| **ROM 固化底层调优** | `99-h5000m-tuning.conf` + `h5000m-irq-affinity` + `96-h5000m-eth2-tuning` + `dnsmasq.resolv.conf` + `99-h5000m-graduation` | 四核 IRQ 绑核 + RPS/RFS 全核分流 + `cdc_ncm` 低延迟队列 + 2.4GHz CH1/HE20/WPA2 防误踢家电 + 5GHz CH52/HE160 + 无 Rebind 告警国内 NTP |
| **按需保留服务** | `samba4` + `wsdd2` + `usbmuxd` + `avahi-dbus-daemon` + `ttyd` + `dropbear`（保留密码登录） | 已精简 `homeproxy`/`easytier`/`gecoosac`/`wolultra`/`upnp`/`relayd`/`mt5700m` 旧冗余包 |
| **界面与工具** | 默认 `luci-theme-vantage`（已修复进度条中文字体截断）+ 备用主题 **`Aurora`** 与 **`Argon`**（含各自中文配置面板，后台一键切换）+ `fping` / `ethtool-full` / `iperf3` / `htop` / `tcpdump-mini` | 颜值与实用兼备，开箱即用 |

> **安全边界说明**：
> - 全部 DNS、NTP 与 QoS Autorate 探测节点**严格仅使用中国大陆节点**（`223.5.5.5`、`223.6.6.6`、`119.29.29.29`、`180.76.76.76`、`114.114.114.114`、`202.96.128.86`），绝不使用海外节点作为基础链路基准。
> - **默认不启用**实验性 Wi-Fi 7 `MLO`、**不启用** `MT7992E WED`、**不锁 5G 频段**（完整保留 200MHz 2CC n78 CA）。
> - 首次开机时 `qosmate`、`cake-autorate`、`adblock-lean`、`daed` 均处于安全待命状态，确保 5G 拨号与管理后台 100% 可达后再按需开启。

---

## 二、3 步一键云端出包教程

### 第 1 步：在 GitHub 创建一个新仓库
1. 登录 GitHub，新建一个仓库（公开或私有均可，例如 `h5000m-ultimate-build`），**不要勾选**自动创建 README 或 `.gitignore`。
2. 在仓库页面进入 **Settings → Actions → General → Workflow permissions**，确认选中 **Read and write permissions** 并保存（用于自动发布 GitHub Release）。

### 第 2 步：在本地推送本目录到 GitHub
打开 **PowerShell 7**，进入本仓库目录并执行：

```powershell
cd "d:\inkling\Documents\ai Project\openwrt\h5000m-ultimate-build"
git init -b main
git add .
git commit -m "feat: H5000M 2026 ultimate graduation firmware build"
git remote add origin https://github.com/<你的用户名>/h5000m-ultimate-build.git
git push -u origin main
```

### 第 3 步：一键触发云端编译
1. 打开你的 GitHub 仓库 → 点击顶部 **Actions** → 左侧选择 **Build H5000M Ultimate Graduation Firmware**。
2. 点击右侧 **Run workflow**：
   - 可选：先勾选 **`dry_run = true`** 跑一次快速体检（约 5 分钟，验证全部上游仓库、DTS 补丁、Bandix 哈希与 40+ 项 `defconfig` 强断言全部绿灯）。
   - 正式出包：保持 **`dry_run = false`**，按需填写默认 IP（默认 `192.168.10.1`）与出厂 Wi-Fi 名称/密码，点击绿色 **Run workflow** 按钮！
   - 因已启用 **Ubuntu 宿主机 Clang/LLVM（`CONFIG_BPF_TOOLCHAIN_HOST=y`）** + **Rust/Zig 交叉预编译**，首次冷编译约 **45–70 分钟**，命中缓存后二次构建仅需 **15–25 分钟**。
3. 编译完成后，在仓库右侧 **Releases**（或本次 Run 底部的 **Artifacts**）下载：
   - `H5000M-Ultimate-YYYYMMDD-sysupgrade.bin`
   - `SHA256SUMS.txt`

---

## 三、刷机与安全切换指南

### 刷机前必做（30 秒保命）
1. 在当前路由器 LuCI：**系统 → 备份与升级 → 生成备份**，把 `.tar.gz` 备份保存到本地电脑。
2. 抄录或导出你当前的 `HomeProxy` 美国节点链接（后续导入 `daed` 仅需粘贴一次）。
3. 核对下载的 `H5000M-Ultimate-YYYYMMDD-sysupgrade.bin` 的 SHA256 与 `SHA256SUMS.txt` 一致：
   ```powershell
   Get-FileHash .\H5000M-Ultimate-*-sysupgrade.bin -Algorithm SHA256
   ```

### 刷写固件（两种方式任选，均使用同一个 `sysupgrade.bin` 且绝不动不死 U-Boot）
> H5000M 的不死 U-Boot（不死鸟）位于 `mmcblk0p3 (fip)`，而 `sysupgrade.bin` 仅刷写 `mmcblk0p4 (kernel, 30 MiB)` 与 `mmcblk0p5 (rootfs, 7.2 GiB)`，**不会破坏不死 U-Boot 或 Wi-Fi `factory` 校准分区**。

- **方式 A（日常最省事）：LuCI 网页直接刷入**
  - 在当前路由器 LuCI「系统 → 备份与升级 → 刷写新固件」上传 `H5000M-Ultimate-YYYYMMDD-sysupgrade.bin`。
  - 因本次涉及大版本插件架构切换（`HomeProxy → daed`、`luci-app-mt5700m → Rust mt5700d`、`shell fancontrol → Rust v3.x fancontrol`），**强烈建议取消勾选「保留当前配置」**做一次干净的全新刷机。
- **方式 B（不死鸟 / U-Boot 网页刷机，最彻底且可随时救砖）**
  1. 路由器断电，用卡针按住 SIM 卡槽旁的 **Reset / U-Boot 按钮**不松手。
  2. 网线连路由器 LAN 口与电脑，给路由器通电，待电脑网卡识别连接后松开卡针。
  3. 浏览器访问 **`http://192.168.1.1`** 进入不死 U-Boot 刷机页面，直接上传同一个 `H5000M-Ultimate-YYYYMMDD-sysupgrade.bin` 刷入即可。
- 刷机过程中**切勿断电**，等待约 2–3 分钟重启完成后，网线或 Wi-Fi 访问 `http://192.168.10.1`（默认账号 `root`，首次登录无密码请立即在「系统 → 管理权」设置管理员密码）。
- 首次进入后：
  1. 在 **网络 → 无线** 把 2.4GHz / 5GHz 改成你习惯的 SSID 和密码（已预置 `CN`、2.4G CH1/HE20/WPA2/防踢休眠家电、5G CH52/HE160）。
  2. 在 **系统 → 风扇控制** 确认状态显示无内核抢占（40–50°C 稳态 25%，不再锁死 50%）。
  3. 在 **网络 → 移动网络 → 5G 模组管理** 确认 MT5700M 在线且处于 5G SA + 200MHz n78 CA。

---

## 四、刷完后的 4 项“起飞”激活清单（10 分钟永久养老）

### 1. 启用 `daed` 内核态透明分流（国内游戏 0 损耗）
1. 进入 LuCI：**服务 → daed**，勾选启用并保存应用，点击进入 daed Web 控制台（默认 `http://192.168.10.1:2023`）。
2. 在 **节点 / 订阅** 中粘贴你的美国 VLESS 节点。
3. **关键设置（防之前 IPv4-only VPS 导致的谷歌打不开）**：
   - 在 DNS 设置中，国内上游填 `udp://223.5.5.5:53` 与 `udp://119.29.29.29:53`；
   - 国外 DNS 走代理节点，**如你的美国 VPS 仅支持 IPv4 出口，请勿开启纯 IPv6 代理上游**。
4. 路由规则使用内置 `geosite:cn` + `geoip:cn` → `direct`（直连由 eBPF 在内核态直接放行，完全不进用户态），其余海外域名走美国节点；自定义黑白名单直接在图形界面增删即可！

### 2. 开启全屋零进程去广告（`adblock-lean`）
SSH 登录路由器执行一次交互初始化即可永久自动每周静默更新：
```sh
/etc/init.d/adblock-lean setup
/etc/init.d/adblock-lean enable
/etc/init.d/adblock-lean start
```
> 推荐选用 **Hagezi Multi Normal** 或 **Multi Light** 列表（内存占用极低，误杀率近乎为零）。

### 3. 开启 5G 动态抗 Bufferbloat（二者选其一，切勿同时开启！）
- **推荐方案 A（图形化，最省心）：QoSmate + 内置 Autorate**
  1. 进入 LuCI：**网络 → QoSmate**。
  2. 已为你预填好接口 `eth2`、算法 `CAKE (diffserv4)`、初始带宽 `280000 / 95000 Kbps` 及纯国内探测源（`223.5.5.5 119.29.29.29 180.76.76.76 223.6.6.6`）。
  3. 勾选 **启用 QoSmate**，并在 **Autorate** 标签页勾选 **启用动态调速** → 保存并应用。
- **进阶方案 B（硬核精细调优）：独立 `cake-autorate`**
  - 若你在 QoSmate 中关闭内置 Autorate（仅保留 QoSmate 的 CAKE 队列），可改用已预置国内探测节点的独立 `cake-autorate`：
    ```sh
    # 先核实 CAKE 入口虚拟网卡名（QoSmate 默认为 ifb-eth2）
    tc qdisc show | grep cake
    # 确认 /etc/cake-autorate/config.primary.sh 中的 dl_if 与之匹配后启用
    /etc/init.d/cake-autorate enable
    /etc/init.d/cake-autorate start
    ```

### 4. 有线游戏 PC 一键开启 `DSCP 46 (EF)` 游戏最高优先级（Windows）
在你的**有线主力游戏 PC** 上用管理员身份打开 PowerShell，为常玩网游主程序打上 `DSCP 46`（CAKE `diffserv4` 会自动把 `DSCP 46` 放进最高优先级 **Voice** 独立快车道，后台网易云、直播、下载全部让路）：
```powershell
# 示例：为指定游戏程序开启 DSCP 46（将路径替换为你的游戏 exe 文件名即可）
New-NetQosPolicy -Name "Game-Priority-EF" -AppPathNameMatchCondition "VALORANT-Win64-Shipping.exe" -IPProtocolMatchCondition Both -DSCPAction 46 -NetworkProfile All
# 查看已建规则：Get-NetQosPolicy
# 删除规则：Remove-NetQosPolicy -Name "Game-Priority-EF" -Confirm:$false
```
> **硬件加速与 QoS 取舍提醒**：
> - 开启 QoSmate/CAKE 后，受限流管理的 WAN 流量会经 CPU 的 CAKE 队列处理（在 MT7987A 四核上 300–500 Mbps 仅占约 20–35% CPU，完全游刃有余）；若日后想临时追求极端测速峰值，在 LuCI 关闭 QoSmate 即可瞬间恢复 100% MTK PPE 硬件满速卸载。

### 5. 开启 Bandix eBPF 实时流量监控
进入 LuCI：**网络 → Bandix**，勾选启用即可实时查看有线游戏 PC、办公本、手机与各智能家电的实时上下行吞吐与连接分布。

### 6. 配置电脑零安装远程开关机（Lucky + WoL + `net rpc shutdown`）
你的主力游戏 PC **网线直连 H5000M**，无需在电脑上安装向日葵/ToDesk 或任何第三方后台软件，只需一次配置即可在手机/小爱同学/微信里一键远程开、关机：

1. **游戏 PC 开启硬件唤醒（仅需一次，零软件）**：
   - **主板 BIOS**：开启 `Wake on LAN` / `Resume by PCI-E Device`（不同主板名称略有差异），并**关闭 `ErP Ready`**（避免关机后网卡断电）。
   - **Windows 设备管理器 → 有线网卡属性**：电源管理勾选「允许此设备唤醒计算机」+「只允许幻数据包唤醒」；高级选项开启 `Wake on Magic Packet`（魔包唤醒）。
2. **游戏 PC 开启 Windows 原生远程关机权限（1 条管理员 PowerShell 命令，零第三方软件）**：
   ```powershell
   # 允许局域网管理员账号通过原生 SMB/RPC 执行安全关机（并启用 RemoteRegistry 服务）
   New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name "LocalAccountTokenFilterPolicy" -PropertyType DWord -Value 1 -Force
   Set-Service -Name RemoteRegistry -StartupType Automatic
   Start-Service -Name RemoteRegistry
   Enable-NetFirewallRule -DisplayGroup "File and Printer Sharing" -ErrorAction SilentlyContinue
   ```
   > 在路由器 **网络 → DHCP/DNS → 静态地址分配** 里给游戏 PC 绑定固定局域网 IP（例如 `192.168.10.50`）。
3. **路由器 SSH 快速验证远程关机是否生效**：
   ```sh
   net rpc shutdown -I 192.168.10.50 -U "你的Windows用户名%你的Windows密码" -f -t 5
   ```
4. **在 Lucky 里一键绑定手机 / 米家 / 小爱同学 / 外网开关机**：
   - 进入 LuCI：**服务 → Lucky** → 打开 Lucky 后台（默认端口 `16601`）→ **网络唤醒** → 添加你的游戏 PC（填 MAC 地址和广播地址 `192.168.10.255`）。
   - 在同一设备的 **远程关机 / 自定义命令** 栏填入上面的 `net rpc shutdown -I 192.168.10.50 -U "用户名%密码" -f -t 5`。
   - **外网也能随时开关（不需要公网 IPv4！）**：在 Lucky 网络唤醒中免费绑定 **巴法云（Bemfa）** 密钥与主题 → 把巴法云接入 **米家 / 小爱同学 / 微信巴法小程序 / 天猫精灵 / iOS 快捷指令**，无论在家躺床上还是出门在外，喊一声「小爱同学，打开/关闭电脑」或点手机桌面开关，即可直接开/关游戏主机！
