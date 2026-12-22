from openai import OpenAI
import os
import re
from store import VectorStore


class RfpAI:
    def __init__(self, store: VectorStore):
        self.store = store
        self.client = OpenAI(
            base_url=os.environ.get("LLM_BASE_URL", "https://api.groq.com/openai/v1"),
            api_key=os.environ.get("LLM_API_KEY", ""),
        )
        self.model = os.environ.get("LLM_MODEL", "llama-3.3-70b-versatile")

    def answer(self, questions_text: str, collection_name: str = "docs") -> dict:
        questions = self._parse_questions(questions_text)
        if not questions:
            return {
                "error": "No questions found. Paste one question per line.",
                "response": "",
                "questions_answered": 0,
                "sources": [],
            }

        seen_urls: set[str] = set()
        all_chunks: list[dict] = []

        for q in questions[:20]:
            for chunk in self.store.search(q, collection_name=collection_name, n_results=4):
                if chunk["metadata"]["url"] not in seen_urls:
                    seen_urls.add(chunk["metadata"]["url"])
                    all_chunks.append(chunk)

        if not all_chunks:
            return {
                "error": "No documentation found. Please ingest documentation first.",
                "response": "",
                "questions_answered": 0,
                "sources": [],
            }

        context = "\n\n---\n\n".join(
            f"[{c['metadata']['title']}]\n{c['text']}" for c in all_chunks[:20]
        )
        numbered = "\n".join(f"{i+1}. {q}" for i, q in enumerate(questions[:20]))

        response = self.client.chat.completions.create(
            model=self.model,
            messages=[
                {
                    "role": "system",
                    "content": (
                        "You are a senior solutions engineer completing an RFP/RFI response. "
                        "Answer each question accurately and professionally using the provided "
                        "product documentation. Write responses that a procurement or technical "
                        "evaluation team would find complete and credible. Be specific — reference "
                        "features, capabilities, and technical details from the docs. If a question "
                        "isn't addressed by the documentation, say so clearly rather than guessing. "
                        "Format your response using ## Q1, ## Q2, etc. as headers, with the answer below each."
                    ),
                },
                {
                    "role": "user",
                    "content": f"Product Documentation:\n{context}\n\nRFP Questions:\n{numbered}",
                },
            ],
            max_tokens=3000,
        )

        return {
            "response": response.choices[0].message.content,
            "questions_answered": len(questions[:20]),
            "sources": list(seen_urls),
        }

    def _parse_questions(self, text: str) -> list[str]:
        questions = []
        for line in text.strip().splitlines():
            line = line.strip()
            if not line:
                continue
            line = re.sub(r'^[QqNn]?\d+[\.\)\:]\s*', '', line)
            if len(line) > 5:
                questions.append(line)
        return questions
