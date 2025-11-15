# RAGFlow 检索能力解耦集成

## 概述

本文档提供在大型工程系统中，只调用RAGFlow检索能力的解耦方案，避免直接依赖整个RAGFlow系统。

## 快速开始

### 方案一：HTTP API 调用（推荐）

#### 1. 启动RAGFlow检索服务

```bash
# 克隆RAGFlow
git clone https://github.com/infiniflow/ragflow.git
cd ragflow

# 启动独立的检索服务（基于app_rag_api.py）
export DOC_ENGINE=elasticsearch
export ES_HOSTS=http://localhost:9200
export EMBEDDING_MODEL=text-embedding-3-large
export EMBEDDING_API_KEY=your-api-key

python app_rag_api.py
# 服务将在 http://localhost:9999 启动
```

#### 2. 在你的系统中调用

```python
from examples.ragflow_retrieval_client import RAGFlowRetrievalClient

# 初始化客户端
client = RAGFlowRetrievalClient("http://localhost:9999")

# 执行检索
result = client.retrieve(
    question="你的问题",
    tenant_ids=["tenant_1"],
    kb_ids=["kb_1", "kb_2"],
    page=1,
    page_size=10
)

# 处理结果
for chunk in result['chunks']:
    print(f"{chunk['chunk_id']}: {chunk['content_with_weight']}")
```

### 方案二：最小化模块依赖

如果你需要在Python中直接调用（不通过HTTP）：

```python
from rag.nlp.search import Dealer
from rag.utils.es_conn import ESConnection
from rag.llm.embedding_model import OpenAIEmbed

# 初始化
data_store = ESConnection()
dealer = Dealer(data_store)
embedding_model = OpenAIEmbed(key="your-key", model_name="text-embedding-3-large")

# 检索
result = dealer.retrieval(
    question="你的问题",
    embd_mdl=embedding_model,
    tenant_ids=["tenant_1"],
    kb_ids=["kb_1"],
    page=1,
    page_size=10
)
```

## 详细文档

- [完整解耦集成指南](./decoupled_retrieval_guide.md) - 详细的三种方案说明
- [客户端示例代码](../../examples/ragflow_retrieval_client.py) - 可直接使用的客户端代码

## 核心优势

✅ **完全解耦** - 你的系统不需要安装RAGFlow  
✅ **独立部署** - 检索服务可以独立扩展  
✅ **版本隔离** - RAGFlow升级不影响你的系统  
✅ **易于测试** - 可以mock HTTP接口  
✅ **多语言支持** - 任何语言都可以调用  

## 数据格式要求

如果你要在自己的系统中准备数据供RAGFlow检索，需要确保chunk数据包含以下字段：

```python
{
    "id": "chunk_id",                    # 必需
    "doc_id": "doc_id",                  # 必需
    "kb_id": "kb_id",                    # 必需
    "content_with_weight": "文本内容",    # 必需
    "content_ltks": "分词文本",           # 必需
    "q_768_vec": [0.1, 0.2, ...],       # 必需：向量（维度取决于模型）
    "available_int": 1                   # 必需：1=可用
}
```

详细格式说明见：[数据格式规范](./decoupled_retrieval_guide.md#数据格式规范)

## 常见问题

### Q: 需要MySQL数据库吗？
A: **不需要**。检索功能只依赖Elasticsearch/Infinity，不依赖MySQL。

### Q: 需要RAGFlow的分段功能吗？
A: **不需要**。你可以在外部系统做分段，只需将chunk数据写入ES/Infinity，符合RAGFlow格式即可。

### Q: 如何自定义向量模型？
A: 修改检索服务启动时的环境变量：
```bash
export EMBEDDING_MODEL=your-model
export EMBEDDING_BASE_URL=your-base-url
export EMBEDDING_API_KEY=your-key
```

### Q: 检索性能如何优化？
A: 
1. 使用Infinity代替Elasticsearch（通常更快）
2. 调整`top`参数，减少候选数量
3. 使用rerank模型提高精度
4. 优化向量索引参数

## 支持

更多问题请参考：
- [RAGFlow GitHub](https://github.com/infiniflow/ragflow)
- [完整集成指南](./decoupled_retrieval_guide.md)


