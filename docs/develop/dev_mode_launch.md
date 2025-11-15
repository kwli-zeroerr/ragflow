# RAGFlow 开发者模式启动指南

本文档说明如何以开发者模式启动 RAGFlow 后端，支持代码热重载、调试器等功能。

## 开发者模式特性

启用开发者模式后，RAGFlow 会启用以下功能：

1. **代码自动重载** (`use_reloader=True`)
   - 修改 Python 代码后自动重启服务
   - 无需手动重启即可看到代码更改

2. **调试器** (`use_debugger=True`)
   - 在浏览器中显示详细的错误信息
   - 提供交互式调试界面

3. **远程调试支持** (可选，通过 debugpy)
   - 支持 VS Code / PyCharm 远程调试
   - 可以设置断点、单步调试

## 方法一：使用 `--debug` 参数（推荐）

### 1. 启动基础服务

```bash
# 启动 MinIO, Elasticsearch, Redis, MySQL
docker compose -f docker/docker-compose-base.yml up -d
```

### 2. 配置环境

```bash
# 激活虚拟环境
source .venv/bin/activate

# 设置 Python 路径
export PYTHONPATH=$(pwd)

# 可选：设置 HuggingFace 镜像（如果无法访问 HF）
export HF_ENDPOINT=https://hf-mirror.com
```

### 3. 启动后端服务（开发者模式）

**启动主服务器（带 --debug 参数）：**

```bash
python api/ragflow_server.py --debug
```

**启动任务执行器（可选，如果需要处理文档解析任务）：**

```bash
# 在另一个终端窗口
source .venv/bin/activate
export PYTHONPATH=$(pwd)

# 启动任务执行器（可以启动多个，对应不同的 task_id）
python rag/svr/task_executor.py 0
python rag/svr/task_executor.py 1  # 可选：启动更多 worker
```

### 4. 验证开发者模式

启动后，你应该看到类似的日志：

```
INFO: run on debug mode
INFO: RAGFlow HTTP server start...
 * Debug mode: on
 * Reloader: active
```

当你修改代码后，服务会自动重启，日志会显示：

```
 * Detected change in 'api/apps/xxx.py', reloading
```

## 方法二：使用启动脚本（支持调试模式）

### 使用修改后的启动脚本

```bash
# 激活虚拟环境
source .venv/bin/activate
export PYTHONPATH=$(pwd)

# 使用 DEBUG 环境变量启用开发者模式
DEBUG=1 bash docker/launch_backend_service.sh
```

或者直接修改脚本，在启动命令中添加 `--debug` 参数。

## 方法三：启用远程调试（VS Code / PyCharm）

### 1. 安装 debugpy（如果未安装）

```bash
pip install debugpy
```

### 2. 设置环境变量并启动

```bash
# 设置 debugpy 监听端口（例如 5678）
export RAGFLOW_DEBUGPY_LISTEN=5678

# 启动服务（带 --debug）
python api/ragflow_server.py --debug
```

### 3. 配置 VS Code 调试

在 `.vscode/launch.json` 中添加配置：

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
            ],
            "justMyCode": false
        }
    ]
}
```

### 4. 配置 PyCharm 调试

1. 打开 **Run > Edit Configurations**
2. 添加新的 **Python Debug Server**
3. 设置：
   - Host: `localhost`
   - Port: `5678`
   - Path mappings: 映射本地路径到远程路径
4. 启动调试服务器，然后运行 RAGFlow

## 方法四：使用 Docker 开发模式

如果你已经在 Docker 中运行，并已挂载了代码目录（参考之前的配置），可以：

### 1. 进入容器

```bash
docker exec -it ragflow-cpu bash
```

### 2. 在容器内启动开发者模式

```bash
cd /ragflow
python api/ragflow_server.py --debug
```

由于代码目录已挂载，修改本地代码后，容器内的服务会自动重载。

## 开发者模式 vs 生产模式对比

| 特性 | 开发者模式 (`--debug`) | 生产模式 |
|------|----------------------|---------|
| 代码自动重载 | ✅ 是 | ❌ 否 |
| 调试器 | ✅ 启用 | ❌ 禁用 |
| 错误信息 | ✅ 详细 | ⚠️ 简化 |
| 性能 | ⚠️ 较慢 | ✅ 优化 |
| 安全性 | ⚠️ 较低 | ✅ 较高 |

**注意**：开发者模式不应该在生产环境使用！

## 常见问题

### Q1: 代码修改后没有自动重载？

**A**: 检查以下几点：
1. 确认使用了 `--debug` 参数
2. 检查日志中是否有 "Debug mode: on" 和 "Reloader: active"
3. 某些文件可能被忽略（如 `.pyc` 文件），确保修改的是 `.py` 源文件
4. 检查文件权限

### Q2: 如何禁用自动重载但保留调试器？

**A**: 修改 `api/ragflow_server.py` 第 163 行：

```python
use_reloader=False,  # 改为 False
use_debugger=True,   # 保持 True
```

### Q3: 远程调试无法连接？

**A**: 检查：
1. `RAGFLOW_DEBUGPY_LISTEN` 环境变量是否正确设置
2. 端口是否被防火墙阻止
3. VS Code/PyCharm 的端口配置是否匹配

### Q4: 开发者模式下性能很慢？

**A**: 这是正常的。开发者模式会：
- 启用额外的调试信息
- 每次请求都重新加载代码
- 启用详细的错误追踪

如果需要性能测试，请使用生产模式。

## 停止服务

```bash
# 停止主服务器和任务执行器
pkill -f "ragflow_server.py"
pkill -f "task_executor.py"

# 或者使用 Ctrl+C（如果在前台运行）
```

## 完整示例：快速启动开发者模式

```bash
# 1. 启动基础服务
docker compose -f docker/docker-compose-base.yml up -d

# 2. 激活环境并启动
source .venv/bin/activate
export PYTHONPATH=$(pwd)

# 3. 启动主服务器（开发者模式）
python api/ragflow_server.py --debug

# 4. 在另一个终端启动任务执行器
source .venv/bin/activate
export PYTHONPATH=$(pwd)
python rag/svr/task_executor.py 0
```

现在你可以修改代码，服务会自动重载！

