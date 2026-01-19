#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'  # 新增 Cyan 颜色
NC='\033[0m'

# 打印函数
info() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 全局 SSH 参数：
# StrictHostKeyChecking=no: 自动接受指纹，不询问 yes/no
# UserKnownHostsFile=/dev/null: 不记录 host 到文件，避免指纹变更报错
# LogLevel=ERROR: 减少不必要的 SSH 警告输出
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

# 1. 环境检查
check_local_nexttrace() {
    if ! command -v nexttrace &> /dev/null; then
        warn "未检测到本地 nexttrace，正在尝试安装..."
        curl -sL nxtrace.org/nt | bash
        if [ $? -ne 0 ]; then
            error "本地 nexttrace 安装失败。"
            exit 1
        fi
        success "本地 nexttrace 安装成功。"
    fi
}

# 2. IP 获取
get_ips() {
    SERVER_IP=$1
    if [ -z "$SERVER_IP" ]; then
        read -p "请输入服务器 IP: " SERVER_IP
    fi
    if [[ -z "$SERVER_IP" ]]; then
        error "服务器 IP 不能为空"; exit 1
    fi
    
    info "正在检测本地公网 IP..."
    LOCAL_IP=$(curl -s -4 https://api64.ipify.org)
    if [ -z "$LOCAL_IP" ]; then
        read -p "无法检测本地IP，请输入: " LOCAL_IP
    fi
    success "目标: $SERVER_IP | 本地: $LOCAL_IP"
}

# 3. SSH 连接预处理 (核心修改部分)
setup_ssh_auth() {
    info "正在检测 SSH 连接状态..."

    # 尝试使用 BatchMode (不许交互) 进行连接测试
    # 如果成功，说明已经免密；如果失败，说明需要密码或 Key 不存在
    if ssh $SSH_OPTS -o BatchMode=yes -o ConnectTimeout=5 root@$SERVER_IP "exit" &>/dev/null; then
        success "SSH 免密连接测试通过，无需额外配置。"
        return 0
    fi

    warn "无法免密登录，准备配置 SSH Key 以避免重复输入密码。"

    # 3.1 检查本地是否已有公钥，没有则生成
    if [ ! -f ~/.ssh/id_rsa.pub ] && [ ! -f ~/.ssh/id_ed25519.pub ]; then
        info "本地未发现 SSH 公钥，正在自动生成..."
        # -f 指定路径，-N "" 表示空密码，-q 静默模式
        echo -e 'y\n' | ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa -q >/dev/null 2>&1
        success "SSH 公钥已生成。"
    fi

    # 3.2 复制公钥到服务器
    info "正在将公钥复制到服务器..."
    echo -e "${YELLOW}>>> 请在下方输入一次服务器 root 密码 (输入后回车) <<<${NC}"
    
    # 使用 ssh-copy-id 传输 Key，同样带上忽略指纹检查的参数
    ssh-copy-id $SSH_OPTS root@$SERVER_IP

    # 3.3 再次验证
    if ssh $SSH_OPTS -o BatchMode=yes -o ConnectTimeout=5 root@$SERVER_IP "exit" &>/dev/null; then
        success "SSH Key 配置成功！后续操作无需密码。"
    else
        error "SSH Key 配置失败或密码错误。后续操作可能仍需手动输入密码。"
    fi
}

# 4. 执行回程测试
run_return_trace() {
    echo -e "\n${CYAN}========== [回程测试 (服务器 -> 本地)] ==========${NC}"
    echo "1) 服务器 -> 本地 IP ($LOCAL_IP)"
    echo "2) 服务器 -> 运营商 (Fast-Trace)"
    read -p "选择 (默认 1): " choice
    choice=${choice:-1}

    # 远程安装检测命令
    REMOTE_CMD="if ! command -v nexttrace >/dev/null 2>&1; then echo 'Install NextTrace...'; curl -sL nxtrace.org/nt | bash; fi"

    if [ "$choice" == "1" ]; then
        # 注意：这里使用了 $SSH_OPTS 和 -t
        ssh -t $SSH_OPTS root@$SERVER_IP "$REMOTE_CMD && nexttrace $LOCAL_IP"
    else
        ssh -t $SSH_OPTS root@$SERVER_IP "$REMOTE_CMD && nexttrace --fast-trace"
    fi
}

# 5. 去程测试
run_go_trace() {
    echo -e "\n${CYAN}========== [去程测试 (本地 -> 服务器)] ==========${NC}"
    # 尝试 sudo
    CMD="nexttrace $SERVER_IP"
    if command -v sudo &> /dev/null; then CMD="sudo $CMD"; fi
    $CMD
}

main() {
    check_local_nexttrace
    get_ips "$1"
    setup_ssh_auth  # 新增的 SSH 配置步骤
    run_return_trace
    run_go_trace
    success "测试完成！"
}

main "$@"