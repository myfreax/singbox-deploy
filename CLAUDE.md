# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 项目概述

这是一个 sing-box 代理服务器部署和管理工具集，专注于简化代理服务器的配置和部署流程。

### 核心功能

- **一键部署**：自动安装 sing-box、申请 SSL 证书、配置防火墙
- **多协议支持**：Hysteria2、TUIC v5、Shadowsocks 2022
- **智能路由**：客户端自动分流中国大陆流量
- **网络测试**：集成的路由链路追踪工具

## 常用命令

### 部署命令

```bash
# 交互式部署（会提示输入域名和邮箱）
sudo bash setup.sh

# 非交互式部署（只传域名）
sudo bash setup.sh your-domain.com

# 非交互式部署（域名 + 邮箱）
sudo bash setup.sh your-domain.com your-email@example.com

# 查看已有分享链接
sudo bash setup.sh --show-links
sudo bash setup.sh -s

# 查看帮助信息
bash setup.sh --help
bash setup.sh -h
```

### 测试命令

```bash
# 网络链路追踪测试
bash trace.sh <服务器IP>
```

## 架构说明

### setup.sh 部署流程

```
1. 参数验证与预读配置
   ├─ --help：显示帮助
   ├─ --show-links：查看分享链接
   └─ 正常部署流程

2. 安装基础工具
   └─ apt 安装：iptables-persistent, curl, uuid-runtime, openssl, jq, dnsutils

3. SSL 证书管理（使用 acme.sh）
   ├─ 检查 acme.sh 是否已安装
   ├─ 使用 Let's Encrypt 申请证书
   └─ 支持 ECC 和 RSA 证书自动检测
   └─ 证书路径：~/.acme.sh/[域名]/ 或 ~/.acme.sh/[域名]_ecc/

4. 安装 sing-box
   └─ 使用官方安装脚本：https://sing-box.app/install.sh

5. 内核参数优化
   ├─ BBR 拥塞控制
   └─ 调整 TCP 缓冲区大小

6. 防火墙配置
   ├─ 开放必要端口：80, 443, 1823, 1573
   ├─ 配置端口跳跃：2026-3000 → 1823
   └─ 持久化到 /etc/iptables/rules.v4

7. 生成配置文件
   ├─ 服务器配置：/etc/sing-box/config.json
   └─ 客户端配置：client.json

8. 启动服务
   └─ systemctl enable/start sing-box

9. 生成分享链接
   └─ 输出 Hysteria2、TUIC、SS2022 的分享链接
```

### 协议配置

| 协议 | 端口 | 特性 |
|------|------|------|
| Hysteria2 | 1823 | Salamander 混淆、端口跳跃(2026-3000)、TLS |
| TUIC v5 | 443 | BBR 拥塞控制、TLS、共享密码 |
| Shadowsocks 2022 | 1573 | 2022-blake3-aes-128-gcm、TCP only |

### 文件结构

```
singbox/
├── setup.sh          # 主部署脚本
├── trace.sh          # 网络追踪脚本
├── CLAUDE.md        # AI 指导文件（本文件）
└── .agent/rules/     # AI 交互规则配置
```

### 关键配置位置

- **服务器配置**：`/etc/sing-box/config.json`
- **SSL 证书**：`~/.acme.sh/[域名]/` (RSA) 或 `~/.acme.sh/[域名]_ecc/` (ECC)
- **防火墙规则**：`/etc/iptables/rules.v4`
- **客户端配置**：`client.json`（生成在当前目录）
- **服务单元**：`/lib/systemd/system/sing-box.service`

## 技术栈

- **脚本语言**：Bash (POSIX 兼容)
- **SSL 证书**：acme.sh + Let's Encrypt
- **代理平台**：sing-box (通过官方安装脚本)
- **防火墙**：iptables + iptables-persistent
- **网络测试**：nexttrace
- **依赖工具**：jq（JSON 处理）、openssl（加密）、curl（HTTP）

## 客户端路由策略

生成的 `client.json` 包含智能分流规则：

1. **私有 IP** → 直连
2. **中国大陆 IP/域名** → 直连（通过 geosite-cn、geoip-cn）
3. **CDN 域名**（cdnjs、npm mirror 等）→ 直连
4. **Google 服务** → Hysteria2
5. **其他流量** → Hysteria2

### DNS 配置

- **加密 DNS**：Google DNS over TLS (8.8.8.8:853) 通过代理
- **本地 DNS**：阿里 DNS (223.5.5.5) 直连
- **DNS 分流**：中国大陆域名使用本地 DNS

## 开发指南

### 修改部署脚本

主要脚本逻辑在 `setup.sh`，关键函数：
- 参数验证（第 13-51 行）
- acme.sh 证书管理（第 140-199 行）
- sing-box 配置生成（第 201-279 行）
- 分享链接生成（第 284-329 行）

### 添加新协议

在 `setup.sh` 的配置生成部分添加新的 inbound 配置，需同步更新：
1. 服务器配置 `/etc/sing-box/config.json`
2. 客户端配置模板
3. 分享链接生成函数

### 测试部署

在本地测试前确保：
1. 具有 root 权限
2. 域名已解析到服务器 IP
3. 80 和 443 端口未被占用
4. 系统为 Ubuntu/Debian（使用 apt）

## 交互规范

根据 `.agent/rules/` 的配置，与用户协作时应遵守：
- **首选语言**：非代码内容使用简体中文
- **代码注释**：使用中文注释说明逻辑
- **变量命名**：代码中使用标准英文命名
- **任务执行**：在执行前列出详细的中文面务清单
