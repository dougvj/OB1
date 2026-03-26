# Bare Metal Self-Hosted Deployment

<div align="center">

![Community Contribution](https://img.shields.io/badge/OB1_COMMUNITY-Approved_Contribution-2ea44f?style=for-the-badge&logo=github)

</div>

> Deploy Open Brain on bare metal with PostgreSQL + pgvector and a local LLM (Ollama) for embeddings and metadata extraction. No cloud dependencies — everything runs on your own hardware.

## What It Does

This integration provides a standalone MCP server that connects directly to PostgreSQL instead of Supabase. Your thoughts database, embeddings, and MCP endpoint all run on your own machine. Any MCP-compatible AI client (Claude, ChatGPT, Cursor, OpenClaw, etc.) can connect to it.

## Prerequisites

- Linux server (tested on Arch Linux, should work on any distro)
- PostgreSQL 15+ with pgvector extension
- Deno runtime
- Ollama with an embedding model (bge-m3, nomic-embed-text, etc.) and a chat model (llama3, etc.)
- `sudo` access for package installation and systemd services

## AI-Assisted Setup

Point your AI coding tool at this directory and tell it:

**"Read `README.md` and walk me through deploying Open Brain on bare metal step by step."**

The steps below are designed to be executed one at a time with your AI's help.

## Credential Tracker

Copy this block into a text editor and fill it in as you go.

```text
BARE METAL DEPLOYMENT -- CREDENTIAL TRACKER
---------------------------------------------

POSTGRESQL
  Host:                  127.0.0.1
  Port:                  5432
  Database:              openbrain
  User:                  openbrain
  Password:              ____________

OLLAMA
  Embedding API base:    http://<ollama-host>:11434/v1
  Embedding model:       bge-m3
  Chat model:            llama3

MCP SERVER
  Access key:            ____________
  Port:                  8000

---------------------------------------------
```

## Step-by-Step Deployment

### Step 1: Install PostgreSQL

**Arch Linux:**
```bash
sudo pacman -S --noconfirm postgresql
```

**Debian/Ubuntu:**
```bash
sudo apt install -y postgresql postgresql-contrib
```

### Step 2: Initialize and start PostgreSQL

```bash
sudo -u postgres initdb -D /var/lib/postgres/data
sudo systemctl enable --now postgresql
```

> On Debian/Ubuntu, `initdb` runs automatically during install. Skip the first command.

### Step 3: Install pgvector

**Arch Linux (AUR):**
```bash
yay -S --noconfirm pgvector
```

**From source (any distro):**
```bash
cd /tmp && git clone --branch v0.8.2 https://github.com/pgvector/pgvector.git
cd pgvector && make && sudo make install
```

> If the build fails on `clang` / bitcode errors, install `clang` or use a package manager build. The `.so` file is all that's needed — bitcode is optional for JIT.

### Step 4: Create the database and user

Choose a strong password and record it in your credential tracker.

```bash
sudo -u postgres psql \
  -c "CREATE USER openbrain WITH PASSWORD '<your-password>';" \
  -c "CREATE DATABASE openbrain OWNER openbrain;"
```

### Step 5: Create the schema

```bash
sudo -u postgres psql -d openbrain -f init.sql
```

Then grant table access to the `openbrain` user:

```bash
sudo -u postgres psql -d openbrain \
  -c "GRANT ALL ON ALL TABLES IN SCHEMA public TO openbrain;" \
  -c "GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO openbrain;" \
  -c "GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO openbrain;"
```

### Step 6: Install Deno

**Arch Linux:**
```bash
sudo pacman -S --noconfirm deno
```

**Other distros:**
```bash
curl -fsSL https://deno.land/install.sh | sh
```

### Step 7: Install Ollama and pull models

If you don't already have Ollama running:

```bash
# Install (Arch)
sudo pacman -S --noconfirm ollama
sudo systemctl enable --now ollama

# Or install (any distro)
curl -fsSL https://ollama.com/install.sh | sh
```

Pull the required models:

```bash
ollama pull bge-m3       # Embedding model (1024 dimensions)
ollama pull llama3       # Chat model for metadata extraction
```

> **Dimension check:** The `init.sql` schema uses `vector(1024)` which matches `bge-m3`. If you use a different embedding model, update the dimension in `init.sql` before running Step 5. See the comment at the top of `init.sql` for common model dimensions.

> **Remote Ollama:** If Ollama runs on a different machine (e.g., a GPU server), use that machine's IP in the `.env` file below. You can pull models remotely via the API:
> ```bash
> curl http://<ollama-host>:11434/api/pull -d '{"name":"bge-m3"}'
> ```

### Step 8: Deploy the MCP server

```bash
sudo cp -r . /opt/openbrain
sudo chown -R <your-user>:<your-user> /opt/openbrain
```

### Step 9: Configure environment

Generate an MCP access key and create the `.env` file:

```bash
MCP_KEY=$(openssl rand -hex 16)
echo "Your MCP access key: $MCP_KEY"

cat > /opt/openbrain/.env << EOF
DB_HOST=127.0.0.1
DB_PORT=5432
DB_NAME=openbrain
DB_USER=openbrain
DB_PASSWORD=<your-db-password>
EMBEDDING_API_BASE=http://localhost:11434/v1
EMBEDDING_API_KEY=not-needed
EMBEDDING_MODEL=bge-m3
CHAT_API_BASE=http://localhost:11434/v1
CHAT_API_KEY=not-needed
CHAT_MODEL=llama3
MCP_ACCESS_KEY=$MCP_KEY
PORT=8000
EOF
```

> Record the MCP access key in your credential tracker. You'll need it to connect AI clients.

### Step 10: Test the server

```bash
cd /opt/openbrain && set -a && source .env && set +a
deno run --allow-net --allow-env --allow-read index.ts
```

You should see: `Listening on http://0.0.0.0:8000/`

In another terminal, test with:

```bash
# Initialize
curl -s -X POST http://localhost:8000 \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "x-brain-key: <your-mcp-key>" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}'

# Capture a thought
curl -s -X POST http://localhost:8000 \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "x-brain-key: <your-mcp-key>" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"capture_thought","arguments":{"content":"Hello from Open Brain on bare metal!"}}}'

# Search for it
curl -s -X POST http://localhost:8000 \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "x-brain-key: <your-mcp-key>" \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_thoughts","arguments":{"query":"bare metal"}}}'
```

Press Ctrl+C to stop the test server.

### Step 11: Install systemd service

Edit the service file to match your system user:

```bash
sed -i 's/User=openbrain/User=<your-user>/' /opt/openbrain/openbrain-mcp.service
sudo cp /opt/openbrain/openbrain-mcp.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now openbrain-mcp
```

Verify it's running:

```bash
sudo systemctl status openbrain-mcp
```

## Connecting AI Clients

The MCP server is now running at `http://localhost:8000`. To connect an AI client:

- **URL:** `http://localhost:8000` (or your server's IP for remote access)
- **Auth header:** `x-brain-key: <your-mcp-key>`
- **Auth query param:** `?key=<your-mcp-key>`

### OpenClaw

```bash
openclaw config set commands.mcp true
# Then use /mcp to add the server
```

### Claude Desktop

Settings → Connectors → Add custom connector → paste the URL with `?key=<your-mcp-key>`.

### Other MCP Clients

Any client that supports the MCP HTTP Streamable transport can connect. Pass the access key via the `x-brain-key` header or `key` query parameter.

### Remote Access

If connecting from outside the server (e.g., Claude Desktop on your laptop to a VPS), don't expose port 8000 directly. The `x-brain-key` is sent in plain headers — without TLS it's visible on the wire.

Put a reverse proxy in front with TLS:

**Caddy** (automatic HTTPS):
```
brain.yourdomain.com {
    reverse_proxy localhost:8000
}
```

**nginx:**
```nginx
server {
    listen 443 ssl;
    server_name brain.yourdomain.com;
    ssl_certificate /path/to/cert.pem;
    ssl_certificate_key /path/to/key.pem;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
    }
}
```

Then connect your MCP client to `https://brain.yourdomain.com` instead.

## Troubleshooting

**"Embedding API failed: 500"** — Ollama is loading/unloading models. The server has built-in retry logic (10 attempts, 2s delay). If it persists, check Ollama logs: `journalctl -u ollama -f`

**"permission denied for table thoughts"** — Run the GRANT commands from Step 5 again.

**"model not found"** — Pull the model: `ollama pull bge-m3` (or via API for remote Ollama).

**Server won't start** — Check the `.env` file exists at `/opt/openbrain/.env` and has all required variables. The systemd service uses `EnvironmentFile` to load it.

## Available MCP Tools

| Tool | Description |
|------|-------------|
| `capture_thought` | Save a thought with auto-generated embedding + metadata |
| `search_thoughts` | Semantic similarity search across all thoughts |
| `list_thoughts` | List recent thoughts with optional filters (type, topic, person, days) |
| `thought_stats` | Summary statistics: totals, types, top topics, people mentioned |
