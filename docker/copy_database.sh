#!/bin/bash

# RAGFlow 数据库复制脚本
# 用于将生产环境的数据库复制到测试环境
# 
# 使用方法:
#   ./copy_database.sh [选项]
#
# 选项:
#   --prod-host IP         生产环境IP地址 (默认: 192.168.1.168)
#   --test-host IP         测试环境IP地址 (默认: 192.168.2.168)
#   --prod-port PORT       生产环境MySQL端口 (默认: 3306)
#   --test-port PORT       测试环境MySQL端口 (默认: 3306)
#   --db-name NAME         数据库名称 (默认: rag_flow)
#   --mysql-user USER      MySQL用户名 (默认: root)
#   --mysql-password PASS  MySQL密码 (默认: infini_rag_flow)
#   --backup-dir DIR       备份文件保存目录 (默认: ./db_backup)
#   --skip-export          跳过导出步骤（使用已有备份文件）
#   --skip-import          跳过导入步骤（只导出）
#   --help                 显示帮助信息

set -e

# 默认配置
PROD_HOST="192.168.2.168"
TEST_HOST="192.168.2.168"
PROD_PORT="3306"
TEST_PORT="3306"
DB_NAME="rag_flow"
MYSQL_USER="root"
MYSQL_PASSWORD="infini_rag_flow"
BACKUP_DIR="./db_backup"
SKIP_EXPORT=false
SKIP_IMPORT=false

# Docker配置
USE_DOCKER=true
PROD_MYSQL_CONTAINER="docker-mysql-1"
TEST_MYSQL_CONTAINER="docker-mysql-1"

# SSH 连接配置（如果 MySQL 不允许远程连接）
USE_SSH_TUNNEL=false
PROD_SSH_USER="zeroerr-ai71"
PROD_SSH_PASSWORD="123456"
TEST_SSH_USER="zeroerr-ai71"
TEST_SSH_PASSWORD="123456"
PROD_SSH_PORT="22"
TEST_SSH_PORT="22"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 打印带颜色的消息
print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 显示帮助信息
show_help() {
    cat << EOF
RAGFlow 数据库复制脚本

使用方法:
  $0 [选项]

选项:
  --prod-host IP         生产环境IP地址 (默认: 192.168.1.168)
  --test-host IP         测试环境IP地址 (默认: 192.168.2.168)
  --prod-port PORT       生产环境MySQL端口 (默认: 3306)
  --test-port PORT       测试环境MySQL端口 (默认: 3306)
  --db-name NAME         数据库名称 (默认: rag_flow)
  --mysql-user USER      MySQL用户名 (默认: root)
  --mysql-password PASS  MySQL密码 (默认: infini_rag_flow)
  --backup-dir DIR       备份文件保存目录 (默认: ./db_backup)
  --skip-export          跳过导出步骤（使用已有备份文件）
  --skip-import          跳过导入步骤（只导出）
  --use-ssh              使用SSH隧道连接（需要服务器SSH密码）
  --prod-ssh-user USER   生产环境SSH用户名
  --prod-ssh-pass PASS   生产环境SSH密码
  --test-ssh-user USER   测试环境SSH用户名
  --test-ssh-pass PASS   测试环境SSH密码
  --help                 显示帮助信息

示例:
  # 使用默认配置
  $0

  # 指定自定义密码和端口
  $0 --mysql-password "your_password" --prod-port 5455 --test-port 5455

  # 只导出数据库（不导入）
  $0 --skip-import

  # 只导入数据库（使用已有备份）
  $0 --skip-export

注意事项:
  1. 确保生产环境和测试环境的MySQL服务正在运行
  2. 确保有足够的网络权限访问两个服务器
  3. 导入前会备份测试环境的现有数据库
  4. 导入操作会清空测试环境的数据库，请谨慎操作
EOF
}

