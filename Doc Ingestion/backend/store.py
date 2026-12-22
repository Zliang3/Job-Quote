import chromadb
import os


class VectorStore:
    def __init__(self, persist_dir: str = "./chroma_db"):
        self.client = chromadb.PersistentClient(path=persist_dir)

    def _collection(self, name: str):
        return self.client.get_or_create_collection(name=name)

    def add_documents(self, chunks: list[dict], collection_name: str = "docs") -> None:
        collection = self._collection(collection_name)
        ids = [f"{collection_name}_{i}_{abs(hash(c['text']))}" for i, c in enumerate(chunks)]
        texts = [c["text"] for c in chunks]
        metadatas = [c["metadata"] for c in chunks]

        batch_size = 100
        for i in range(0, len(chunks), batch_size):
            collection.upsert(
                ids=ids[i : i + batch_size],
                documents=texts[i : i + batch_size],
                metadatas=metadatas[i : i + batch_size],
            )

    def search(self, query: str, collection_name: str = "docs", n_results: int = 5) -> list[dict]:
        collection = self._collection(collection_name)
        count = collection.count()
        if count == 0:
            return []

        results = collection.query(query_texts=[query], n_results=min(n_results, count))
        return [
            {"text": doc, "metadata": meta, "distance": dist}
            for doc, meta, dist in zip(
                results["documents"][0],
                results["metadatas"][0],
                results["distances"][0],
            )
        ]

    def list_collections(self) -> list[dict]:
        return [
            {"name": c.name, "count": c.count()}
            for c in self.client.list_collections()
        ]

    def delete_collection(self, name: str) -> None:
        self.client.delete_collection(name)
