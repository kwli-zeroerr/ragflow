# 使用 tmux 托管 RAGFlow 服务

使用 tmux 可以在一个终端会话中管理多个服务，方便开发和调试。

## 快速启动

```bash
bash docker/launch_with_tmux.sh
```

脚本会自动：
1. 检查环境和依赖
2. 创建 tmux 会话 `ragflow-dev`
3. 启动主服务器（开发者模式）
4. 启动任务执行器
5. 可选择启动更多 worker

## tmux 基本操作

### 附加/分离会话

```bash
# 附加到会话
tmux attach -t ragflow-dev

# 或者简写
tmux a -t ragflow-dev

# 分离会话（在 tmux 内）
# 按 Ctrl+B，然后按 D
```

### 窗口操作

在 tmux 会话内：

| 操作 | 快捷键 |
|------|--------|
| 切换窗口 | `Ctrl+B` 然后按数字键 (0, 1, 2...) |
| 列出所有窗口 | `Ctrl+B` 然后按 `W` |
| 创建新窗口 | `Ctrl+B` 然后按 `C` |
| 关闭当前窗口 | `Ctrl+B` 然后按 `&` |
| 重命名窗口 | `Ctrl+B` 然后按 `,` |

### 面板操作（分割窗口）

| 操作 | 快捷键 |
|------|--------|
| 水平分割 | `Ctrl+B` 然后按 `"` |
| 垂直分割 | `Ctrl+B` 然后按 `%` |
| 切换面板 | `Ctrl+B` 然后按方向键 |
| 关闭面板 | `Ctrl+B` 然后按 `X` |

### 会话管理

```bash
# 列出所有会话
tmux ls

# 终止会话
tmux kill-session -t ragflow-dev

# 重命名会话
tmux rename-session -t ragflow-dev new-name
```

## 窗口说明

启动后，tmux 会话包含以下窗口：

- **server** (窗口 0): RAGFlow 主服务器
  - 运行 `python api/ragflow_server.py --debug`
  - 开发者模式，代码自动重载

- **worker-0** (窗口 1): 任务执行器 0
  - 运行 `python rag/svr/task_executor.py 0`
  - 处理文档解析任务

- **worker-N** (窗口 N+1): 额外的任务执行器（可选）
  - 可以启动多个 worker 提高并发处理能力

## 使用场景

### 场景1: 开发调试

```bash
# 启动服务
bash docker/launch_with_tmux.sh

# 在另一个终端修改代码
vim api/apps/document_app.py

# 回到 tmux 会话查看自动重载日志
tmux attach -t ragflow-dev
```

### 场景2: 查看日志

```bash
# 附加到会话
tmux attach -t ragflow-dev

# 切换到服务器窗口查看主服务器日志
# 按 Ctrl+B 然后按 0

# 切换到 worker 窗口查看任务执行日志
# 按 Ctrl+B 然后按 1
```

### 场景3: 后台运行

```bash
# 启动服务（会自动在后台运行）
bash docker/launch_with_tmux.sh

# 分离会话（按 Ctrl+B 然后 D）
# 或者直接关闭终端

# 稍后重新附加
tmux attach -t ragflow-dev
```

## 高级用法

### 自定义窗口布局

可以在脚本中修改窗口配置，或者手动创建：

```bash
# 创建新会话
tmux new-session -d -s ragflow-dev

# 创建窗口并运行命令
tmux new-window -t ragflow-dev -n "server"
tmux send-keys -t ragflow-dev:server "python api/ragflow_server.py --debug" C-m
```

### 添加监控窗口

可以添加一个窗口用于监控：

```bash
# 在现有会话中添加监控窗口
tmux new-window -t ragflow-dev -n "monitor"
tmux send-keys -t ragflow-dev:monitor "watch -n 1 'docker ps | grep ragflow'" C-m
```

### 配置文件

创建 `~/.tmux.conf` 自定义 tmux 行为：

```bash
# 设置前缀键为 Ctrl+A（更常用）
unbind C-b
set-option -g prefix C-a
bind-key C-a send-prefix

# 启用鼠标支持
set -g mouse on

# 设置窗口和面板索引从 1 开始
set -g base-index 1
setw -g pane-base-index 1

# 自动重命名窗口
setw -g automatic-rename on
set -g renumber-windows on
```

## 故障排查

### 问题1: 会话已存在

```bash
# 查看现有会话
tmux ls

# 终止旧会话
tmux kill-session -t ragflow-dev

# 重新启动
bash docker/launch_with_tmux.sh
```

### 问题2: 服务未启动

检查 tmux 会话中的错误信息：

```bash
tmux attach -t ragflow-dev
# 切换到对应窗口查看日志
```

### 问题3: 无法分离会话

如果快捷键不工作，可以：

```bash
# 在 tmux 内执行命令
tmux detach

# 或者使用命令模式
# 按 Ctrl+B 然后按 :，输入 detach
```

## 与 screen 对比

| 特性 | tmux | screen |
|------|------|--------|
| 窗口管理 | ✅ 更强大 | ⚠️ 基础 |
| 面板分割 | ✅ 支持 | ❌ 不支持 |
| 配置 | ✅ 灵活 | ⚠️ 简单 |
| 性能 | ✅ 更快 | ⚠️ 较慢 |
| 学习曲线 | ⚠️ 稍陡 | ✅ 平缓 |

推荐使用 tmux，功能更强大。

