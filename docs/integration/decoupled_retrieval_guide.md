# RAGFlow 检索能力解耦集成指南

## 方案概述

针对大型工程系统，提供三种解耦方案，避免直接依赖整个RAGFlow系统。

---

## 方案一：HTTP API 调用（推荐，完全解耦）

### 架构设计

```
你的系统                         独立检索服务（RAGFlow）
┌─────────────┐                  ┌──────────────────┐
│  业务逻辑   │                  │                  │
│             │                  │  FastAPI Server  │
│  分段模块   │                  │  (app_rag_api)   │
│  向量化模块 │                  │                  │
│             │───HTTP API──────▶│  Dealer检索      │
│  存储模块   │                  │                  │
└─────────────┘                  └──────────────────┘
                                          │
                                          ▼
                                 ┌──────────────┐
                                 │ Elasticsearch│
                                 │  /Infinity   │
                                 └──────────────┘
```

### 实现步骤

#### 1. 部署独立的检索服务

使用RAGFlow提供的 `app_rag_api.py`：

```bash
# 启动独立的检索服务
python app_rag_api.py

# 或使用环境变量配置
DOC_ENGINE=elasticsearch
ES_HOSTS=http://localhost:9200
EMBEDDING_MODEL=text-embedding-3-large
EMBEDDING_API_KEY=your_key
EMBEDDING_BASE_URL=https://api.openai.com/v1

python app_rag_api.py
```

#### 2. 在你的系统中调用

```python
import requests
from typing import List, Dict, Any

class RAGFlowRetrievalClient:
    """RAGFlow检索客户端（完全解耦）"""
    
    def __init__(self, base_url: str = "http://localhost:9999"):
        self.base_url = base_url.rstrip('/')
    
    def retrieve(
        self,
        question: str,
        tenant_ids: List[str],
        kb_ids: List[str],
        page: int = 1,
        page_size: int = 10,
        similarity_threshold: float = 0.2,
        vector_similarity_weight: float = 0.7,
        top: int = 1024,
        doc_ids: List[str] = None,
        highlight: bool = True
    ) -> Dict[str, Any]:
        """
        检索chunks
        
        Args:
            question: 查询问题
            tenant_ids: 租户ID列表
            kb_ids: 知识库ID列表
            page: 页码
            page_size: 每页数量
            similarity_threshold: 相似度阈值
            vector_similarity_weight: 向量相似度权重
            top: 候选数量
            doc_ids: 文档ID过滤（可选）
            highlight: 是否高亮
        
        Returns:
            检索结果：{
                "total": int,
                "chunks": List[Dict],
                "doc_aggs": Dict
            }
        """
        url = f"{self.base_url}/rag/retrieve"
        payload = {
            "question": question,
            "tenant_ids": tenant_ids,
            "kb_ids": kb_ids,
            "page": page,
            "page_size": page_size,
            "similarity_threshold": similarity_threshold,
            "vector_similarity_weight": vector_similarity_weight,
            "top": top,
            "doc_ids": doc_ids,
            "highlight": highlight
        }
        
        response = requests.post(url, json=payload)
        response.raise_for_status()
        return response.json()
    
    def health_check(self) -> Dict[str, Any]:
        """健康检查"""
        response = requests.get(f"{self.base_url}/rag/health")
        return response.json()


# 使用示例
if __name__ == "__main__":
    client = RAGFlowRetrievalClient("http://localhost:9999")
    
    # 检查服务状态
    health = client.health_check()
    print(f"Service status: {health}")
    
    # 执行检索
    result = client.retrieve(
        question="什么是机器学习？",
        tenant_ids=["tenant_1"],
        kb_ids=["kb_1", "kb_2"],
        page=1,
        page_size=10
    )
    
    print(f"Found {result['total']} chunks")
    for chunk in result['chunks']:
        print(f"- {chunk['chunk_id']}: {chunk['content_with_weight'][:100]}...")
```

### 优势

✅ **完全解耦**：你的系统不需要安装任何RAGFlow依赖  
✅ **独立部署**：检索服务可以独立扩展和优化  
✅ **版本隔离**：RAGFlow升级不影响你的系统  
✅ **易于测试**：可以mock HTTP接口  
✅ **多语言支持**：任何语言都可以调用HTTP API  

---

## 方案二：最小化Python模块依赖

### 架构设计

```
你的系统（Python）
┌─────────────┐
│  业务逻辑   │
│             │
│  分段模块   │
│  向量化模块 │
│             │───只导入rag模块────▶ RAGFlow代码库
│  存储模块   │    (最小依赖)         (只使用检索部分)
└─────────────┘
```

