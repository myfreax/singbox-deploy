#!/bin/bash
# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
PLAIN='\033[0m'

# 设置非交互环境变量，防止 dpkg 弹出对话框
export DEBIAN_FRONTEND=noninteractive

# 显示帮助信息（不需要 root 权限）
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    echo -e "${GREEN}sing-box 部署脚本${PLAIN}"
    echo ""
    echo -e "${BLUE}用法:${PLAIN}"
    echo "  sudo bash setup.sh [域名] [邮箱]"
    echo "  sudo bash setup.sh [选项]"
    echo ""
    echo -e "${BLUE}选项:${PLAIN}"
    echo "  -h, --help          显示此帮助信息"
    echo "  -s, --show-links    显示已有的分享链接"
    echo ""
    echo -e "${BLUE}参数:${PLAIN}"
    echo "  域名                要部署的域名 (必填)"
    echo "  邮箱                用于证书续期提醒 (可选)"
    echo ""
    echo -e "${BLUE}示例:${PLAIN}"
    echo "  sudo bash setup.sh                          # 交互式部署"
    echo "  sudo bash setup.sh your-domain.com           # 非交互式，只传域名"
    echo "  sudo bash setup.sh your-domain.com mail@test.com  # 非交互式，传域名和邮箱"
    echo "  sudo bash setup.sh -s                       # 查看分享链接"
    echo "  sudo bash setup.sh --show-links             # 查看分享链接"
    echo ""
    echo -e "${BLUE}支持协议:${PLAIN}"
    echo "  - Hysteria2  (端口 1823, 支持端口跳跃 2026-3000)"
    echo "  - TUIC v5      (端口 443)"
    echo "  - Shadowsocks 2022 (端口 1573)"
    echo ""
    echo -e "${BLUE}文件位置:${PLAIN}"
    echo "  服务器配置: /etc/sing-box/config.json"
    echo "  证书路径:   ~/.acme.sh/[域名]/"
    echo "  防火墙规则: /etc/iptables/rules.v4"
    exit 0
fi

# 检查 root 权限
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}错误：请以 root 权限运行此脚本${PLAIN}"
   exit 1
fi

# 查看分享链接功能
if [[ "$1" == "--show-links" || "$1" == "-s" ]]; then
    CONF_FILE="/etc/sing-box/config.json"
    if [ ! -f "$CONF_FILE" ]; then
        echo -e "${RED}错误：未找到配置文件 $CONF_FILE${PLAIN}"
        echo -e "${YELLOW}请先运行部署脚本: sudo bash setup.sh [域名]${PLAIN}"
        exit 1
    fi

    # 从配置文件读取凭据
    DOMAIN=$(jq -r '.inbounds[] | select(.type=="hysteria2") | .tls.server_name' "$CONF_FILE" 2>/dev/null)
    HY2_PASSWORD=$(jq -r '.inbounds[] | select(.type=="hysteria2") | .users[0].password' "$CONF_FILE" 2>/dev/null)
    HY2_OBFS_PASSWORD=$(jq -r '.inbounds[] | select(.type=="hysteria2") | .obfs.password' "$CONF_FILE" 2>/dev/null)
    UUID=$(jq -r '.inbounds[] | select(.type=="tuic") | .users[0].uuid' "$CONF_FILE" 2>/dev/null)
    SS_PASSWORD=$(jq -r '.inbounds[] | select(.type=="shadowsocks") | .password' "$CONF_FILE" 2>/dev/null)

    if [[ -z "$DOMAIN" || "$DOMAIN" == "null" ]]; then
        echo -e "${RED}错误：无法从配置文件读取域名${PLAIN}"
        exit 1
    fi

    HY2_PORT=1823
    TUIC_PORT=443
    SS_PORT=1573

    # 生成分享链接
    HY2_URL="hy2://$HY2_PASSWORD@$DOMAIN:$HY2_PORT?mport=2026-3000&sni=$DOMAIN&obfs=salamander&obfs-password=$HY2_OBFS_PASSWORD#Hysteria2_FullNet_Optimizd"
    TUIC_URL="tuic://$UUID:$HY2_PASSWORD@$DOMAIN:$TUIC_PORT?sni=$DOMAIN&congestion_control=bbr&version=5#TUIC_FullNet_Optimizd"
    SS_BASE64=$(echo -n "2022-blake3-aes-128-gcm:$SS_PASSWORD" | base64 -w 0)
    SS_URL="ss://$SS_BASE64@$DOMAIN:$SS_PORT#SS_FullNet_Optimizd"

    echo -e "${GREEN}====================================${PLAIN}"
    echo -e "${GREEN}   sing-box 分享链接${PLAIN}"
    echo -e "${GREEN}====================================${PLAIN}"
    echo -e "${BLUE}Hysteria2 链接:${PLAIN}"
    echo -e "${YELLOW}$HY2_URL${PLAIN}\n"
    echo -e "${BLUE}TUIC v5 链接:${PLAIN}"
    echo -e "${YELLOW}$TUIC_URL${PLAIN}\n"
    echo -e "${BLUE}Shadowsocks 2022 链接:${PLAIN}"
    echo -e "${YELLOW}$SS_URL${PLAIN}"
    echo -e "${GREEN}====================================${PLAIN}"
    exit 0
