from openai import OpenAI
import os
from typing import Optional
from store import VectorStore


class SalesAI:
    def __init__(self, store: VectorStore):
        self.store = store
        self.client = OpenAI(
            base_url=os.environ.get("LLM_BASE_URL", "https://api.groq.com/openai/v1"),
            api_key=os.environ.get("LLM_API_KEY", ""),
        )
        self.model = os.environ.get("LLM_MODEL", "llama-3.3-70b-versatile")

    def pitch(
        self,
        industry: str,
        use_case: str,
        company_name: Optional[str] = None,
        collection_name: str = "docs",
    ) -> dict:
        search_queries = [
            use_case,
            f"{industry} solution",
            "key features capabilities",
            "integration API",
            "benefits outcomes results",
            "getting started setup",
        ]

        seen_urls: set[str] = set()
        relevant_chunks: list[dict] = []
        for query in search_queries:
            for r in self.store.search(query, collection_name=collection_name, n_results=3):
                if r["metadata"]["url"] not in seen_urls:
                    seen_urls.add(r["metadata"]["url"])
                    relevant_chunks.append(r)

        if not relevant_chunks:
            return {
                "pitch": "No documentation has been ingested yet. Please ingest documentation first.",
                "sources": [],
            }

        context = "\n\n---\n\n".join(
            f"[{r['metadata']['title']}]\n{r['text']}" for r in relevant_chunks[:12]
        )

        customer_line = f"Company: {company_name}\n" if company_name else ""

        response = self.client.chat.completions.create(
            model=self.model,
            messages=[
                {
                    "role": "system",
                    "content": (
                        "You are a senior solutions engineer crafting a consultative pitch. "
                        "The documentation gives you the product's capabilities — your job is to "
                        "connect those capabilities to this customer's specific business pain points, "
                        "industry context, and use case. Lead with their problem, not the product. "
                        "Map specific features to concrete business outcomes. Draw on your knowledge "
                        "of this industry's challenges. Be confident, specific, and customer-centric."
                    ),
                },
                {
                    "role": "user",
                    "content": f"""Customer Context:
{customer_line}Industry: {industry}
Use Case: {use_case}

Product Documentation:
{context}

Write a structured pitch with these exact sections:

## Why This Fits Your Needs
## Recommended Solution
## Integration Overview
## Business Value
## Suggested Next Steps""",
                },
            ],
            max_tokens=2500,
        )

        return {
            "pitch": response.choices[0].message.content,
            "sources": list(seen_urls)[:12],
        }