# 解析命令行参数
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --prod-host)
                PROD_HOST="$2"
                shift 2
                ;;
            --test-host)
                TEST_HOST="$2"
                shift 2
                ;;
            --prod-port)
                PROD_PORT="$2"
                shift 2
                ;;
            --test-port)
                TEST_PORT="$2"
                shift 2
                ;;
            --db-name)
                DB_NAME="$2"
                shift 2
                ;;
            --mysql-user)
                MYSQL_USER="$2"
                shift 2
                ;;
            --mysql-password)
                MYSQL_PASSWORD="$2"
                shift 2
                ;;
            --backup-dir)
                BACKUP_DIR="$2"
                shift 2
                ;;
            --skip-export)
                SKIP_EXPORT=true
                shift
                ;;
            --skip-import)
                SKIP_IMPORT=true
                shift
                ;;
            --use-ssh)
                USE_SSH_TUNNEL=true
                shift
                ;;
            --prod-ssh-user)
                PROD_SSH_USER="$2"
                shift 2
                ;;
            --prod-ssh-pass)
                PROD_SSH_PASSWORD="$2"
                shift 2
                ;;
            --test-ssh-user)
                TEST_SSH_USER="$2"
                shift 2
                ;;
            --test-ssh-pass)
                TEST_SSH_PASSWORD="$2"
                shift 2
                ;;
            --help)
                show_help
                exit 0
                ;;
            *)
                print_error "未知参数: $1"
                show_help
                exit 1
                ;;
        esac
    done
}

# 检查命令是否存在
check_command() {
    if ! command -v "$1" &> /dev/null; then
        print_error "$1 命令未找到，请先安装"
        exit 1
    fi
}

# 通过SSH执行命令（支持sudo）
ssh_exec() {
    local ssh_host=$1
    local ssh_user=$2
    local ssh_pass=$3
    local cmd=$4
    local use_sudo=${5:-false}
    
    # 检查是否安装了sshpass
    if ! command -v sshpass &> /dev/null; then
        print_error "需要安装 sshpass 来使用SSH密码认证"
        print_warn "安装方法: sudo apt-get install sshpass"
        return 1
    fi
    
    if [ "$use_sudo" = true ]; then
        # 使用sudo执行命令
        sshpass -p "$ssh_pass" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            "${ssh_user}@${ssh_host}" "echo '$ssh_pass' | sudo -S $cmd" 2>/dev/null
    else
        sshpass -p "$ssh_pass" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            "${ssh_user}@${ssh_host}" "$cmd" 2>/dev/null
    fi
}

# 通过SSH执行MySQL命令（支持Docker）
ssh_mysql_exec() {
    local ssh_host=$1
    local ssh_user=$2
    local ssh_pass=$3
    local mysql_cmd=$4
    local container_name=${5:-"docker-mysql-1"}
    local use_docker=${6:-true}
    
    if [ "$use_docker" = true ]; then
        # 通过Docker执行MySQL命令
        local docker_cmd="docker exec $container_name $mysql_cmd"
        ssh_exec "$ssh_host" "$ssh_user" "$ssh_pass" "$docker_cmd" true
    else
        # 直接执行MySQL命令
        ssh_exec "$ssh_host" "$ssh_user" "$ssh_pass" "$mysql_cmd" false
    fi
}

# 测试MySQL连接（支持SSH）
test_mysql_connection() {
    local host=$1
    local port=$2
    local user=$3
    local password=$4
    local db=$5
    local ssh_user=$6
    local ssh_pass=$7
    local use_ssh=${8:-false}
    
    print_info "测试连接到 $host:$port ..."
    
    if [ "$use_ssh" = true ] && [ -n "$ssh_user" ] && [ -n "$ssh_pass" ]; then
        # 通过SSH连接
        print_info "使用SSH连接: ${ssh_user}@${host}"
        local container_name="docker-mysql-1"
        local test_cmd="mysql -h localhost -P $port -u $user -p'$password' -e 'USE $db; SELECT 1;' 2>/dev/null"
        if ssh_mysql_exec "$host" "$ssh_user" "$ssh_pass" "$test_cmd" "$container_name" true > /dev/null 2>&1; then
            print_info "连接成功（通过SSH+Docker）"
            return 0
        else
            print_error "无法通过SSH连接到 $host 的MySQL服务器"
            return 1
        fi
    else
        # 直接连接
        if mysql -h "$host" -P "$port" -u "$user" -p"$password" -e "USE $db;" 2>/dev/null; then
            print_info "连接成功"
            return 0
        else
            print_error "无法连接到 $host:$port 的MySQL服务器"
            print_warn "请检查:"
            print_warn "  1. MySQL服务是否运行"
            print_warn "  2. 网络连接是否正常"
            print_warn "  3. 用户名和密码是否正确"
            print_warn "  4. 防火墙是否允许连接"
            print_warn ""
            print_warn "如果MySQL不允许远程连接，请使用 --use-ssh 参数"
            return 1
        fi
    fi
}