### 核心代码示例

```python
"""
最小化依赖的检索调用
只依赖RAGFlow的检索模块，不依赖API、数据库等
"""

import os
import sys
from typing import List, Dict, Any

# 设置RAGFlow路径（假设RAGFlow安装在独立环境）
RAGFLOW_PATH = "/path/to/ragflow"
if RAGFLOW_PATH not in sys.path:
    sys.path.insert(0, RAGFLOW_PATH)

# 最小化导入：只导入检索相关的模块
from rag.nlp.search import Dealer, index_name
from rag.utils.es_conn import ESConnection  # 或 InfinityConnection
from rag.llm.embedding_model import OpenAIEmbed
from rag.settings import ES, OS


class MinimalRAGFlowRetrieval:
    """
    最小化RAGFlow检索接口
    不依赖MySQL、Flask、完整API等
    """
    
    def __init__(
        self,
        doc_engine: str = "elasticsearch",
        es_hosts: str = None,
        embedding_model: str = "text-embedding-3-large",
        embedding_api_key: str = None,
        embedding_base_url: str = "https://api.openai.com/v1"
    ):
        """
        初始化检索器
        
        Args:
            doc_engine: 文档引擎类型 (elasticsearch/infinity/opensearch)
            es_hosts: Elasticsearch地址
            embedding_model: 嵌入模型名称
            embedding_api_key: 嵌入模型API密钥
            embedding_base_url: 嵌入模型API地址
        """
        # 配置文档引擎
        if doc_engine == "elasticsearch":
            if es_hosts:
                ES["hosts"] = es_hosts
            self.data_store = ESConnection()
        elif doc_engine == "infinity":
            from rag.utils.infinity_conn import InfinityConnection
            self.data_store = InfinityConnection()
        elif doc_engine == "opensearch":
            from rag.utils.opensearch_conn import OSConnection
            if es_hosts:
                OS["hosts"] = es_hosts
            self.data_store = OSConnection()
        else:
            raise ValueError(f"Unsupported doc_engine: {doc_engine}")
        
        # 初始化检索器
        self.dealer = Dealer(self.data_store)
        
        # 初始化嵌入模型
        self.embedding_model = OpenAIEmbed(
            key=embedding_api_key or os.getenv("EMBEDDING_API_KEY", ""),
            model_name=embedding_model,
            base_url=embedding_base_url
        )
    
    def retrieve(
        self,
        question: str,
        tenant_ids: List[str],
        kb_ids: List[str],
        page: int = 1,
        page_size: int = 10,
        similarity_threshold: float = 0.2,
        vector_similarity_weight: float = 0.7,
        top: int = 1024,
        doc_ids: List[str] = None,
        highlight: bool = False
    ) -> Dict[str, Any]:
        """
        执行检索
        
        Returns:
            {
                "total": int,
                "chunks": List[Dict],
                "doc_aggs": Dict
            }
        """
        # 如果tenant_ids是字符串，转换为列表
        if isinstance(tenant_ids, str):
            tenant_ids = tenant_ids.split(",")
        
        result = self.dealer.retrieval(
            question=question,
            embd_mdl=self.embedding_model,
            tenant_ids=tenant_ids,
            kb_ids=kb_ids,
            page=page,
            page_size=page_size,
            similarity_threshold=similarity_threshold,
            vector_similarity_weight=vector_similarity_weight,
            top=top,
            doc_ids=doc_ids,
            aggs=True,
            rerank_mdl=None,  # 可选：添加rerank模型
            highlight=highlight
        )
        
        return result
    
    def health_check(self) -> Dict[str, Any]:
        """检查数据存储健康状态"""
        return self.data_store.health()


# 使用示例
if __name__ == "__main__":
    # 初始化检索器
    retrieval = MinimalRAGFlowRetrieval(
        doc_engine="elasticsearch",
        es_hosts="http://localhost:9200",
        embedding_model="text-embedding-3-large",
        embedding_api_key="your-api-key"
    )
    
    # 执行检索
    result = retrieval.retrieve(
        question="什么是深度学习？",
        tenant_ids=["tenant_1"],
        kb_ids=["kb_1"],
        page=1,
        page_size=10
    )
    
    print(f"Found {result['total']} chunks")
    for chunk in result['chunks']:
        print(f"- {chunk['chunk_id']}: {chunk['content_with_weight'][:100]}")
```

### 最小依赖清单

只需要以下RAGFlow模块：

