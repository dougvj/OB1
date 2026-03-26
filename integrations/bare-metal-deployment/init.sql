-- Open Brain schema for bare metal PostgreSQL + pgvector
--
-- IMPORTANT: Change the vector dimension below to match your embedding model.
-- Common dimensions:
--   bge-m3             -> 1024
--   nomic-embed-text   -> 768
--   mxbai-embed-large  -> 1024
--   all-minilm         -> 384
--   text-embedding-3-small (OpenAI) -> 1536
--
-- To check your model's dimension, run:
--   curl -s http://your-ollama-host:11434/v1/embeddings -d '{"model":"your-model","input":"test"}' | python3 -c "import sys,json; print(len(json.load(sys.stdin)['data'][0]['embedding']))"

CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE IF NOT EXISTS thoughts (
    id BIGSERIAL PRIMARY KEY,
    content TEXT NOT NULL,
    embedding vector(1024),
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thoughts_created_at ON thoughts (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_thoughts_metadata ON thoughts USING GIN (metadata);
CREATE INDEX IF NOT EXISTS idx_thoughts_embedding ON thoughts USING hnsw (embedding vector_cosine_ops);

-- match_thoughts function for vector similarity search
CREATE OR REPLACE FUNCTION match_thoughts(
    query_embedding vector(1024),
    match_threshold FLOAT DEFAULT 0.5,
    match_count INT DEFAULT 10,
    filter JSONB DEFAULT '{}'::jsonb
)
RETURNS TABLE (
    id BIGINT,
    content TEXT,
    metadata JSONB,
    similarity FLOAT,
    created_at TIMESTAMP WITH TIME ZONE
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        t.id,
        t.content,
        t.metadata,
        (1 - (t.embedding <=> query_embedding))::FLOAT AS similarity,
        t.created_at
    FROM thoughts t
    WHERE 1 - (t.embedding <=> query_embedding) >= match_threshold
    ORDER BY t.embedding <=> query_embedding
    LIMIT match_count;
END;
$$;
