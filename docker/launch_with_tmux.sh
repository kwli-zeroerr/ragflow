#!/bin/bash

# RAGFlow 使用 tmux 启动脚本
# 在 tmux 会话中托管主服务器和任务执行器
# 使用方法: bash docker/launch_with_tmux.sh

set -e

# 获取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# 会话名称
SESSION_NAME="ragflow-dev"

echo "=========================================="
echo "RAGFlow tmux 启动脚本"
echo "=========================================="

# 检查虚拟环境
if [ ! -d "$PROJECT_ROOT/.venv" ]; then
    echo "错误: 未找到虚拟环境 .venv"
    echo "请先运行: uv sync --python 3.10"
    exit 1
fi

# 检查 tmux 是否安装
if ! command -v tmux &> /dev/null; then
    echo "错误: 未安装 tmux"
    echo "安装方法:"
    echo "  Ubuntu/Debian: sudo apt-get install tmux"
    echo "  CentOS/RHEL: sudo yum install tmux"
    echo "  macOS: brew install tmux"
    exit 1
fi

# 设置环境变量
export PYTHONPATH="$PROJECT_ROOT"
export DEBUG=1
export RAGFLOW_DEBUG=1

# 检查是否已有同名会话
if tmux has-session -t "$SESSION_NAME" 2>/dev/null; then
    echo "警告: tmux 会话 '$SESSION_NAME' 已存在"
    read -p "是否要附加到现有会话? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        tmux attach-session -t "$SESSION_NAME"
        exit 0
    else
        read -p "是否要终止现有会话并创建新的? (y/N) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            tmux kill-session -t "$SESSION_NAME"
        else
            exit 0
        fi
    fi
fi

# 检查基础服务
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

# 获取 jemalloc 路径（如果存在）
JEMALLOC_PATH=""
if command -v pkg-config &> /dev/null; then
    JEMALLOC_DIR=$(pkg-config --variable=libdir jemalloc 2>/dev/null || echo "")
    if [ -n "$JEMALLOC_DIR" ] && [ -f "$JEMALLOC_DIR/libjemalloc.so" ]; then
        JEMALLOC_PATH="$JEMALLOC_DIR/libjemalloc.so"
        echo "找到 jemalloc: $JEMALLOC_PATH"
    fi
fi

# 设置工作目录
cd "$PROJECT_ROOT"

# 创建新的 tmux 会话（不附加）
tmux new-session -d -s "$SESSION_NAME" -n "server" -c "$PROJECT_ROOT"

# 激活虚拟环境并启动主服务器
echo "启动主服务器..."
tmux send-keys -t "$SESSION_NAME:server" "source .venv/bin/activate" C-m
tmux send-keys -t "$SESSION_NAME:server" "export PYTHONPATH=\$(pwd)" C-m
tmux send-keys -t "$SESSION_NAME:server" "export DEBUG=1" C-m
tmux send-keys -t "$SESSION_NAME:server" "echo '=== RAGFlow 主服务器 (开发者模式) ==='" C-m
tmux send-keys -t "$SESSION_NAME:server" "python api/ragflow_server.py --debug" C-m

# 创建任务执行器窗口
echo "启动任务执行器..."
tmux new-window -t "$SESSION_NAME" -n "worker-0" -c "$PROJECT_ROOT"
tmux send-keys -t "$SESSION_NAME:worker-0" "source .venv/bin/activate" C-m
tmux send-keys -t "$SESSION_NAME:worker-0" "export PYTHONPATH=\$(pwd)" C-m
if [ -n "$JEMALLOC_PATH" ]; then
    tmux send-keys -t "$SESSION_NAME:worker-0" "export LD_PRELOAD=$JEMALLOC_PATH" C-m
fi
tmux send-keys -t "$SESSION_NAME:worker-0" "echo '=== RAGFlow 任务执行器 (Worker 0) ==='" C-m
if [ -n "$JEMALLOC_PATH" ]; then
    tmux send-keys -t "$SESSION_NAME:worker-0" "LD_PRELOAD=$JEMALLOC_PATH python rag/svr/task_executor.py 0" C-m
else
    tmux send-keys -t "$SESSION_NAME:worker-0" "python rag/svr/task_executor.py 0" C-m
fi

# 可选：创建更多 worker
read -p "是否要启动额外的任务执行器? (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    read -p "要启动几个额外的 worker? (默认 1) " worker_count
    worker_count=${worker_count:-1}
    for ((i=1; i<=worker_count; i++)); do
        tmux new-window -t "$SESSION_NAME" -n "worker-$i" -c "$PROJECT_ROOT"
        tmux send-keys -t "$SESSION_NAME:worker-$i" "source .venv/bin/activate" C-m
        tmux send-keys -t "$SESSION_NAME:worker-$i" "export PYTHONPATH=\$(pwd)" C-m
        if [ -n "$JEMALLOC_PATH" ]; then
            tmux send-keys -t "$SESSION_NAME:worker-$i" "export LD_PRELOAD=$JEMALLOC_PATH" C-m
        fi
        tmux send-keys -t "$SESSION_NAME:worker-$i" "echo '=== RAGFlow 任务执行器 (Worker $i) ==='" C-m
        if [ -n "$JEMALLOC_PATH" ]; then
            tmux send-keys -t "$SESSION_NAME:worker-$i" "LD_PRELOAD=$JEMALLOC_PATH python rag/svr/task_executor.py $i" C-m
        else
            tmux send-keys -t "$SESSION_NAME:worker-$i" "python rag/svr/task_executor.py $i" C-m
        fi
    done
fi

# 切换到第一个窗口
tmux select-window -t "$SESSION_NAME:server"

echo ""
echo "=========================================="
echo "tmux 会话已创建: $SESSION_NAME"
echo "=========================================="
echo ""
echo "常用命令:"
echo "  查看会话:     tmux ls"
echo "  附加会话:     tmux attach -t $SESSION_NAME"
echo "  分离会话:     按 Ctrl+B 然后按 D"
echo "  切换窗口:     按 Ctrl+B 然后按数字键 (0=服务器, 1=worker-0, ...)"
echo "  列出窗口:     按 Ctrl+B 然后按 W"
echo "  终止会话:     tmux kill-session -t $SESSION_NAME"
echo ""
echo "窗口列表:"
echo "  - server:    主服务器 (开发者模式)"
echo "  - worker-0:  任务执行器 0"
if [[ $REPLY =~ ^[Yy]$ ]] && [ -n "$worker_count" ]; then
    for ((i=1; i<=worker_count; i++)); do
        echo "  - worker-$i:  任务执行器 $i"
    done
fi
echo ""

# 询问是否立即附加
read -p "是否立即附加到会话? (Y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Nn]$ ]]; then
    tmux attach-session -t "$SESSION_NAME"
fi

