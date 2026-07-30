# 🧠 Local AI Chat Server (Open WebUI + Ollama + NGINX)

This project sets up a local AI assistant using:

- **[Open WebUI](https://github.com/open-webui/open-webui)** — a sleek frontend for local LLMs  
- **[Ollama](https://ollama.com/)** — runs large language models locally (e.g., LLaMA3, Mistral, etc.)  
- **NGINX** — reverse proxy for a unified access point

---

## 📁 Folder Structure

```
server/
├── nginx/
│   └── default.conf           # NGINX reverse proxy configuration
├── windows/
│   ├── setup-windows.ps1      # Install Docker Desktop, Ollama, pull a starter model
│   └── start-server.ps1       # Start Ollama + Docker Compose stack (PowerShell / Windows only)
├── docker-compose.yml         # Defines Open WebUI and NGINX containers
└── README.md
```

A `linux/` folder (or similar) can hold a future install script for Linux; Compose and `nginx/` stay cross-platform.

---

## ✅ Prerequisites

You need **Ollama** on the host, **Docker** with Compose, and at least one pulled model. Linux and macOS users can follow the official installs; on **Windows** you can automate that with the setup script below.

**Manual checks (any OS):**

1. **[Ollama](https://ollama.com/download)** (runs on your host machine)
2. **Docker** ([Docker Desktop](https://www.docker.com/products/docker-desktop) on Windows/Mac, or Docker Engine + Compose plugin on Linux)
3. At least one model, e.g. `ollama pull llama3`

**Windows-only (optional automation):** use the **First-time setup (Windows)** section below.

For PowerShell scripts on Windows, you may need:

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
```

---

## First-time setup (Windows)

From the **repository root**, run:

```powershell
.\windows\setup-windows.ps1
```

This uses [winget](https://learn.microsoft.com/windows/package-manager/winget/) to install **Docker Desktop** and **Ollama** if they are missing, waits until the Docker engine responds (you may need to open Docker Desktop once from the Start menu), then pulls a small default model (**`tinyllama`**). Use another model with:

```powershell
.\windows\setup-windows.ps1 -Model "llama3.2:1b"
```

Browse available names on [ollama.com/library](https://ollama.com/library). If `winget` is missing, install **App Installer** from the Microsoft Store or update Windows.

---

## 🚀 Getting Started

1. Clone or copy this repo to your system.
2. Install Docker, Ollama, and a model (manually or via `.\windows\setup-windows.ps1` on Windows).
3. **Windows:** start the stack from the repo root:

   ```powershell
   .\windows\start-server.ps1
   ```

   **Linux/macOS:** start Ollama, then from the repo root run `docker compose up -d`.

4. Access your AI assistant at:

   - [http://localhost/](http://localhost/) — landing page on port **80** (pick chat or media)
   - [http://localhost:8080/](http://localhost:8080/) — Open WebUI (required URL; SPA router does not support a `/chat/` sub-path)
   - [http://localhost/chat](http://localhost/chat) — HTTP **302 redirect** to port **8080** (shortcut only)
   - [http://localhost/media/](http://localhost/media/) — media placeholder (until you attach a service)

---

## 🔁 What `windows/start-server.ps1` does

- Starts **Ollama** in a background job (`ollama start`)
- Verifies the **Docker CLI** and **Compose** plugin (`docker compose version`)
- Runs **`docker compose up -d`** from the repo root so `docker-compose.yml` and `nginx/` paths resolve correctly

On other OSes, run the same Compose command yourself after starting Ollama.

---

## 🔒 Notes

- Open WebUI will remember users and chat history using Docker volumes.
- Ollama runs on the host system and communicates with the WebUI via the Docker bridge (`host.docker.internal`).

---

## ⚡ NGINX tuning (streaming chat and phones)

Chat replies from Open WebUI are **streamed** to the browser (responses arrive in chunks, not as one giant page). Behind a reverse proxy, **nginx defaults** assume “buffer the upstream response”—that hides those chunks until nginx has enough buffered, which feels like **no output** or huge lag, especially **on phones** using nginx on port **80** for API traffic while the UI is on **8080**.

[`nginx/default.conf`](nginx/default.conf) is written for that workload:

| Setting | Purpose |
|--------|---------|
| **`proxy_buffering off`** (plus **`proxy_cache off`**, **`proxy_request_buffering off`**) | Flushes streamed tokens to the browser instead of accumulating them behind a proxy buffer. |
| **`proxy_http_version 1.1`** + **`Upgrade`/`Connection`** | Open WebUI can use normal HTTP streaming **and** WebSockets; a small **`map`** sets **`Connection`** to **empty** for regular requests so streaming works, while **WebSocket** handshakes still get **`upgrade`**. |
| **`proxy_read_timeout` / `proxy_send_timeout` / `send_timeout`** (raised to ~1 hour) | The **first reply** often waits on **cold model load** in Ollama; nginx otherwise aborts idle upstream reads near **60 seconds** while the GPU/CPU loads weights. Raised timeouts avoid **phantom freezes** mid-generation. |

**Separate from nginx:** when you submit the **first** prompt after idle or `ollama start`, Ollama may still spending **many seconds loading the model**—that warmup is unrelated to buffering and clears once the weights are resident.

---

## 🛠️ Troubleshooting

- If you always see the welcome screen in Open WebUI, make sure Docker volumes are not being reset. You should **not** remove the `openwebui-data` volume unless starting fresh.
- Ensure that Ollama is running and has at least one model pulled.
- If ports are already in use, edit the `docker-compose.yml` file and adjust the mappings.
- If chat hangs on **`http://<LAN-ip>/`** after editing `nginx/default.conf`, reload nginx (e.g. `docker compose exec nginx nginx -s reload` from this repo root) or restart the container so the mounted config takes effect.

---

## 📬 Credits

- [Open WebUI](https://github.com/open-webui/open-webui)
- [Ollama](https://ollama.com)
- [NGINX](https://nginx.org)

---

## ✅ Future Improvements

- Add SSL with self-signed certs or Let's Encrypt
- Add model selector UI on first launch
- Make optional services (like media server, file browser) available via NGINX
- Add a `linux/` bootstrap script and optional `start-server.sh` analogous to `windows/`
