"""Hybrid RAG memory scoring (semantic cosine + lexical overlap + recency + importance).

In production (PostgreSQL + pgvector, see backend/sql/init.sql), candidate memories are
fetched via hybrid SQL (HNSW vector_cosine_ops + GIN tsvector) and reranked with the exact
scoring logic you implement below.
"""

import math
import re

from app.schemas import MemoryRecord, ScoredMemory

TOKEN_RE = re.compile(r"[a-z0-9]+")

# Reference PostgreSQL + pgvector hybrid retrieval query (used once Docker Postgres is live)
HYBRID_MEMORY_SQL = """
SELECT
    id,
    agent_id,
    planet_id,
    day,
    importance,
    content,
    tags,
    1.0 - (embedding <=> $2::vector) AS semantic_score,
    ts_rank_cd(content_tsv, plainto_tsquery('english', $3)) AS lexical_score
FROM memories
WHERE agent_id = $1
ORDER BY
    0.40 * GREATEST(0.0, 1.0 - (embedding <=> $2::vector))
  + 0.25 * LEAST(1.0, ts_rank_cd(content_tsv, plainto_tsquery('english', $3)))
  + 0.20 * EXP(-GREATEST(0, $4 - day) / 3.0)
  + 0.15 * (importance / 10.0) DESC
LIMIT $5;
"""


def keyword_overlap_score(query_text: str, content: str) -> float:
    """Lightweight lexical overlap score in [0.0, 1.0] (mirrors BM25/ts_rank in unit tests)."""
    query_tokens = set(TOKEN_RE.findall(query_text.lower()))
    if not query_tokens:
        return 0.0
    content_tokens = set(TOKEN_RE.findall(content.lower()))
    return len(query_tokens & content_tokens) / len(query_tokens)


def cosine_similarity(a: list[float], b: list[float]) -> float:
    """Return cosine similarity between vectors a and b in [-1.0, 1.0].

    TODO(sebastian) — Milestone 1, Task 2a (see docs/MILESTONE_1_GUIDE.md):
    - Raise ValueError if len(a) != len(b) or if vectors are empty.
    - Return 0.0 if either vector has L2 norm == 0.0.
    - Otherwise return dot(a, b) / (norm(a) * norm(b)).
    """
    if len(a) == 0:
        raise ValueError(
            "Vector a is empty!"
        )
    if len(b) == 0:
        raise ValueError(
            "Vector b is empty!"
        )
    if len(a) != len(b):
        raise ValueError(
            "Vectors are not of the same length!"
        )
    
    # Return 0.0 if either vector has L2 norm == 0.0
    norm_a = math.sqrt(sum([x**2 for x in a]))
    norm_b = math.sqrt(sum([x**2 for x in b]))
    if norm_a == 0 or norm_b == 0:
        return 0.0
    
    dot = sum(x * y for x, y in zip(a, b, strict=True))
    return dot / (norm_a * norm_b)


def rank_memories(
    memories: list[MemoryRecord],
    *,
    agent_id: str,
    query_text: str,
    query_embedding: list[float],
    current_day: int,
    limit: int = 5,
) -> list[ScoredMemory]:
    """Filter and rerank episodic memories for an agent using hybrid RAG scoring.

    TODO(sebastian) — Milestone 1, Task 2b (see docs/MILESTONE_1_GUIDE.md):
    For every memory where mem.agent_id == agent_id:
      - semantic = max(0.0, cosine_similarity(query_embedding, mem.embedding))
      - lexical = keyword_overlap_score(query_text, mem.content)
      - recency = math.exp(-max(0, current_day - mem.day) / 3.0)
      - importance = mem.importance / 10.0
      - score = 0.40 * semantic + 0.25 * lexical + 0.20 * recency + 0.15 * importance
    Sort descending by score and return top `limit` ScoredMemory objects.
    """
    
    scores: list[ScoredMemory] = []
    for memory in memories:
        if memory.agent_id == agent_id:
            semantic = max(0.0, cosine_similarity(query_embedding, memory.embedding))
            lexical = keyword_overlap_score(query_text, memory.content)
            recency = math.exp(-max(0, current_day - memory.day) / 3.0)
            importance = memory.importance / 10.0
            score = 0.40 * semantic + 0.25 * lexical + 0.20 * recency + 0.15 * importance
            
            scored_memory  = ScoredMemory(
                memory = memory,
                semantic = semantic,
                lexical = lexical,
                recency = recency,
                importance = importance,
                score = score
            )
            
            scores.append(scored_memory)
    
    scores.sort(key=lambda item: item.score, reverse=True)
    return scores[:limit]