fi

# 交互：获取域名
DOMAIN="${1:-$DOMAIN}"
EMAIL="${2:-$EMAIL}" # 可选，用于证书过期提醒

if [[ -z "$DOMAIN" ]]; then
    read -p "请输入域名 (e.g., your-domain.com): " DOMAIN
fi

if [[ -z "$EMAIL" || "$EMAIL" == "your-email@example.com" ]]; then
    read -p "请输入电子邮箱 (可选，用于证书续期提醒，直接回车跳过): " EMAIL
fi

if [[ -z "$DOMAIN" ]]; then
    echo "错误: 域名不能为空"
    exit 1
fi

# 预读凭证逻辑 (如果存在)
CONF_FILE="/etc/sing-box/config.json"
if [ -f "$CONF_FILE" ]; then
    echo -e "${YELLOW}检测到现有配置，正在预读旧凭据...${PLAIN}"
    UUID=$(jq -r '.inbounds[] | select(.type=="tuic") | .users[0].uuid' "$CONF_FILE" 2>/dev/null)
    HY2_PASSWORD=$(jq -r '.inbounds[] | select(.type=="hysteria2") | .users[0].password' "$CONF_FILE" 2>/dev/null)
    HY2_OBFS_PASSWORD=$(jq -r '.inbounds[] | select(.type=="hysteria2") | .obfs.password' "$CONF_FILE" 2>/dev/null)
    SS_PASSWORD=$(jq -r '.inbounds[] | select(.type=="shadowsocks") | .password' "$CONF_FILE" 2>/dev/null)
fi

# 如果未能从旧配置读取，则生成新的
[ -z "$UUID" ] || [ "$UUID" == "null" ] && UUID=$(uuidgen)
[ -z "$SS_PASSWORD" ] || [ "$SS_PASSWORD" == "null" ] && SS_PASSWORD=$(openssl rand -base64 16)
[ -z "$HY2_PASSWORD" ] || [ "$HY2_PASSWORD" == "null" ] && HY2_PASSWORD=$(openssl rand -base64 16)
[ -z "$HY2_OBFS_PASSWORD" ] || [ "$HY2_OBFS_PASSWORD" == "null" ] && HY2_OBFS_PASSWORD=$(openssl rand -base64 16)

HY2_PORT=1823
TUIC_PORT=443
SS_PORT=1573
PORT_HOPPING_RANGE="2026:3000"

echo -e "${BLUE}--- 2. 安装基础工具 ---${PLAIN}"
apt-get update
# 安装基础工具
apt-get install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" iptables-persistent curl uuid-runtime openssl jq dnsutils

echo -e "${BLUE}--- 3. 安装并配置 acme.sh ---${PLAIN}"

# 检查并安装 acme.sh（电子邮件可选）
if [ ! -f "$HOME/.acme.sh/acme.sh" ]; then
    echo -e "${YELLOW}正在安装 acme.sh...${PLAIN}"
    if [ -n "$EMAIL" ]; then
        curl https://get.acme.sh | sh -s email="$EMAIL"
    else
        curl https://get.acme.sh | sh
    fi
else
    echo -e "${GREEN}acme.sh 已安装${PLAIN}"
fi

# 加载 acme.sh
export PATH="$HOME/.acme.sh:$PATH"
source "$HOME/.acme.sh/acme.sh" 2>/dev/null || true

# acme.sh 证书路径（支持 ECC 和 RSA 证书）
ACME_CERT_DIR_ECC="$HOME/.acme.sh/${DOMAIN}_ecc"
ACME_CERT_DIR_RSA="$HOME/.acme.sh/$DOMAIN"

# 优先使用 ECC 证书（如果存在）
if [ -f "$ACME_CERT_DIR_ECC/fullchain.cer" ]; then
    ACME_CERT_DIR="$ACME_CERT_DIR_ECC"
else
    ACME_CERT_DIR="$ACME_CERT_DIR_RSA"