```python
# 核心检索模块
rag/
├── nlp/
│   ├── search.py        # Dealer类
│   └── query.py         # 查询构建
├── utils/
│   ├── es_conn.py       # Elasticsearch连接（如果使用ES）
│   ├── infinity_conn.py # Infinity连接（如果使用Infinity）
│   └── doc_store_conn.py # 抽象接口
├── llm/
│   └── embedding_model.py # 嵌入模型
└── settings.py          # 配置

# 工具模块
common/
└── (字符串、数值处理工具)
```

### 优势

✅ **最小依赖**：只依赖检索相关的模块  
✅ **直接调用**：无需HTTP开销  
✅ **灵活配置**：可以自定义配置  
✅ **易于调试**：可以直接调试RAGFlow代码  

---

## 方案三：数据格式协议（最解耦）

### 架构设计

```
你的系统                     数据同步层                 RAGFlow检索服务
┌─────────────┐              ┌──────────┐              ┌──────────────┐
│  业务逻辑   │              │          │              │              │
│             │              │  数据    │              │  检索服务    │
│  分段模块   │───数据写入───▶│  格式    │───读取──────▶│  (独立部署)  │
│  向量化模块 │              │  协议    │              │              │
│             │              │          │              │              │
│  存储模块   │              └──────────┘              └──────────────┘
└─────────────┘                    │                          │
                                    │                          │
                                    ▼                          ▼
                            ┌──────────────┐          ┌──────────────┐
                            │ Elasticsearch│          │ Elasticsearch│
                            │  (你的索引)   │          │  (RAGFlow)  │
                            └──────────────┘          └──────────────┘
```

### 数据格式规范

确保你的数据符合RAGFlow的格式要求：

```python
"""
Chunk数据格式规范
确保写入ES/Infinity的数据符合RAGFlow要求
"""

CHUNK_SCHEMA = {
    # === 必需字段 ===
    "id": str,                    # Chunk唯一ID
    "doc_id": str,                # 文档ID
    "kb_id": str | List[str],     # 知识库ID（字符串或列表）
    "content_with_weight": str,   # Chunk文本内容
    "content_ltks": str,          # 分词后的文本（空格分隔）
    "q_{dim}_vec": List[float],   # 向量（维度取决于模型）
    "available_int": int,         # 可用标志（1=可用，0=不可用）
    
    # === 推荐字段 ===
    "content_sm_ltks": str,       # 细粒度分词
    "docnm_kwd": str,             # 文档名称
    "title_tks": str,             # 标题分词
    "important_kwd": List[str],   # 重要关键词
    "important_tks": str,         # 重要关键词分词
    "question_kwd": List[str],    # 问题关键词
    "question_tks": str,          # 问题分词
    "img_id": str,                # 图片ID（如果有图片）
    
    # === 可选字段 ===
    "create_time": str,           # 创建时间 "YYYY-MM-DD HH:mm:ss"
    "create_timestamp_flt": float, # 创建时间戳
    "position_int": List[int],     # 位置信息（如页码）
    "pagerank_fea": int,          # PageRank特征
    "weight_flt": float,          # 权重
}


def create_chunk_data(
    chunk_id: str,
    doc_id: str,
    kb_id: str,
    content: str,
    vector: List[float],
    doc_name: str = None,
    **kwargs
) -> Dict:
    """
    创建符合RAGFlow格式的chunk数据
    
    Args:
        chunk_id: Chunk ID
        doc_id: 文档ID
        kb_id: 知识库ID
        content: 文本内容
        vector: 向量数据
        doc_name: 文档名称
        **kwargs: 其他可选字段
    
    Returns:
        符合RAGFlow格式的chunk字典
    """
    from rag.nlp import rag_tokenizer
    
    vector_dim = len(vector)
    
    chunk = {
        "id": chunk_id,
        "doc_id": doc_id,
        "kb_id": kb_id,
        "content_with_weight": content,
        "content_ltks": " ".join(rag_tokenizer.tokenize(content)),
        f"q_{vector_dim}_vec": vector,
        "available_int": 1,
        **kwargs
    }
    
    if doc_name:
        chunk["docnm_kwd"] = doc_name
        chunk["title_tks"] = " ".join(rag_tokenizer.tokenize(doc_name))
    
    return chunk
```

### 索引映射配置

使用RAGFlow的mapping配置创建索引：

