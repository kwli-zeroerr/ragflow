# RAGFlow 开发者模式快速启动

## 🚀 最快方式（推荐）

```bash
# 1. 启动基础服务
docker compose -f docker/docker-compose-base.yml up -d

# 2. 使用便捷脚本启动开发者模式
bash docker/launch_dev_mode.sh
```

## 📝 手动启动（3步）

```bash
# 1. 激活环境
source .venv/bin/activate
export PYTHONPATH=$(pwd)

# 2. 启动主服务器（开发者模式）
python api/ragflow_server.py --debug

# 3. （可选）在另一个终端启动任务执行器
source .venv/bin/activate
export PYTHONPATH=$(pwd)
python rag/svr/task_executor.py 0
```

## 🔧 使用启动脚本（支持环境变量）

```bash
# 方式1: 使用 DEBUG 环境变量
DEBUG=1 bash docker/launch_backend_service.sh

# 方式2: 使用 RAGFLOW_DEBUG 环境变量
RAGFLOW_DEBUG=1 bash docker/launch_backend_service.sh
```

## 🐛 启用远程调试（VS Code）

```bash
# 1. 设置 debugpy 端口
export RAGFLOW_DEBUGPY_LISTEN=5678

# 2. 启动开发者模式
python api/ragflow_server.py --debug

# 3. 在 VS Code 中附加调试器（配置见下方）
```

### VS Code 配置 (`.vscode/launch.json`)

```json
{
    "version": "0.2.0",
    "configurations": [
        {
            "name": "Python: RAGFlow Remote Debug",
            "type": "debugpy",
            "request": "attach",
            "connect": {
                "host": "localhost",
                "port": 5678
            },
            "pathMappings": [
                {
                    "localRoot": "${workspaceFolder}",
                    "remoteRoot": "${workspaceFolder}"
                }
            ]
        }
    ]
}
```

## ✅ 验证开发者模式

启动后，你应该看到：

```
INFO: run on debug mode
INFO: RAGFlow HTTP server start...
 * Debug mode: on
 * Reloader: active
```

修改代码后，服务会自动重载，日志会显示：

```
 * Detected change in 'api/apps/xxx.py', reloading
```

## 📚 更多信息

详细文档请参考: [开发者模式启动指南](./dev_mode_launch.md)

