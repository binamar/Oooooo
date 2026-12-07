# Robin Mobile Server

FastAPI wrapper around `apurvsinghgautam/robin` with Docker and Tor.

## Setup & Run
1. Copy env and set `API_TOKEN` plus at least one LLM key:
   `cp .env.example .env && openssl rand -hex 32`
2. Start Tor + API (bound to `127.0.0.1:8000`):
   `docker compose up -d --build`
3. Verify Tor and API health:
   `curl -H "Authorization: Bearer $API_TOKEN" http://127.0.0.1:8000/health`

## HTTPS Exposure
- **Tailscale Serve (private zero-config HTTPS):**
  `tailscale serve --bg 8000`
  Use your `https://<machine>.<tailnet>.ts.net` URL in the Android app.
- **Caddy (public domain with automatic TLS):**
  Set `ROBIN_DOMAIN=osint.example.com` in `.env` (DNS A record pointed to host), then run:
  `docker compose --profile caddy up -d --build`
