#!/bin/bash

# 快速测试 MySQL 连接脚本

PROD_HOST="192.168.1.168"
TEST_HOST="192.168.2.168"
MYSQL_USER="root"
MYSQL_PASSWORD="infini_rag_flow"
DB_NAME="rag_flow"

echo "========================================="
echo "测试 MySQL 连接"
echo "========================================="
echo ""

# 测试生产环境
echo "测试生产环境 ($PROD_HOST:3306)..."
if mysql -h "$PROD_HOST" -P 3306 -u "$MYSQL_USER" -p"$MYSQL_PASSWORD" -e "USE $DB_NAME; SELECT '连接成功' AS status;" 2>/dev/null; then
    echo "✓ 生产环境连接成功"
else
    echo "✗ 生产环境连接失败"
    echo "  可能原因："
    echo "  1. MySQL 不允许远程连接"
    echo "  2. 防火墙阻止了连接"
    echo "  3. 密码不正确"
    echo ""
    echo "  如果 MySQL 不允许远程连接，您需要："
    echo "  - 使用 SSH 隧道，或"
    echo "  - 在生产环境服务器上执行导出，然后传输文件"
fi

echo ""

# 测试测试环境
echo "测试测试环境 ($TEST_HOST:3306)..."
if mysql -h "$TEST_HOST" -P 3306 -u "$MYSQL_USER" -p"$MYSQL_PASSWORD" -e "USE $DB_NAME; SELECT '连接成功' AS status;" 2>/dev/null; then
    echo "✓ 测试环境连接成功"
else
    echo "✗ 测试环境连接失败"
    echo "  可能原因："
    echo "  1. MySQL 不允许远程连接"
    echo "  2. 防火墙阻止了连接"
    echo "  3. 密码不正确"
    echo ""
    echo "  如果 MySQL 不允许远程连接，您需要："
    echo "  - 使用 SSH 隧道，或"
    echo "  - 在测试环境服务器上执行导入"
fi

echo ""
echo "========================================="