```python
"""
索引创建示例
使用RAGFlow的mapping配置
"""

import json
from pathlib import Path

# 加载RAGFlow的mapping配置
def load_ragflow_mapping():
    """加载RAGFlow的索引mapping"""
    mapping_path = Path("/path/to/ragflow/conf/mapping.json")
    with open(mapping_path) as f:
        return json.load(f)

# 创建索引
def create_index_using_ragflow_format(
    es_client,
    index_name: str,
    kb_id: str,
    vector_dim: int
):
    """
    使用RAGFlow格式创建索引
    
    Args:
        es_client: Elasticsearch客户端
        index_name: 索引名称（格式：ragflow_{tenant_id}）
        kb_id: 知识库ID
        vector_dim: 向量维度
    """
    mapping = load_ragflow_mapping()
    
    # 添加向量字段（动态）
    vector_field = f"q_{vector_dim}_vec"
    mapping["mappings"]["properties"][vector_field] = {
        "type": "dense_vector",
        "dims": vector_dim,
        "index": True,
        "similarity": "cosine"
    }
    
    # 创建索引
    es_client.indices.create(
        index=f"{index_name}_{kb_id}",
        body=mapping
    )
```

### 优势

✅ **完全独立**：你的系统和RAGFlow完全解耦  
✅ **数据自治**：数据格式由你控制  
✅ **灵活扩展**：可以自定义扩展字段  
✅ **协议标准**：只遵循数据格式协议  

---

## 对比总结

| 方案 | 解耦程度 | 实现复杂度 | 性能 | 适用场景 |
|------|---------|-----------|------|----------|
| **方案一：HTTP API** | ⭐⭐⭐⭐⭐ | ⭐⭐ | ⭐⭐⭐ | 大型分布式系统，多语言调用 |
| **方案二：模块依赖** | ⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ | Python系统，需要直接调用 |
| **方案三：数据协议** | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | 需要完全控制数据流 |

## 推荐方案

对于**大型工程系统**，推荐使用 **方案一（HTTP API）**：

1. **完全解耦**：不需要在你的项目中安装RAGFlow
2. **独立部署**：检索服务可以独立扩展和优化
3. **版本隔离**：RAGFlow升级不影响你的系统
4. **易于测试**：可以mock HTTP接口
5. **多语言支持**：任何语言都可以调用

## 部署建议

### Docker部署检索服务

```dockerfile
# Dockerfile.retrieval
FROM python:3.11-slim

WORKDIR /app

# 只安装必要的依赖
COPY rag/ /app/rag/
COPY common/ /app/common/
COPY conf/ /app/conf/
COPY app_rag_api.py /app/
COPY requirements-retrieval.txt /app/

RUN pip install -r requirements-retrieval.txt

EXPOSE 9999

CMD ["python", "app_rag_api.py"]
```

### docker-compose示例

```yaml
version: '3.8'

services:
  ragflow-retrieval:
    build:
      context: .
      dockerfile: Dockerfile.retrieval
    ports:
      - "9999:9999"
    environment:
      - DOC_ENGINE=elasticsearch
      - ES_HOSTS=http://elasticsearch:9200
      - EMBEDDING_MODEL=text-embedding-3-large
      - EMBEDDING_API_KEY=${EMBEDDING_API_KEY}
    depends_on:
      - elasticsearch
  
  elasticsearch:
    image: docker.elastic.co/elasticsearch/elasticsearch:8.12.0
    ports:
      - "9200:9200"
    environment:
      - discovery.type=single-node
      - xpack.security.enabled=false
```

---

## 数据同步建议

如果你的系统需要将数据同步到RAGFlow的检索索引：

1. **批量写入**：定期批量同步chunk数据
2. **增量更新**：只同步变更的数据
3. **格式转换**：确保数据格式符合RAGFlow要求
4. **索引管理**：自动创建和更新索引

---

## 常见问题

### Q: 可以只使用RAGFlow的检索算法，不存储数据吗？

A: 可以。你可以在你的ES/Infinity中创建符合RAGFlow格式的索引，然后调用检索服务。检索服务不需要知道数据来源。

### Q: 如何自定义分词器？

A: RAGFlow使用 `rag_tokenizer`，如果你需要自定义，可以：
1. 实现相同接口的tokenizer
2. 或者在数据写入前进行分词，直接写入分词结果

### Q: 检索性能如何优化？

A: 
1. 调整向量索引参数（HNSW的M和ef_construction）
2. 使用Infinity代替Elasticsearch（通常更快）
3. 调整top_k参数，减少候选数量
4. 使用rerank模型提高精度

---

## 总结

对于大型工程系统，**推荐使用HTTP API方案**，实现完全解耦，同时保持灵活性和可扩展性。

