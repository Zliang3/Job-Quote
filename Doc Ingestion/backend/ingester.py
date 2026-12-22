import requests
from bs4 import BeautifulSoup
from urllib.parse import urljoin, urlparse
import trafilatura
from typing import Optional


class DocumentIngester:
    def __init__(self):
        self.session = requests.Session()
        self.session.headers.update({"User-Agent": "DocIntelligenceBot/1.0 (documentation indexer)"})

    def ingest(self, url: str, max_pages: int = 50) -> list[dict]:
        if self._is_sitemap(url):
            pages = self._parse_sitemap(url, max_pages)
        elif self._is_mediawiki(url):
            pages = self._ingest_mediawiki(url, max_pages)
        else:
            pages = self._crawl(url, max_pages)

        chunks = []
        for page_url, title, content in pages:
            if content and len(content.split()) > 10:
                chunks.extend(self._chunk_text(content, page_url, title))

        return chunks

    # ── Detection ──────────────────────────────────────────────────────────────

    def _is_sitemap(self, url: str) -> bool:
        return "sitemap" in url.lower() or url.endswith(".xml")

    def _is_mediawiki(self, url: str) -> bool:
        base = self._base_url(url)
        try:
            r = self.session.get(
                f"{base}/api.php",
                params={"action": "query", "meta": "siteinfo", "format": "json"},
                timeout=8,
            )
            return r.status_code == 200 and "query" in r.json()
        except Exception:
            return False

    def _base_url(self, url: str) -> str:
        p = urlparse(url)
        return f"{p.scheme}://{p.netloc}"

    # ── MediaWiki API ──────────────────────────────────────────────────────────

    def _article_title_from_url(self, url: str) -> Optional[str]:
        """Extract article title from /wiki/Title or /w/Title URLs."""
        path = urlparse(url).path
        for prefix in ("/wiki/", "/w/"):
            if prefix in path:
                return path.split(prefix, 1)[1].replace("_", " ")
        return None

    def _ingest_mediawiki(self, url: str, max_pages: int) -> list[tuple]:
        base = self._base_url(url)
        api = f"{base}/api.php"
        start_title = self._article_title_from_url(url)

        if start_title:
            # Start from the given article and follow its internal links
            titles = self._mediawiki_linked_titles(api, start_title, max_pages)
        else:
            # Fallback: allpages with a minimum size to skip stubs (1000 bytes ≈ ~150 words)
            titles = self._mediawiki_allpages(api, max_pages, apminsize=1000)

        return self._mediawiki_fetch_content(api, base, titles)

    def _mediawiki_linked_titles(self, api: str, start_title: str, max_pages: int) -> list[str]:
        """Collect the start article + all articles it links to."""
        titles = [start_title]
        r = self.session.get(
            api,
            params={
                "action": "query",
                "prop": "links",
                "titles": start_title,
                "pllimit": max_pages - 1,
                "plnamespace": 0,
                "format": "json",
            },
            timeout=15,
        )
        for page_data in r.json()["query"]["pages"].values():
            for link in page_data.get("links", []):
                if link["title"] not in titles:
                    titles.append(link["title"])
        return titles[:max_pages]

    def _mediawiki_allpages(self, api: str, max_pages: int, apminsize: int = 1000) -> list[str]:
        """List pages alphabetically, skipping stubs below apminsize bytes."""
        titles = []
        params: dict = {
            "action": "query",
            "list": "allpages",
            "aplimit": 50,
            "apnamespace": 0,
            "apminsize": apminsize,
            "format": "json",
        }
        while len(titles) < max_pages:
            r = self.session.get(api, params=params, timeout=15)
            data = r.json()
            titles.extend(p["title"] for p in data["query"]["allpages"])
            if "continue" not in data or len(titles) >= max_pages:
                break
            params["apcontinue"] = data["continue"]["apcontinue"]
        return titles[:max_pages]

    def _mediawiki_fetch_content(self, api: str, base: str, titles: list[str]) -> list[tuple]:
        """Fetch plain-text extracts one page at a time (batch mode silently drops content)."""
        pages = []
        for title in titles:
            r = self.session.get(
                api,
                params={
                    "action": "query",
                    "prop": "extracts",
                    "titles": title,
                    "explaintext": True,
                    "exsectionformat": "plain",
                    "format": "json",
                },
                timeout=15,
            )
            page_data = next(iter(r.json()["query"]["pages"].values()))
            extract = page_data.get("extract", "")
            if extract and len(extract.split()) > 30:
                page_url = f"{base}/wiki/{title.replace(' ', '_')}"
                pages.append((page_url, title, extract))
        return pages

    # ── Sitemap ────────────────────────────────────────────────────────────────

    def _parse_sitemap(self, url: str, max_pages: int) -> list[tuple]:
        response = self.session.get(url, timeout=15)
        soup = BeautifulSoup(response.content, "lxml-xml")
        urls = [loc.text.strip() for loc in soup.find_all("loc")][:max_pages]
        pages = []
        for page_url in urls:
            title, content = self._fetch_page(page_url)
            if content:
                pages.append((page_url, title, content))
        return pages

    # ── Generic crawl ──────────────────────────────────────────────────────────

    def _crawl(self, start_url: str, max_pages: int) -> list[tuple]:
        base_domain = urlparse(start_url).netloc
        visited: set[str] = set()
        pages = []

        # Always fetch and include the seed URL first, regardless of content length
        visited.add(start_url)
        seed_response = self._get(start_url)
        to_visit = []
        if seed_response:
            title, content = self._extract(seed_response)
            pages.append((seed_response.url, title, content or ""))
            for link in self._extract_links(seed_response, seed_response.url, base_domain):
                if link not in visited:
                    to_visit.append(link)

        while to_visit and len(visited) < max_pages:
            url = to_visit.pop(0)
            if url in visited:
                continue
            visited.add(url)

            response = self._get(url)
            if not response:
                continue

            title, content = self._extract(response)
            if content:
                pages.append((response.url, title, content))

            for link in self._extract_links(response, response.url, base_domain):
                if link not in visited:
                    to_visit.append(link)

        return pages

    def _fetch_page(self, url: str) -> tuple[str, str]:
        response = self._get(url)
        if not response:
            return url, ""
        return self._extract(response)

    def _get(self, url: str) -> Optional[requests.Response]:
        try:
            r = self.session.get(url, timeout=15)
            return r if r.status_code == 200 else None
        except Exception:
            return None

    def _extract(self, response: requests.Response) -> tuple[str, str]:
        # trafilatura for clean extraction
        content = trafilatura.extract(response.text, include_links=False, include_tables=True)

        # Fallback: MediaWiki main content div
        if not content:
            soup = BeautifulSoup(response.text, "html.parser")
            mw = soup.find(id="mw-content-text")
            if mw:
                content = mw.get_text(separator=" ", strip=True)

        # Last resort: strip all tags
        if not content:
            soup = BeautifulSoup(response.text, "html.parser")
            content = soup.get_text(separator=" ", strip=True)

        soup = BeautifulSoup(response.text, "html.parser")
        title = soup.title.string.strip() if soup.title and soup.title.string else response.url
        return title, content or ""

    def _extract_links(self, response: requests.Response, base_url: str, base_domain: str) -> list[str]:
        soup = BeautifulSoup(response.text, "html.parser")
        links = []
        for a in soup.find_all("a", href=True):
            href = urljoin(base_url, a["href"])
            parsed = urlparse(href)
            if parsed.netloc == base_domain and parsed.scheme in ("http", "https"):
                clean = f"{parsed.scheme}://{parsed.netloc}{parsed.path}".rstrip("/")
                links.append(clean)
        return links

    # ── Chunking ───────────────────────────────────────────────────────────────

    def _chunk_text(self, text: str, url: str, title: str, chunk_size: int = 150, overlap: int = 30) -> list[dict]:
        words = text.split()
        chunks = []
        i = 0
        while i < len(words):
            chunk_words = words[i : i + chunk_size]
            if len(chunk_words) >= 20:
                chunks.append({
                    "text": " ".join(chunk_words),
                    "metadata": {"url": url, "title": title, "chunk_index": len(chunks)},
                })
            i += chunk_size - overlap
        return chunks
