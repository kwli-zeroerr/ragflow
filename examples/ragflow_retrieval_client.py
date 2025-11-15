#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
RAGFlow检索客户端
用于大型系统解耦调用RAGFlow的检索能力

使用方法：
    # HTTP API方式（推荐）
    from ragflow_retrieval_client import RAGFlowRetrievalClient
    
    client = RAGFlowRetrievalClient("http://localhost:9999")
    result = client.retrieve(
        question="你的问题",
        tenant_ids=["tenant_1"],
        kb_ids=["kb_1"]
    )
"""

import requests
from typing import List, Dict, Any, Optional
import json


class RAGFlowRetrievalClient:
    """
    RAGFlow检索客户端
    通过HTTP API调用RAGFlow的检索能力，实现完全解耦
    """
    
    def __init__(
        self,
        base_url: str = "http://localhost:9999",
        timeout: int = 30
    ):
        """
        初始化客户端
        
        Args:
            base_url: RAGFlow检索服务的地址（默认：http://localhost:9999）
            timeout: 请求超时时间（秒）
        """
        self.base_url = base_url.rstrip('/')
        self.timeout = timeout
        self.session = requests.Session()
    
    def health_check(self) -> Dict[str, Any]:
        """
        检查服务健康状态
        
        Returns:
            {
                "status": "ok",
                "service": "rag-api",
                "version": "0.1.0"
            }
        """
        try:
            response = self.session.get(
                f"{self.base_url}/rag/health",
                timeout=self.timeout
            )
            response.raise_for_status()
            return response.json()
        except Exception as e:
            return {
                "status": "error",
                "error": str(e)
            }
    
    def engine_health(self) -> Dict[str, Any]:
        """
        检查底层引擎（Elasticsearch/Infinity）健康状态
        
        Returns:
            {
                "status": "ok",
                "engine": {
                    "type": "elasticsearch",
                    "status": "green"
                }
            }
        """
        try:
            response = self.session.get(
                f"{self.base_url}/rag/engine_health",
                timeout=self.timeout
            )
            response.raise_for_status()
            return response.json()
        except Exception as e:
            return {
                "status": "error",
                "error": str(e)
            }
    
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
        doc_ids: Optional[List[str]] = None,
        highlight: bool = True,
        rank_feature: Optional[Dict] = None,
        rerank: bool = False
    ) -> Dict[str, Any]:
        """
        执行检索
        
        Args:
            question: 查询问题
            tenant_ids: 租户ID列表（用于确定索引）
            kb_ids: 知识库ID列表（要检索的知识库）
            page: 页码（从1开始）
            page_size: 每页返回的chunk数量
            similarity_threshold: 相似度阈值（0-1），低于此值的结果会被过滤
            vector_similarity_weight: 向量相似度权重（0-1），与文本相似度融合
            top: 候选chunk数量（检索时先取top_k，然后rerank）
            doc_ids: 文档ID过滤（可选，只检索指定文档）
            highlight: 是否高亮匹配文本
            rank_feature: 排序特征（可选，如{"pagerank_flt": 10}）
            rerank: 是否使用rerank模型（需要RAGFlow配置rerank模型）
        
        Returns:
            {
                "total": int,              # 符合条件的chunk总数
                "chunks": [                # 当前页的chunk列表
                    {
                        "chunk_id": str,
                        "content_with_weight": str,
                        "doc_id": str,
                        "docnm_kwd": str,
                        "kb_id": str,
                        "similarity": float,
                        "image_id": str,
                        ...
                    },
                    ...
                ],
                "doc_aggs": {              # 文档聚合统计
                    "文档名": {
                        "doc_id": str,
                        "count": int
                    },
                    ...
                }
            }
        
        Raises:
            requests.RequestException: 请求失败时抛出
        """
        url = f"{self.base_url}/rag/retrieve"
        
        payload = {
            "question": question,
            "tenant_ids": tenant_ids if isinstance(tenant_ids, list) else [tenant_ids],
            "kb_ids": kb_ids if isinstance(kb_ids, list) else [kb_ids],
            "page": page,
            "page_size": page_size,
            "similarity_threshold": similarity_threshold,
            "vector_similarity_weight": vector_similarity_weight,
            "top": top,
            "highlight": highlight,
            "rerank": rerank
        }
        
        if doc_ids is not None:
            payload["doc_ids"] = doc_ids
        
        if rank_feature is not None:
            payload["rank_feature"] = rank_feature
        
        try:
            response = self.session.post(
                url,
                json=payload,
                timeout=self.timeout
            )
            response.raise_for_status()
            return response.json()
        except requests.RequestException as e:
            raise Exception(f"Retrieval request failed: {e}")
    
    def retrieve_simple(
        self,
        question: str,
        tenant_id: str,
        kb_id: str,
        page_size: int = 10
    ) -> List[Dict[str, Any]]:
        """
        简化的检索接口（使用默认参数）
        
        Args:
            question: 查询问题
            tenant_id: 租户ID
            kb_id: 知识库ID
            page_size: 返回的chunk数量
        
        Returns:
            Chunk列表
        """
        result = self.retrieve(
            question=question,
            tenant_ids=[tenant_id],
            kb_ids=[kb_id],
            page=1,
            page_size=page_size
        )
        return result.get("chunks", [])
    
    def close(self):
        """关闭会话"""
        self.session.close()


# 使用示例
if __name__ == "__main__":
    # 初始化客户端
    client = RAGFlowRetrievalClient("http://localhost:9999")
    
    # 健康检查
    print("=== 健康检查 ===")
    health = client.health_check()
    print(json.dumps(health, indent=2, ensure_ascii=False))
    
    engine_health = client.engine_health()
    print("\n=== 引擎健康 ===")
    print(json.dumps(engine_health, indent=2, ensure_ascii=False))
    
    # 执行检索
    print("\n=== 检索示例 ===")
    try:
        result = client.retrieve(
            question="什么是机器学习？",
            tenant_ids=["tenant_1"],
            kb_ids=["kb_1"],
            page=1,
            page_size=5,
            similarity_threshold=0.2,
            vector_similarity_weight=0.7
        )
        
        print(f"找到 {result['total']} 个相关chunks")
        print(f"当前页返回 {len(result['chunks'])} 个chunks\n")
        
        for i, chunk in enumerate(result['chunks'], 1):
            print(f"Chunk {i}:")
            print(f"  ID: {chunk.get('chunk_id')}")
            print(f"  相似度: {chunk.get('similarity', 0):.4f}")
            print(f"  内容: {chunk.get('content_with_weight', '')[:100]}...")
            print(f"  文档: {chunk.get('docnm_kwd', 'Unknown')}")
            print()
        
        # 文档统计
        if result.get('doc_aggs'):
            print("文档统计:")
            for doc_name, stats in result['doc_aggs'].items():
                print(f"  {doc_name}: {stats['count']} chunks")
    
    except Exception as e:
        print(f"检索失败: {e}")
    
    finally:
        client.close()