# 导出数据库（支持SSH）
export_database() {
    local backup_file="$BACKUP_DIR/${DB_NAME}_$(date +%Y%m%d_%H%M%S).sql"
    
    print_info "开始导出生产环境数据库..."
    print_info "源: $PROD_HOST:$PROD_PORT/$DB_NAME"
    print_info "备份文件: $backup_file"
    
    # 创建备份目录
    mkdir -p "$BACKUP_DIR"
    
    # 如果使用SSH，通过SSH在远程服务器上执行导出
    if [ "$USE_SSH_TUNNEL" = true ] && [ -n "$PROD_SSH_USER" ] && [ -n "$PROD_SSH_PASSWORD" ]; then
        print_info "使用SSH+Docker方式导出..."
        local remote_backup_file="/tmp/${DB_NAME}_export_$(date +%Y%m%d_%H%M%S).sql"
        
        local dump_cmd="mysqldump -h localhost -P $PROD_PORT -u $MYSQL_USER -p'$MYSQL_PASSWORD' \
            --single-transaction \
            --routines \
            --triggers \
            --events \
            --add-drop-database \
            --databases $DB_NAME > $remote_backup_file 2>/dev/null"
        
        print_info "在生产环境执行导出（容器: $PROD_MYSQL_CONTAINER）..."
        if ssh_mysql_exec "$PROD_HOST" "$PROD_SSH_USER" "$PROD_SSH_PASSWORD" "$dump_cmd" "$PROD_MYSQL_CONTAINER" true > /dev/null 2>&1; then
            print_info "导出完成，正在下载备份文件..."
            # 下载备份文件
            if command -v sshpass &> /dev/null; then
                if sshpass -p "$PROD_SSH_PASSWORD" scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
                    "${PROD_SSH_USER}@${PROD_HOST}:${remote_backup_file}" "$backup_file" 2>/dev/null; then
                    print_info "数据库导出成功: $backup_file"
                    # 清理远程临时文件
                    ssh_exec "$PROD_HOST" "$PROD_SSH_USER" "$PROD_SSH_PASSWORD" "rm -f $remote_backup_file" false > /dev/null 2>&1
                    echo "$backup_file"
                else
                    print_error "下载备份文件失败"
                    exit 1
                fi
            else
                print_error "需要 sshpass 来下载文件，请安装: sudo apt-get install sshpass"
                exit 1
            fi
        else
            print_error "数据库导出失败"
            exit 1
        fi
    else
        # 直接连接方式
        if mysqldump -h "$PROD_HOST" -P "$PROD_PORT" -u "$MYSQL_USER" -p"$MYSQL_PASSWORD" \
            --single-transaction \
            --routines \
            --triggers \
            --events \
            --add-drop-database \
            --databases "$DB_NAME" > "$backup_file" 2>/dev/null; then
            print_info "数据库导出成功: $backup_file"
            echo "$backup_file"
        else
            print_error "数据库导出失败"
            print_warn "如果MySQL不允许远程连接，请使用 --use-ssh 参数"
            exit 1
        fi
    fi
}

