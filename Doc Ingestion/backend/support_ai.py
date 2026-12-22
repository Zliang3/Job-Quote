from openai import OpenAI
import os
from store import VectorStore


class SupportAI:
    def __init__(self, store: VectorStore):
        self.store = store
        self.client = OpenAI(
            base_url=os.environ.get("LLM_BASE_URL", "https://api.groq.com/openai/v1"),
            api_key=os.environ.get("LLM_API_KEY", ""),
        )
        self.model = os.environ.get("LLM_MODEL", "llama-3.3-70b-versatile")

    def answer(self, question: str, collection_name: str = "docs") -> dict:
        results = self.store.search(question, collection_name=collection_name, n_results=6)

        if not results:
            return {
                "answer": "No documentation has been ingested yet. Please ingest documentation first.",
                "sources": [],
                "context_chunks": 0,
            }

        context_blocks = []
        for r in results:
            context_blocks.append(
                f"[Source: {r['metadata']['title']}]\n[URL: {r['metadata']['url']}]\n{r['text']}"
            )
        context = "\n\n---\n\n".join(context_blocks)
        sources = list(dict.fromkeys(r["metadata"]["url"] for r in results))

        response = self.client.chat.completions.create(
            model=self.model,
            messages=[
                {
                    "role": "system",
                    "content": (
                        "You are an expert technical support engineer. Use the provided documentation "
                        "as your primary source, but also apply your technical reasoning and domain "
                        "expertise to give the most helpful answer possible. Synthesize across "
                        "multiple doc sections when relevant. Explain the why behind steps, not just "
                        "the steps. Anticipate likely follow-up questions and address them. Use "
                        "numbered steps for procedures and code blocks for commands or config. If "
                        "something isn't explicitly in the docs but can be reasonably inferred, "
                        "say so. Be thorough but concise."
                    ),
                },
                {
                    "role": "user",
                    "content": f"Documentation:\n{context}\n\nQuestion: {question}",
                },
            ],
            max_tokens=1500,
        )

        return {
            "answer": response.choices[0].message.content,
            "sources": sources,
            "context_chunks": len(results),
        }
