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
├── macos/
│   ├── setup-macos.sh         # Install Docker Desktop, Ollama, pull a starter model (Homebrew)
│   ├── start-server.sh        # Start Ollama + Docker Compose stack (macOS only)
│   └── common.sh              # Shared helpers sourced by the two macOS scripts
├── docker-compose.yml         # Defines Open WebUI and NGINX containers
└── README.md
```

A `linux/` folder (or similar) can hold a future install script for Linux; Compose and `nginx/` stay cross-platform.

---

## ✅ Prerequisites

You need **Ollama** on the host, **Docker** with Compose, and at least one pulled model. On **Windows** and **macOS** you can automate that with the setup scripts below; Linux users can follow the official installs.

**Manual checks (any OS):**

1. **[Ollama](https://ollama.com/download)** (runs on your host machine)
2. **Docker** ([Docker Desktop](https://www.docker.com/products/docker-desktop) on Windows/Mac, or Docker Engine + Compose plugin on Linux)
3. At least one model, e.g. `ollama pull llama3`

**Optional automation:** see **First-time setup (Windows)** or **First-time setup (macOS)** below.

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

## First-time setup (macOS)

Works on **Apple Silicon** (M1–M4) and Intel Macs. From the **repository root**, run:

```bash
./macos/setup-macos.sh
```

This uses [Homebrew](https://brew.sh/) to install **Docker Desktop** (`--cask docker-desktop`) and **Ollama** (`--cask ollama-app`) if they are missing, launches Docker Desktop so its engine and CLI become available, then pulls a default model (**`llama3.2:3b`**, ~2 GB). Use another model with:

```bash
./macos/setup-macos.sh --model qwen3:4b
```

On Apple Silicon, Ollama uses the GPU through **Metal** automatically — no extra configuration and no CUDA equivalent needed.

The default is **not** the smallest model on purpose: Open WebUI attaches a **`tools`** array to every chat request, and Ollama refuses models that lack the **tools capability** with `<model> does not support tools`. That rules out `tinyllama` and most 1B models. The script checks the capability after pulling and warns you if the model you chose cannot do tool calls.

Notes:

- Homebrew is a prerequisite. If it is missing the script stops and prints the official install command.
- Installing **Docker Desktop** requires an administrator password, so Homebrew may prompt for it.
- If you already installed Docker Desktop or Ollama by hand, the script detects them and skips the install.

---

## 🚀 Getting Started

1. Clone or copy this repo to your system.
2. Install Docker, Ollama, and a model (manually, or via `.\windows\setup-windows.ps1` on Windows / `./macos/setup-macos.sh` on macOS).
3. Start the stack from the repo root:

   **Windows:**

   ```powershell
   .\windows\start-server.ps1
   ```

   **macOS:**

   ```bash
   ./macos/start-server.sh
   ```

   **Linux:** start Ollama, then run `docker compose up -d`.

4. Access your AI assistant at:

   - [http://localhost/](http://localhost/) — landing page on port **80** (pick chat or media)
   - [http://localhost:8080/](http://localhost:8080/) — Open WebUI (required URL; SPA router does not support a `/chat/` sub-path)
   - [http://localhost/chat](http://localhost/chat) — HTTP **302 redirect** to port **8080** (shortcut only)
   - [http://localhost/media/](http://localhost/media/) — media placeholder (until you attach a service)

---

## 🔁 What the start scripts do

Both `windows/start-server.ps1` and `macos/start-server.sh`:

- Start **Ollama** if it is not already serving
- Verify the **Docker CLI** and **Compose** plugin (`docker compose version`)
- Run **`docker compose up -d`** from the repo root so `docker-compose.yml` and `nginx/` paths resolve correctly
- Print the local URLs plus the LAN addresses to use from a phone

macOS differences worth knowing:

- Ollama is started by launching **Ollama.app** when present, falling back to `ollama serve` (logged to `/tmp/ollama-serve.log`) otherwise. Starting both would collide on port **11434**.
- If the Docker engine is down the script **launches Docker Desktop itself** and waits for it, instead of only erroring out like the Windows version.
- The container reaches Ollama through `host.docker.internal`, which Docker Desktop for Mac forwards to the host, so Ollama's default loopback binding is fine.

On Linux, run the same Compose command yourself after starting Ollama.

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

**macOS specifics:**

- If a phone cannot load `http://<LAN-ip>/`, allow **Docker** under **System Settings → Privacy & Security → Local Network** (recent macOS versions gate LAN traffic per app) and confirm both devices are on the same Wi-Fi.
- `permission denied` when running a script means the executable bit was lost; restore it with `chmod +x macos/*.sh`.
- If Open WebUI shows no models, check that Ollama is up with `curl http://127.0.0.1:11434/api/version` and that `ollama list` shows a pulled model.
- **`<model> does not support tools`** when you send a prompt means the model has no tool-calling support (check with `ollama show <model>` under **Capabilities**). Switch to a tool-capable model such as `llama3.2:3b`, `qwen3:4b` or `mistral-nemo`, or disable tools in Open WebUI under **Settings → Chat → Advanced → Function Calling**.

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
- Add a `linux/` bootstrap script analogous to `windows/` and `macos/`
