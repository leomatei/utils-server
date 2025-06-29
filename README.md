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
│   └── default.conf        # NGINX reverse proxy configuration
├── docker-compose.yml      # Defines Open WebUI and NGINX containers
├── start-server.ps1        # PowerShell script to start the full stack
└── README.md
```

---

## ✅ Prerequisites

Before starting the server, make sure you have the following installed on your system:

1. **[Ollama](https://ollama.com/download)** (runs on your host machine)
2. **[Docker Desktop](https://www.docker.com/products/docker-desktop)** (includes Docker + Docker Compose)
3. At least one model pulled via Ollama, e.g.:

   ```bash
   ollama pull llama3
   ```

4. Optional (for dev use): PowerShell execution policy set to allow scripts:

   ```powershell
   Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
   ```

---

## 🚀 Getting Started

1. Clone or copy this repo to your system.
2. Make sure Ollama is installed and a model is available.
3. Start the server using the provided PowerShell script:

   ```powershell
   ./start-server.ps1
   ```

4. Access your AI assistant at:

   - [http://localhost:8080](http://localhost:8080) (Open WebUI directly)
   - Or configure NGINX for custom routes

---

## 🔁 What the Script Does

The `start-server.ps1` script:

- Starts Ollama in the background
- Checks for Docker Compose
- Starts Open WebUI and NGINX using Docker

```powershell
Write-Output "Starting Ollama"
Start-Job -ScriptBlock { ollama start }

Write-Output "Checking for Docker Compose..."
if (-not (Get-Command docker-compose -ErrorAction SilentlyContinue)) {
    Write-Error "Docker Compose is not installed. Please install Docker Desktop."
    exit 1
}

Write-Output "Pulling and starting containers..."
docker compose up -d

Write-Output "Server started. Access via http://localhost:8080"
```

---

## 🔒 Notes

- Open WebUI will remember users and chat history using Docker volumes.
- Ollama runs on the host system and communicates with the WebUI via the Docker bridge (`host.docker.internal`).

---

## 🛠️ Troubleshooting

- If you always see the welcome screen in Open WebUI, make sure Docker volumes are not being reset. You should **not** remove the `openwebui-data` volume unless starting fresh.
- Ensure that Ollama is running and has at least one model pulled.
- If ports are already in use, edit the `docker-compose.yml` file and adjust the mappings.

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
