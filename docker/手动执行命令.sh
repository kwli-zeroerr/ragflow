#!/bin/bash
# 手动执行数据库复制命令

# 配置
SSH_USER="zeroerr-ai71"
SSH_HOST="192.168.2.168"
SSH_PASS="123456"
MYSQL_USER="root"
MYSQL_PASS="infini_rag_flow"
DB_NAME="rag_flow"
CONTAINER="docker-mysql-1"

echo "========================================="
echo "开始数据库复制流程"
echo "========================================="

# 1. 导出生产环境数据库
echo ""
echo "[1/4] 导出生产环境数据库..."
BACKUP_FILE="/tmp/rag_flow_backup_$(date +%Y%m%d_%H%M%S).sql"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker exec $CONTAINER mysqldump -h localhost -P 3306 -u $MYSQL_USER -p'$MYSQL_PASS' \
  --single-transaction --routines --triggers --events \
  --add-drop-database --databases $DB_NAME > $BACKUP_FILE 2>/dev/null"

if [ $? -eq 0 ]; then
    echo "✓ 导出成功: $BACKUP_FILE"
else
    echo "✗ 导出失败"
    exit 1
fi

# 2. 下载备份文件到本地
echo ""
echo "[2/4] 下载备份文件..."
mkdir -p ./db_backup
LOCAL_BACKUP="./db_backup/rag_flow_backup_$(date +%Y%m%d_%H%M%S).sql"
sshpass -p "$SSH_PASS" scp -o StrictHostKeyChecking=no \
  $SSH_USER@$SSH_HOST:$BACKUP_FILE $LOCAL_BACKUP

if [ $? -eq 0 ]; then
    echo "✓ 下载成功: $LOCAL_BACKUP"
else
    echo "✗ 下载失败"
    exit 1
fi

# 3. 备份测试环境现有数据库（可选）
echo ""
echo "[3/4] 备份测试环境现有数据库..."
TEST_BACKUP="/tmp/rag_flow_test_backup_$(date +%Y%m%d_%H%M%S).sql"
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "echo '$SSH_PASS' | sudo -S docker exec $CONTAINER mysqldump -h localhost -P 3306 -u $MYSQL_USER -p'$MYSQL_PASS' \
  --single-transaction --routines --triggers --events \
  --add-drop-database --databases $DB_NAME > $TEST_BACKUP 2>/dev/null" || echo "测试环境数据库可能不存在，跳过备份"

# 4. 上传备份文件到测试环境并导入
echo ""
echo "[4/4] 导入数据库到测试环境..."
REMOTE_IMPORT_FILE="/tmp/rag_flow_import_$(date +%Y%m%d_%H%M%S).sql"
sshpass -p "$SSH_PASS" scp -o StrictHostKeyChecking=no \
  $LOCAL_BACKUP $SSH_USER@$SSH_HOST:$REMOTE_IMPORT_FILE

# 使用cat和管道导入
sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
  "cat $REMOTE_IMPORT_FILE | echo '$SSH_PASS' | sudo -S docker exec -i $CONTAINER mysql -h localhost -P 3306 -u $MYSQL_USER -p'$MYSQL_PASS' 2>&1" && IMPORT_SUCCESS=1 || IMPORT_SUCCESS=0

if [ "$IMPORT_SUCCESS" = "1" ]; then
    echo "✓ 导入成功！"
    # 清理远程临时文件
    sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
      "rm -f $BACKUP_FILE $REMOTE_IMPORT_FILE $TEST_BACKUP" 2>/dev/null
else
    echo "✗ 导入失败，尝试另一种方法..."
    # 尝试直接在容器内导入
    sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no $SSH_USER@$SSH_HOST \
      "echo '$SSH_PASS' | sudo -S docker cp $REMOTE_IMPORT_FILE $CONTAINER:/tmp/import.sql && \
       echo '$SSH_PASS' | sudo -S docker exec $CONTAINER sh -c 'mysql -h localhost -P 3306 -u $MYSQL_USER -p\"$MYSQL_PASS\" < /tmp/import.sql' 2>&1" && \
    echo "✓ 导入成功（使用docker cp方法）！" || echo "✗ 导入仍然失败，请检查错误信息"
fi

echo ""
echo "========================================="
echo "数据库复制完成！"
echo "========================================="
echo "备份文件保存在: $LOCAL_BACKUP"