fi

CERT_PATH="$ACME_CERT_DIR/fullchain.cer"
KEY_PATH="$ACME_CERT_DIR/$DOMAIN.key"

# 检查是否已有证书
if [ -f "$CERT_PATH" ] && [ -f "$KEY_PATH" ]; then
    echo -e "${GREEN}检测到域名 $DOMAIN 的现有证书，跳过申请步骤。${PLAIN}"
else
    echo -e "${YELLOW}正在验证域名解析...${PLAIN}"
    DOMAIN_IP=$(curl -s http://ip-api.com/json/ | jq -r .query)
    RESOLVED_IP=$(dig +short "$DOMAIN" | tail -n1)

    if [ -z "$RESOLVED_IP" ]; then
        echo -e "${RED}错误：无法解析域名 $DOMAIN，请检查 DNS 设置。${PLAIN}"
        exit 1
    fi

    echo -e "${YELLOW}正在申请 SSL 证书...${PLAIN}"

    # 使用 acme.sh 申请证书（指定 Let's Encrypt CA，电子邮件可选）
    if [ -n "$EMAIL" ]; then
        acme.sh --set-default-ca --server letsencrypt --issue -d "$DOMAIN" --webroot /var/www/html --accountemail "$EMAIL" || \
        acme.sh --set-default-ca --server letsencrypt --issue -d "$DOMAIN" --standalone --accountemail "$EMAIL"
    else
        acme.sh --set-default-ca --server letsencrypt --issue -d "$DOMAIN" --webroot /var/www/html || \
        acme.sh --set-default-ca --server letsencrypt --issue -d "$DOMAIN" --standalone
    fi

    if [ ! -f "$CERT_PATH" ]; then
        echo -e "${RED}证书申请失败，请检查域名解析是否是否正确。${PLAIN}"
        exit 1
    fi

    echo -e "${GREEN}证书申请成功！${PLAIN}"
fi

echo -e "${BLUE}--- 4. 安装 sing-box ---${PLAIN}"
if command -v sing-box &> /dev/null; then
    echo -e "${GREEN}sing-box 已安装，正在检查并尝试更新...${PLAIN}"
fi
# 使用多重环境变量确保安装过程中不弹出任何交互提示
export DEBIAN_FRONTEND=noninteractive
export UC_ADMIN=force-confold
export UCF_FORCE_CONFFOLD=1
curl -fsSL https://sing-box.app/install.sh | bash

echo -e "${BLUE}--- 5. 内核参数调优 (BBR) ---${PLAIN}"
if [ ! -f /etc/sysctl.d/99-sing-box.conf ]; then
    cat <<EOF > /etc/sysctl.d/99-sing-box.conf
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
net.core.rmem_max=16777216
net.core.wmem_max=16777216
EOF
    sysctl --system
fi

echo -e "${BLUE}--- 6. 配置防火墙与端口跳跃 ---${PLAIN}"
function add_iptables_rule() {
    local table=$1
    local chain=$2
    shift 2
    iptables -t "$table" -C "$chain" "$@" >/dev/null 2>&1 || iptables -t "$table" -A "$chain" "$@"
}

function add_input_rule() {
    iptables -C INPUT "$@" >/dev/null 2>&1 || iptables -I INPUT "$@"
}

add_input_rule -p tcp --dport 80 -j ACCEPT
add_input_rule -p tcp --dport 443 -j ACCEPT
add_input_rule -p udp --dport 443 -j ACCEPT
add_input_rule -p tcp --dport $HY2_PORT -j ACCEPT
add_input_rule -p udp --dport $HY2_PORT -j ACCEPT
add_input_rule -p tcp --dport $SS_PORT -j ACCEPT
add_input_rule -p udp --dport $SS_PORT -j ACCEPT
add_input_rule -p tcp --dport 2026:3000 -j ACCEPT
add_input_rule -p udp --dport 2026:3000 -j ACCEPT

add_iptables_rule nat PREROUTING -p udp --dport $PORT_HOPPING_RANGE -j REDIRECT --to-ports $HY2_PORT

iptables-save > /etc/iptables/rules.v4
netfilter-persistent save

echo -e "${BLUE}--- 7. 生成 sing-box 配置文件 ---${PLAIN}"
mkdir -p /etc/sing-box/
[ -f "$CONF_FILE" ] && cp "$CONF_FILE" "${CONF_FILE}.bak"

cat <<EOF > /etc/sing-box/config.json
{
  "log": {
    "level": "info"
  },
  "inbounds": [
    {
      "type": "hysteria2",
      "tag": "hysteria2-in",
      "listen": "::",
      "listen_port": $HY2_PORT,
      "obfs": {
        "type": "salamander",
        "password": "$HY2_OBFS_PASSWORD"
      },
      "users": [
        {
          "password": "$HY2_PASSWORD"
        }
      ],
      "ignore_client_bandwidth": true,
      "tls": {
        "enabled": true,
        "server_name": "$DOMAIN",
        "certificate_path": "$CERT_PATH",
        "key_path": "$KEY_PATH"
      }
    },
    {
      "type": "tuic",
      "tag": "tuic-in",
      "listen": "::",
      "listen_port": $TUIC_PORT,
      "users": [
        {
          "uuid": "$UUID",
          "password": "$HY2_PASSWORD"
        }
      ],
      "congestion_control": "bbr",
      "tls": {
        "enabled": true,
        "server_name": "$DOMAIN",
        "certificate_path": "$CERT_PATH",
        "key_path": "$KEY_PATH"
      }
    },
    {
      "type": "shadowsocks",
      "tag": "shadowsocks-in",
      "listen": "::",
      "listen_port": $SS_PORT,
      "network": "tcp",
      "method": "2022-blake3-aes-128-gcm",
      "password": "$SS_PASSWORD"
    }
  ],
  "outbounds": [
    {
      "type": "direct",
      "tag": "direct"
    }
  ]
}
EOF

chown -R root:root "$HOME/.acme.sh/"
chmod -R 755 "$HOME/.acme.sh/"

echo -e "${BLUE}--- 8. 启动 sing-box 服务 ---${PLAIN}"
if [ -f "/lib/systemd/system/sing-box.service" ] || [ -f "/etc/systemd/system/sing-box.service" ]; then
    systemctl enable sing-box
    systemctl restart sing-box
    echo -e "${GREEN}sing-box 服务已启动。${PLAIN}"
else
    echo -e "${YELLOW}警告：未找到 sing-box.service 单元文件。${PLAIN}"
    echo -e "${YELLOW}请检查安装是否完整，或手动创建服务文件。${PLAIN}"
fi

# 生成分享链接与客户端配置逻辑
function gen_links() {
    HY2_URL="hy2://$HY2_PASSWORD@$DOMAIN:$HY2_PORT?mport=2026-3000&sni=$DOMAIN&obfs=salamander&obfs-password=$HY2_OBFS_PASSWORD#Hysteria2_FullNet_Optimizd"
    TUIC_URL="tuic://$UUID:$HY2_PASSWORD@$DOMAIN:$TUIC_PORT?sni=$DOMAIN&congestion_control=bbr&version=5#TUIC_FullNet_Optimizd"
    SS_BASE64=$(echo -n "2022-blake3-aes-128-gcm:$SS_PASSWORD" | base64 -w 0)
    SS_URL="ss://$SS_BASE64@$DOMAIN:$SS_PORT#SS_FullNet_Optimizd"

    echo -e "${GREEN}====================================${PLAIN}"
    echo -e "${GREEN}   sing-box 部署完成！${PLAIN}"
    echo -e "${GREEN}====================================${PLAIN}"
    echo -e "${BLUE}Hysteria2 链接:${PLAIN}"
    echo -e "${YELLOW}$HY2_URL${PLAIN}\n"
    echo -e "${BLUE}TUIC v5 链接:${PLAIN}"
    echo -e "${YELLOW}$TUIC_URL${PLAIN}\n"
    echo -e "${BLUE}Shadowsocks 2022 链接:${PLAIN}"
    echo -e "${YELLOW}$SS_URL${PLAIN}"
    echo -e "${GREEN}====================================${PLAIN}"
    echo -e "服务器配置文件路径: /etc/sing-box/config.json"

    # 内嵌客户端配置模板
    CLIENT_OUTPUT="client.json"
    echo -e "${BLUE}正在生成 PC 客户端配置 ($CLIENT_OUTPUT)...${PLAIN}"

    cat <<EOF | jq --arg domain "$DOMAIN" \
           --arg uuid "$UUID" \
           --arg hy2_pass "$HY2_PASSWORD" \
           --arg hy2_obfs_pass "$HY2_OBFS_PASSWORD" \
           --arg ss_pass "$SS_PASSWORD" \
           '(.outbounds[] | select(.tag=="hysteria2-out") | .server) |= $domain |
            (.outbounds[] | select(.tag=="hysteria2-out") | .tls.server_name) |= $domain |
            (.outbounds[] | select(.tag=="hysteria2-out") | .password) |= $hy2_pass |
            (.outbounds[] | select(.tag=="hysteria2-out") | .obfs) |= {"type": "salamander", "password": $hy2_obfs_pass} |
            (.outbounds[] | select(.tag=="tuic-out") | .server) |= $domain |
            (.outbounds[] | select(.tag=="tuic-out") | .tls.server_name) |= $domain |
            (.outbounds[] | select(.tag=="tuic-out") | .uuid) |= $uuid |
            (.outbounds[] | select(.tag=="tuic-out") | .password) |= $hy2_pass' > "$CLIENT_OUTPUT"
{
  "experimental": {
    "cache_file": {
      "enabled": true,
      "path": "cache.db"
    }
  },
  "log": {
    "level": "info"
  },
  "dns": {
    "servers": [
      {
        "tag": "google-dns",
        "type": "tls",
        "server": "8.8.8.8",
        "server_port": 853,
        "detour": "hysteria2-out"
      },
      {
        "tag": "local-dns",
        "type": "https",
        "server": "223.5.5.5",
        "server_port": 443
      },
      {
        "tag": "local-dns-resolver",
        "type": "udp",
        "server": "223.5.5.5",
        "server_port": 53
      }
    ],
    "rules": [
      {
        "domain": [
          "8.8.8.8",
          "dns.google"
        ],
        "server": "local-dns-resolver"
      },
      {
        "domain_suffix": [
          "hf-mirror.com",
          "npmmirror.com"
        ],
        "server": "local-dns"
      },
      {
        "rule_set": "geosite-cn",
        "server": "local-dns"
      }
    ],
    "final": "google-dns"
  },
  "inbounds": [
    {
      "type": "tun",
      "tag": "tun-in",
      "address": [
        "172.19.0.1/30"
      ],
      "mtu": 1300,
      "auto_route": true,
      "strict_route": true,
      "sniff": true,
      "sniff_override_destination": true
    }
  ],
  "outbounds": [
    {
      "type": "hysteria2",
      "tag": "hysteria2-out",
      "server": "fq.yourdomain.com",
      "server_ports": [
        "2026:3000"
      ],
      "up_mbps": 40,
      "down_mbps": 90,
      "password": "bNNjZA2qlqkPUHBkqtS6xA==",
      "tls": {
        "enabled": true,
        "server_name": "fq.yourdomain.com"
      },
      "connect_timeout": "5s",
      "tcp_fast_open": true
    },
    {
      "type": "tuic",
      "tag": "tuic-out",
      "server": "fq.yourdomain.com",
      "server_port": 443,
      "uuid": "28700ef2-a110-4875-96e5-b8ad53e4de88",
      "password": "bNNjZA2qlqkPUHBkqtS6xA==",
      "congestion_control": "bbr",
      "tls": {
        "enabled": true,
        "server_name": "fq.yourdomain.com"
      }
    },
    {
      "type": "direct",
      "tag": "direct"
    }
  ],
  "route": {
    "auto_detect_interface": true,
    "default_domain_resolver": "local-dns",
    "rules": [
      {
        "protocol": "dns",
        "action": "hijack-dns"
      },
      {
        "port": 53,
        "action": "hijack-dns"
      },
      {
        "ip_is_private": true,
        "outbound": "direct"
      },
      {
        "domain_suffix": [
          "npmmirror.com",
          "fastcomments.com",
          "howtogeek.com",
          "cloudflare.com",
          "api.aws",
          "aws.dev",
          "amazon.com",
          "openresty.org",
          "golang.org",
          "cdn.jsdelivr.net",
          "cdnjs.com",
          "googiehost.com",
          "hf-mirror.com",
          "cas-bridge.xethub.hf.co"
        ],
        "outbound": "direct"
      },
      {
        "domain_suffix": [
          "gvt2.com",
          "google.com",
          "googleapis.com",
          "gstatic.com",
          "googlevideo.com"
        ],
        "outbound": "hysteria2-out"
      },
      {
        "rule_set": [
          "geosite-cn",
          "geoip-cn"
        ],
        "outbound": "direct"
      },
      {
        "outbound": "hysteria2-out"
      }
    ],
    "rule_set": [
      {
        "tag": "geosite-cn",
        "type": "remote",
        "format": "binary",
        "url": "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-cn.srs",
        "download_detour": "hysteria2-out"
      },
      {
        "tag": "geoip-cn",
        "type": "remote",
        "format": "binary",
        "url": "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-cn.srs",
        "download_detour": "hysteria2-out"
      }
    ]
  }
}
EOF
    echo -e "${GREEN}客户端配置生成完成, 运行命令 cat $CLIENT_OUTPUT${PLAIN}"
}

gen_links