# 导入数据库（支持SSH）
import_database() {
    local backup_file=$1
    
    if [ ! -f "$backup_file" ]; then
        print_error "备份文件不存在: $backup_file"
        exit 1
    fi
    
    print_info "开始导入数据库到测试环境..."
    print_info "目标: $TEST_HOST:$TEST_PORT/$DB_NAME"
    print_info "备份文件: $backup_file"
    
    # 如果使用SSH，需要先将文件传输到远程服务器
    if [ "$USE_SSH_TUNNEL" = true ] && [ -n "$TEST_SSH_USER" ] && [ -n "$TEST_SSH_PASSWORD" ]; then
        print_info "使用SSH方式导入..."
        
        # 备份测试环境现有数据库
        local test_backup_file="/tmp/${DB_NAME}_test_backup_$(date +%Y%m%d_%H%M%S).sql"
        print_info "备份测试环境现有数据库..."
        
        local backup_cmd="mysqldump -h localhost -P $TEST_PORT -u $MYSQL_USER -p'$MYSQL_PASSWORD' \
            --single-transaction \
            --routines \
            --triggers \
            --events \
            --add-drop-database \
            --databases $DB_NAME > $test_backup_file 2>/dev/null"
        
        if ssh_mysql_exec "$TEST_HOST" "$TEST_SSH_USER" "$TEST_SSH_PASSWORD" "$backup_cmd" "$TEST_MYSQL_CONTAINER" true > /dev/null 2>&1; then
            print_info "测试环境数据库备份成功"
            # 下载备份文件到本地
            if command -v sshpass &> /dev/null; then
                sshpass -p "$TEST_SSH_PASSWORD" scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
                    "${TEST_SSH_USER}@${TEST_HOST}:${test_backup_file}" \
                    "$BACKUP_DIR/${DB_NAME}_test_backup_$(date +%Y%m%d_%H%M%S).sql" 2>/dev/null || true
            fi
        else
            print_warn "无法备份测试环境现有数据库（可能数据库不存在，继续导入...）"
        fi
        
        # 将备份文件传输到远程服务器
        local remote_backup_file="/tmp/$(basename $backup_file)"
        print_info "传输备份文件到远程服务器..."
        
        if command -v sshpass &> /dev/null; then
            sshpass -p "$TEST_SSH_PASSWORD" scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
                "$backup_file" "${TEST_SSH_USER}@${TEST_HOST}:${remote_backup_file}" 2>/dev/null
        else
            print_error "需要 sshpass 来传输文件，请安装: sudo apt-get install sshpass"
            exit 1
        fi
        
        # 在远程服务器上导入数据库
        print_info "正在导入数据库（容器: $TEST_MYSQL_CONTAINER）..."
        local import_cmd="mysql -h localhost -P $TEST_PORT -u $MYSQL_USER -p'$MYSQL_PASSWORD' < $remote_backup_file 2>/dev/null"
        
        if ssh_mysql_exec "$TEST_HOST" "$TEST_SSH_USER" "$TEST_SSH_PASSWORD" "$import_cmd" "$TEST_MYSQL_CONTAINER" true; then
            print_info "数据库导入成功！"
            # 清理远程临时文件
            ssh_exec "$TEST_HOST" "$TEST_SSH_USER" "$TEST_SSH_PASSWORD" "rm -f $remote_backup_file $test_backup_file" false > /dev/null 2>&1
        else
            print_error "数据库导入失败"
            exit 1
        fi
    else
        # 直接连接方式
        # 备份测试环境现有数据库
        local test_backup_file="$BACKUP_DIR/${DB_NAME}_test_backup_$(date +%Y%m%d_%H%M%S).sql"
        print_info "备份测试环境现有数据库到: $test_backup_file"
        
        if mysqldump -h "$TEST_HOST" -P "$TEST_PORT" -u "$MYSQL_USER" -p"$MYSQL_PASSWORD" \
            --single-transaction \
            --routines \
            --triggers \
            --events \
            --add-drop-database \
            --databases "$DB_NAME" > "$test_backup_file" 2>/dev/null; then
            print_info "测试环境数据库备份成功"
        else
            print_warn "无法备份测试环境现有数据库（可能数据库不存在，继续导入...）"
        fi
        
        # 导入数据库
        print_info "正在导入数据库..."
        if mysql -h "$TEST_HOST" -P "$TEST_PORT" -u "$MYSQL_USER" -p"$MYSQL_PASSWORD" < "$backup_file" 2>/dev/null; then
            print_info "数据库导入成功！"
        else
            print_error "数据库导入失败"
            print_warn "如果测试环境数据库已存在，可以尝试先删除:"
            print_warn "  mysql -h $TEST_HOST -P $TEST_PORT -u $MYSQL_USER -p'$MYSQL_PASSWORD' -e 'DROP DATABASE IF EXISTS $DB_NAME;'"
            exit 1
        fi
    fi
}

