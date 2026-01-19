# sing-box 代理服务器一键部署工具

一个轻量级、自动化的 sing-box 代理服务器部署，支持 Hysteria2、TUIC v5 和
Shadowsocks 2022 三种现代代理协议。

## 特性

- ✅ **一键部署**：自动安装、配置、启动 sing-box
- ✅ **多协议支持**：Hysteria2、TUIC v5、Shadowsocks 2022
- ✅ **SSL 证书**：使用 acme.sh + Let's Encrypt 自动申请
- ✅ **端口跳跃**：Hysteria2 支持 2026-3000 端口范围
- ✅ **智能路由**：客户端自动分流中国大陆流量
- ✅ **内核优化**：BBR 拥塞控制自动配置
- ✅ **轻量级**：使用 acme.sh 替代 certbot，无 Python 依赖
- ✅ **分享链接**：一键生成所有协议的分享链接

## 快速开始

### 前置要求

- Ubuntu/Debian 系统（使用 apt 包管理器）
- Root 权限
- 域名已解析到服务器 IP
- 80 和 443 端口可用

### 部署命令

```bash
# 克隆或下载脚本
curl -O https://raw.githubusercontent.com/myfreax/singbox-deploy/main/setup.sh

# 交互式部署（会提示输入域名和邮箱）
sudo bash setup.sh

# 非交互式部署（只传域名，邮箱可选）
sudo bash setup.sh your-domain.com
sudo bash setup.sh your-domain.com your-email@example.com
```

### 其他命令

```bash
# 查看已有分享链接
sudo bash setup.sh --show-links
sudo bash setup.sh -s

# 查看帮助信息
bash setup.sh --help
bash setup.sh -h

# 网络链路测试
bash trace.sh <服务器IP>
```

## 支持的协议

### Hysteria2

- **端口**: 1823
- **特性**:
  - Salamander 混淆
  - 端口跳跃（2026-3000）
  - TLS 加密
  - 忽略客户端带宽限制

### TUIC v5

- **端口**: 443
- **特性**:
  - BBR 拥塞控制
  - TLS 加密
  - 与 Hysteria2 共享密码

### Shadowsocks 2022

- **端口**: 1573
- **特性**:
  - 方法：2022-blake3-aes-128-gcm
  - 仅支持 TCP

## 配置文件位置

| 文件            | 路径                        | 说明                               |
| --------------- | --------------------------- | ---------------------------------- |
| 服务器配置      | `/etc/sing-box/config.json` | sing-box 主配置文件                |
| SSL 证书（RSA） | `~/.acme.sh/[域名]/`        | Let's Encrypt RSA 证书             |
| SSL 证书（ECC） | `~/.acme.sh/[域名]_ecc/`    | Let's Encrypt ECC 证书（优先使用） |
| 防火墙规则      | `/etc/iptables/rules.v4`    | iptables 持久化规则                |
| 客户端配置      | `client.json`               | 导入到 sing-box PC 客户端          |

## 客户端配置

部署完成后，当前目录会生成 `client.json` 文件，可直接导入 sing-box PC 客户端。

### 智能路由策略

1. **私有 IP** → 直连
2. **中国大陆 IP/域名** → 直连（通过 geosite-cn、geoip-cn）
3. **CDN 域名**（cdnjs、npm mirror 等）→ 直连
4. **Google 服务** → Hysteria2
5. **其他流量** → Hysteria2

### DNS 配置

- **加密 DNS**: Google DNS over TLS (8.8.8.8:853) 通过代理
- **本地 DNS**: 阿里 DNS (223.5.5.5) 直连
- **DNS 分流**: 中国大陆域名使用本地 DNS

## 网络测试工具

`trace.sh` 用于测试服务器到客户端的路由质量。

```bash
# 交互式测试（会提示输入服务器 IP）
bash trace.sh

# 直接指定服务器 IP
bash trace.sh 1.2.3.4
```

**测试内容**:

- 回程测试：服务器 → 本地 IP（或 Fast-Trace）
- 去程测试：本地 → 服务器
- 自动安装 nexttrace（本地和服务器端）

## 技术栈

- **脚本语言**: Bash (POSIX 兼容)
- **SSL 证书**: acme.sh + Let's Encrypt
- **代理平台**: sing-box
- **防火墙**: iptables + iptables-persistent
- **网络测试**: nexttrace
- **依赖工具**: jq、openssl、curl

## 常见问题

### 证书申请失败

**原因**: 域名未解析到服务器 IP 或 80/443 端口被占用

**解决方法**:

```bash
# 检查域名解析
dig +short your-domain.com

# 检查端口占用
netstat -tuln | grep -E ':(80|443) '

# 停止占用端口的服务
sudo systemctl stop nginx
sudo systemctl stop apache2
```

### 服务启动失败

**原因**: 配置文件错误或证书路径不正确

**解决方法**:

```bash
# 查看服务状态
sudo systemctl status sing-box

# 查看服务日志
sudo journalctl -u sing-box -f

# 检查配置文件语法
sudo sing-box check -c /etc/sing-box/config.json
```

### 防火墙规则未生效

**解决方法**:

```bash
# 检查当前规则
sudo iptables -L INPUT -n

# 手动保存规则
sudo netfilter-persistent save

# 重启服务
sudo systemctl restart netfilter-persistent
```

## 许可证

本项目采用 MIT 许可证，可自由使用和修改。

## 贡献

欢迎提交 Issue 和 Pull Request！

## 相关链接

- [sing-box 官方文档](https://sing-box.sagernet.org)
- [acme.sh 文档](https://github.com/acmesh-official/acme.sh)
- [Let's Encrypt](https://letsencrypt.org/)
- [nexttrace](https://github.com/xgadget-lab/nexttrace)

## 部署示例

```bash
$ sudo bash setup.sh your-domain.com

--- 2. 安装基础工具 ---
Get:1 http://security.ubuntu.com/ubuntu noble-security InRelease
...
Reading package lists...
0 upgraded, 3 newly installed, 1 to remove and 41 not upgraded.

--- 3. 安装并配置 acme.sh ---
[Mon Jan 19 11:33:56 UTC 2026] Install success!

--- 4. 安装 sing-box ---
Downloading https://github.com/SagerNet/sing-box/releases/download/...
Setting up sing-box (1.12.17) ...

--- 5. 内核参数调优 (BBR) ---
* Applying /etc/sysctl.d/99-sing-box.conf ...

--- 6. 配置防火墙与端口跳跃 ---
iptables-save > /etc/iptables/rules.v4

--- 7. 生成 sing-box 配置文件 ---

--- 8. 启动 sing-box 服务 ---
sing-box 服务已启动。

====================================
   sing-box 部署完成！
====================================

Hysteria2 链接:
hy2://xxx@your-domain.com:1823?mport=2026-3000&...

TUIC v5 链接:
tuic://xxx@your-domain.com:443?sni=your-domain.com&...

Shadowsocks 2022 链接:
ss://xxx@your-domain.com:1573#...

====================================
```
