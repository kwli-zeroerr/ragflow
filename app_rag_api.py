import os
from typing import List, Optional, Union

from fastapi import FastAPI, Query
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

# Core RAGflow components
# Delay heavy imports to runtime to avoid pulling full dependency tree at startup


class RetrieveReq(BaseModel):
    question: str
    tenant_ids: Union[List[str], str]
    kb_ids: List[str]
    page: int = 1
    page_size: int = 10
    similarity_threshold: float = 0.2
    vector_similarity_weight: float = 0.7
    top: int = 1024
    doc_ids: Optional[List[str]] = None
    highlight: bool = True
    rank_feature: Optional[dict] = {"pagerank_flt": 10}
    rerank: bool = False


def create_dependencies():
    # Choose doc engine
    from importlib import import_module
    # Patch doc engine settings from environment (so we can map ES port 1200)
    try:
        _patch_doc_engine_settings()
    except Exception:
        pass
    doc_engine = os.getenv("DOC_ENGINE", "elasticsearch").lower()
    if doc_engine == "opensearch":
        _OSConnection = getattr(import_module("rag.utils.opensearch_conn"), "OSConnection")
        data_store = _OSConnection()
    else:
        _ESConnection = getattr(import_module("rag.utils.es_conn"), "ESConnection")
        data_store = _ESConnection()

    # Minimal embedder (switchable via env)
    emb_provider = os.getenv("EMBEDDING_PROVIDER", "OpenAI")
    emb_model = os.getenv("EMBEDDING_MODEL", "text-embedding-3-large")
    emb_base_url = os.getenv("EMBEDDING_BASE_URL", "https://api.openai.com/v1")
    emb_api_key = os.getenv("EMBEDDING_API_KEY", "")

    # Currently wiring OpenAI-compatible embedder; extend if needed
    OpenAIEmbed = getattr(import_module("rag.llm.embedding_model"), "OpenAIEmbed")
    embedder = OpenAIEmbed(key=emb_api_key, model_name=emb_model, base_url=emb_base_url)

    Dealer = getattr(import_module("rag.nlp.search"), "Dealer")
    dealer = Dealer(data_store)
    return dealer, embedder


app = FastAPI(title="RAGFlow API", version="0.1.0")
# Open CORS for quick integration (adjust in production)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
# Lazy dependencies to allow server start even if ES/OS or embedding is not ready
dealer = None
embedder = None


def ensure_dependencies():
    global dealer, embedder
    if dealer is None or embedder is None:
        dealer, embedder = create_dependencies()
    return dealer, embedder


@app.get("/rag/health")
def health():
    # Pure application liveness (does not touch ES/OS)
    return {"status": "ok", "service": "rag-api", "version": "0.1.0"}


@app.get("/")
def root():
    return {
        "service": "rag-api",
        "version": "0.1.0",
        "endpoints": [
            "/rag/health",
            "/rag/engine_health",
            "/rag/retrieve",
            "/rag/retrieve/example",
        ],
    }


@app.get("/rag/engine_health")
def engine_health():
    try:
        # Check ES/OS health separately to avoid blocking /rag/health
        doc_engine = os.getenv("DOC_ENGINE", "elasticsearch").lower()
        from importlib import import_module
        hs = None
        try:
            _patch_doc_engine_settings()
            if doc_engine == "opensearch":
                _OSConnection = getattr(import_module("rag.utils.opensearch_conn"), "OSConnection")
                hs = _OSConnection().health()
            else:
                _ESConnection = getattr(import_module("rag.utils.es_conn"), "ESConnection")
                hs = _ESConnection().health()
            return {"status": "ok", "engine": hs}
        except Exception as e:
            return {"status": "degraded", "error": str(e), "engine": hs}
    except Exception as e:
        return {"status": "degraded", "error": str(e)}


@app.post("/rag/retrieve")
def retrieve(req: RetrieveReq):
    rerank_mdl = None  # Wire a reranker from rag.llm.rerank_model if needed
    try:
        d, emb = ensure_dependencies()
    except Exception as e:
        return {"status": "degraded", "error": f"Init dependencies failed: {e}"}

    return d.retrieval(
        question=req.question,
        embd_mdl=emb,
        tenant_ids=req.tenant_ids,
        kb_ids=req.kb_ids,
        page=req.page,
        page_size=req.page_size,
        similarity_threshold=req.similarity_threshold,
        vector_similarity_weight=req.vector_similarity_weight,
        top=req.top,
        doc_ids=req.doc_ids,
        aggs=True,
        rerank_mdl=rerank_mdl if req.rerank else None,
        highlight=req.highlight,
        rank_feature=req.rank_feature,
    )


@app.get("/rag/retrieve/example")
def retrieve_example(
    question: str = Query(..., description="Query text"),
    tenant_id: str = Query("dev", description="Tenant id"),
    kb_id: str = Query("kb_1", description="Knowledge base id"),
    page: int = 1,
    page_size: int = 5,
    similarity_threshold: float = 0.25,
    vector_similarity_weight: float = 0.7,
    top: int = 512,
    highlight: bool = True,
):
    req = RetrieveReq(
        question=question,
        tenant_ids=[tenant_id],
        kb_ids=[kb_id],
        page=page,
        page_size=page_size,
        similarity_threshold=similarity_threshold,
        vector_similarity_weight=vector_similarity_weight,
        top=top,
        highlight=highlight,
    )
    return retrieve(req)


def _patch_doc_engine_settings():
    """Override doc engine hosts/creds from environment.
    Environment variables:
      ES_HOSTS, ES_USERNAME, ES_PASSWORD
      OS_HOSTS, OS_USERNAME, OS_PASSWORD
    """
    from importlib import import_module
    s = import_module("rag.settings")
    # Prefer explicit env, else fallback to common host mapping in your compose (127.0.0.1:1200)
    es_hosts = os.getenv("ES_HOSTS") or os.getenv("DEFAULT_ES_HOSTS", "http://127.0.0.1:1200")
    if es_hosts:
        try:
            s.ES["hosts"] = es_hosts
        except Exception:
            pass
    es_user = os.getenv("ES_USERNAME")
    if es_user is not None:
        try:
            s.ES["username"] = es_user
        except Exception:
            pass
    es_pass = os.getenv("ES_PASSWORD")
    if es_pass is not None:
        try:
            s.ES["password"] = es_pass
        except Exception:
            pass

    os_hosts = os.getenv("OS_HOSTS")
    if os_hosts:
        try:
            s.OS["hosts"] = os_hosts
        except Exception:
            pass
    os_user = os.getenv("OS_USERNAME")
    if os_user is not None:
        try:
            s.OS["username"] = os_user
        except Exception:
            pass
    os_pass = os.getenv("OS_PASSWORD")
    if os_pass is not None:
        try:
            s.OS["password"] = os_pass
        except Exception:
            pass


if __name__ == "__main__":
    import uvicorn

    host = os.getenv("RAG_API_HOST", "0.0.0.0")
    port = int(os.getenv("RAG_API_PORT", "9999"))
    uvicorn.run("app_rag_api:app", host=host, port=port, reload=True)