# 主函数
main() {
    print_info "========================================="
    print_info "RAGFlow 数据库复制工具"
    print_info "========================================="
    echo ""
    
    # 解析参数
    parse_args "$@"
    
    # 显示配置
    print_info "配置信息:"
    echo "  生产环境: $PROD_HOST:$PROD_PORT"
    echo "  测试环境: $TEST_HOST:$TEST_PORT"
    echo "  数据库名: $DB_NAME"
    echo "  MySQL用户: $MYSQL_USER"
    echo "  备份目录: $BACKUP_DIR"
    echo ""
    
    # 检查必要命令
    check_command mysql
    check_command mysqldump
    
    # 测试连接
    if [ "$SKIP_EXPORT" = false ]; then
        local prod_use_ssh=false
        if [ "$USE_SSH_TUNNEL" = true ] && [ -n "$PROD_SSH_USER" ] && [ -n "$PROD_SSH_PASSWORD" ]; then
            prod_use_ssh=true
        fi
        if ! test_mysql_connection "$PROD_HOST" "$PROD_PORT" "$MYSQL_USER" "$MYSQL_PASSWORD" "$DB_NAME" "$PROD_SSH_USER" "$PROD_SSH_PASSWORD" "$prod_use_ssh"; then
            # 如果直接连接失败，尝试使用SSH（如果已配置）
            if [ "$prod_use_ssh" = false ] && [ -n "$PROD_SSH_USER" ] && [ -n "$PROD_SSH_PASSWORD" ]; then
                print_info "尝试使用SSH连接生产环境..."
                USE_SSH_TUNNEL=true
                prod_use_ssh=true
                if test_mysql_connection "$PROD_HOST" "$PROD_PORT" "$MYSQL_USER" "$MYSQL_PASSWORD" "$DB_NAME" "$PROD_SSH_USER" "$PROD_SSH_PASSWORD" "$prod_use_ssh"; then
                    print_info "SSH连接成功，将使用SSH方式导出"
                else
                    print_error "无法连接到生产环境，请检查SSH配置"
                    exit 1
                fi
            else
                exit 1
            fi
        fi
    fi
    
    if [ "$SKIP_IMPORT" = false ]; then
        local test_use_ssh=false
        if [ "$USE_SSH_TUNNEL" = true ] && [ -n "$TEST_SSH_USER" ] && [ -n "$TEST_SSH_PASSWORD" ]; then
            test_use_ssh=true
        fi
        if ! test_mysql_connection "$TEST_HOST" "$TEST_PORT" "$MYSQL_USER" "$MYSQL_PASSWORD" "$DB_NAME" "$TEST_SSH_USER" "$TEST_SSH_PASSWORD" "$test_use_ssh"; then
            print_warn "测试环境连接失败，但将继续尝试导入..."
            # 如果直接连接失败，尝试使用SSH（如果已配置）
            if [ "$test_use_ssh" = false ] && [ -n "$TEST_SSH_USER" ] && [ -n "$TEST_SSH_PASSWORD" ]; then
                print_info "尝试使用SSH连接测试环境..."
                USE_SSH_TUNNEL=true
                test_use_ssh=true
                if test_mysql_connection "$TEST_HOST" "$TEST_PORT" "$MYSQL_USER" "$MYSQL_PASSWORD" "$DB_NAME" "$TEST_SSH_USER" "$TEST_SSH_PASSWORD" "$test_use_ssh"; then
                    print_info "SSH连接成功，将使用SSH方式导入"
                fi
            fi
        fi
    fi
    
    echo ""
    
    # 导出数据库
    local backup_file=""
    if [ "$SKIP_EXPORT" = false ]; then
        backup_file=$(export_database)
    else
        # 查找最新的备份文件
        backup_file=$(ls -t "$BACKUP_DIR"/*.sql 2>/dev/null | head -n 1)
        if [ -z "$backup_file" ]; then
            print_error "未找到备份文件，请先导出数据库或检查备份目录: $BACKUP_DIR"
            exit 1
        fi
        print_info "使用已有备份文件: $backup_file"
    fi
    
    echo ""
    
    # 导入数据库
    if [ "$SKIP_IMPORT" = false ]; then
        # 确认操作
        print_warn "警告: 此操作将覆盖测试环境的数据库！"
        read -p "是否继续? (yes/no): " confirm
        if [ "$confirm" != "yes" ]; then
            print_info "操作已取消"
            exit 0
        fi
        
        import_database "$backup_file"
    else
        print_info "跳过导入步骤（只导出）"
    fi
    
    echo ""
    print_info "========================================="
    print_info "操作完成！"
    print_info "========================================="
}

# 运行主函数
main "$@"

