#!/bin/bash
# 检查生产环境和测试环境的配置

SSH_USER="zeroerr-ai71"
SSH_HOST="192.168.2.168"
SSH_PASS="123456"

echo "========================================="
echo "检查服务器上的MySQL容器和数据库"
echo "========================================="
echo ""

echo "1. 检查所有MySQL容器:"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker ps -a | grep -i mysql" 2>/dev/null

echo ""
echo "2. 检查docker-mysql-1容器中的数据库:"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker exec docker-mysql-1 mysql -h localhost -P 3306 -u root -p'infini_rag_flow' -e 'SHOW DATABASES;' 2>/dev/null"

echo ""
echo "3. 检查rag_flow数据库中的用户:"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker exec docker-mysql-1 mysql -h localhost -P 3306 -u root -p'infini_rag_flow' -e 'USE rag_flow; SELECT email, nickname, create_time FROM user;' 2>/dev/null"

echo ""
echo "4. 检查是否有其他ragflow相关的容器:"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker ps -a | grep -i ragflow" 2>/dev/null

echo ""
echo "========================================="

