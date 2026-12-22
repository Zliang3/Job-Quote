from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.routing import APIRouter
from pydantic import BaseModel, HttpUrl
from typing import Optional
import os
from dotenv import load_dotenv

load_dotenv()

from ingester import DocumentIngester
from store import VectorStore
from support_ai import SupportAI
from rfp_ai import RfpAI

app = FastAPI(title="Doc Intelligence Platform", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

store = VectorStore()
ingester = DocumentIngester()
support_ai = SupportAI(store)
rfp_ai = RfpAI(store)

api = APIRouter(prefix="/api")


class IngestRequest(BaseModel):
    url: str
    collection_name: str = "docs"
    max_pages: int = 50


class SupportRequest(BaseModel):
    question: str
    collection_name: str = "docs"


class RfpRequest(BaseModel):
    questions_text: str
    collection_name: str = "docs"


@api.get("/health")
def health():
    return {"status": "ok"}


@api.get("/collections")
def list_collections():
    return {"collections": store.list_collections()}


@api.delete("/collections/{name}")
def delete_collection(name: str):
    store.delete_collection(name)
    return {"message": f"Collection '{name}' deleted"}


@api.post("/ingest")
def ingest(request: IngestRequest):
    chunks = ingester.ingest(request.url, max_pages=request.max_pages)
    if not chunks:
        raise HTTPException(status_code=422, detail="No content could be extracted from the provided URL.")
    store.add_documents(chunks, collection_name=request.collection_name)
    return {
        "message": f"Successfully ingested {len(chunks)} chunks",
        "chunks_stored": len(chunks),
        "collection": request.collection_name,
    }


@api.get("/search")
def search(query: str, collection_name: str = "docs", n_results: int = 5):
    results = store.search(query, collection_name=collection_name, n_results=n_results)
    return {"results": results, "count": len(results)}


@api.post("/support")
def support(request: SupportRequest):
    return support_ai.answer(request.question, collection_name=request.collection_name)


@api.post("/rfp")
def rfp(request: RfpRequest):
    return rfp_ai.answer(request.questions_text, collection_name=request.collection_name)


app.include_router(api)

frontend_dir = os.path.join(os.path.dirname(__file__), "..", "frontend")
if os.path.isdir(frontend_dir):
    app.mount("/", StaticFiles(directory=frontend_dir, html=True), name="frontend")
