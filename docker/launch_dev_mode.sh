#!/bin/bash

# RAGFlow 开发者模式启动脚本
# 使用方法: bash docker/launch_dev_mode.sh

set -e

# 获取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=========================================="
echo "RAGFlow 开发者模式启动"
echo "=========================================="

# 检查虚拟环境
if [ ! -d "$PROJECT_ROOT/.venv" ]; then
    echo "错误: 未找到虚拟环境 .venv"
    echo "请先运行: uv sync --python 3.10"
    exit 1
fi

# 激活虚拟环境
echo "激活虚拟环境..."
source "$PROJECT_ROOT/.venv/bin/activate"

# 设置环境变量
export PYTHONPATH="$PROJECT_ROOT"
export DEBUG=1
export RAGFLOW_DEBUG=1

# 可选：设置 HuggingFace 镜像
if [ -z "$HF_ENDPOINT" ]; then
    echo "提示: 如果无法访问 HuggingFace，可以设置:"
    echo "  export HF_ENDPOINT=https://hf-mirror.com"
fi

# 检查基础服务是否运行
echo "检查基础服务..."
if ! docker ps | grep -q "ragflow-"; then
    echo "警告: 基础服务可能未启动"
    echo "请先运行: docker compose -f docker/docker-compose-base.yml up -d"
    read -p "是否继续? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

echo ""
echo "=========================================="
echo "启动选项:"
echo "=========================================="
echo "1. 仅启动主服务器 (推荐用于快速开发)"
echo "2. 启动完整服务 (主服务器 + 任务执行器)"
echo "3. 启动主服务器 + 远程调试 (debugpy)"
echo ""
read -p "请选择 (1-3): " choice

case $choice in
    1)
        echo ""
        echo "启动主服务器 (开发者模式)..."
        echo "提示: 修改代码后会自动重载"
        echo "按 Ctrl+C 停止服务"
        echo ""
        cd "$PROJECT_ROOT"
        python api/ragflow_server.py --debug
        ;;
    2)
        echo ""
        echo "启动完整服务 (开发者模式)..."
        echo "提示: 修改代码后会自动重载"
        echo "按 Ctrl+C 停止服务"
        echo ""
        cd "$PROJECT_ROOT"
        bash docker/launch_backend_service.sh
        ;;
    3)
        read -p "请输入 debugpy 监听端口 (默认 5678): " port
        port=${port:-5678}
        export RAGFLOW_DEBUGPY_LISTEN=$port
        echo ""
        echo "启动主服务器 (开发者模式 + 远程调试)..."
        echo "debugpy 监听端口: $port"
        echo "提示: 修改代码后会自动重载"
        echo "按 Ctrl+C 停止服务"
        echo ""
        cd "$PROJECT_ROOT"
        python api/ragflow_server.py --debug
        ;;
    *)
        echo "无效选择"
        exit 1
        ;;
esac

