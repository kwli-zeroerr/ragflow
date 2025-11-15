#!/bin/bash
# 清除测试环境所有用户的access_token，强制重新登录

SSH_USER="zeroerr-ai71"
SSH_HOST="192.168.2.168"
SSH_PASS="123456"
MYSQL_USER="root"
MYSQL_PASS="infini_rag_flow"
CONTAINER="docker-mysql-1"

echo "========================================="
echo "清除测试环境用户access_token"
echo "========================================="
echo ""
echo "警告: 此操作将清除所有用户的登录token，用户需要重新登录！"
read -p "是否继续? (yes/no): " confirm

if [ "$confirm" != "yes" ]; then
    echo "操作已取消"
    exit 0
fi

echo ""
echo "正在清除access_token..."

# 清除所有用户的access_token
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker exec $CONTAINER mysql -h localhost -P 3306 -u $MYSQL_USER -p'$MYSQL_PASS' \
  -e 'USE rag_flow; UPDATE user SET access_token = NULL WHERE access_token IS NOT NULL;' 2>/dev/null"

if [ $? -eq 0 ]; then
    echo "✓ access_token已清除"
    
    # 显示受影响用户数量
    echo ""
    echo "验证结果:"
    sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
      "echo '$SSH_PASS' | sudo -S docker exec $CONTAINER mysql -h localhost -P 3306 -u $MYSQL_USER -p'$MYSQL_PASS' \
      -e 'USE rag_flow; SELECT COUNT(*) as total_users, SUM(CASE WHEN access_token IS NULL THEN 1 ELSE 0 END) as users_without_token FROM user;' 2>/dev/null"
    
    echo ""
    echo "========================================="
    echo "操作完成！"
    echo "========================================="
    echo "所有用户需要重新登录才能访问系统。"
else
    echo "✗ 清除失败"
    exit 1
fi

