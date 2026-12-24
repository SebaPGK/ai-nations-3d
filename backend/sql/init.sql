-- AI Nations 3D — PostgreSQL 16 + pgvector initialization
-- Runs automatically on first `docker compose up -d postgres`

CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE IF NOT EXISTS memories (
    id BIGSERIAL PRIMARY KEY,
    agent_id TEXT NOT NULL,
    planet_id TEXT NOT NULL,
    day INTEGER NOT NULL,
    importance INTEGER NOT NULL CHECK (importance BETWEEN 1 AND 10),
    content TEXT NOT NULL,
    tags TEXT[] NOT NULL DEFAULT '{}',
    -- 768-dim embedding matches Gemini text-embedding / lightweight local models
    embedding vector(768),
    content_tsv tsvector GENERATED ALWAYS AS (to_tsvector('english', content)) STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Hybrid RAG indexes: HNSW for fast cosine vector search + GIN for lexical BM25/FTS
CREATE INDEX IF NOT EXISTS idx_memories_agent_day ON memories (agent_id, day DESC);
CREATE INDEX IF NOT EXISTS idx_memories_embedding_hnsw
    ON memories USING hnsw (embedding vector_cosine_ops);
CREATE INDEX IF NOT EXISTS idx_memories_content_tsv
    ON memories USING gin (content_tsv);

CREATE TABLE IF NOT EXISTS llm_spend_log (
    id BIGSERIAL PRIMARY KEY,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    provider TEXT NOT NULL,
    model TEXT NOT NULL,
    agent_id TEXT,
    input_tokens INTEGER NOT NULL DEFAULT 0,
    output_tokens INTEGER NOT NULL DEFAULT 0,
    cached_tokens INTEGER NOT NULL DEFAULT 0,
    cost_usd DOUBLE PRECISION NOT NULL DEFAULT 0.0
);

CREATE INDEX IF NOT EXISTS idx_spend_recorded_at ON llm_spend_log (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_spend_provider ON llm_spend_log (provider, recorded_at DESC);
