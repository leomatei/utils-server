# Wyse home server — project handover

Planning notes for a personal always-on home server based on a **Dell Wyse 5060**, with optional **OnePlus 8** LLM offload, secure remote access, cloud-style HDD sharing, and a gym progress bot.

This folder is a handover from the design conversation. It is **not** implemented software yet — use it as the brief when building.

## OpenSpec

This project is set up for [OpenSpec](https://openspec.dev/) (spec-driven development for AI coding assistants).

| Path | Purpose |
|------|---------|
| `openspec/config.yaml` | Project constraints for agents (hardware, security, data ownership) |
| `openspec/specs/` | Living specs (empty until first change is archived) |
| `openspec/changes/` | In-progress change proposals |
| `.agents/skills/` | Cursor OpenSpec workflow skills (project-scoped) |

**CLI (dev machine):** install once with `curl -fsSL https://openspec.dev/cli/install.sh | sh`, then ensure `~/.local/bin` is on `PATH`.

**Useful commands** (from `new-project-server/`):

```bash
openspec status
openspec new change <name>
# In Cursor chat: /openspec-propose "…" or ask the openspec skill
```

Restart Cursor after pulling so project skills refresh.

## Make it usable

There is a full ops guide here:

**→ [STEP_BY_STEP.md](./STEP_BY_STEP.md)** — phases 0–8 from USB OS install through Tailscale, Filebrowser, OnePlus gym API/LLM, Web UI, images, hardening, and **CI/CD deploy**.

### CI/CD (production)

Push/merge to the **`production`** branch runs `.github/workflows/deploy-production.yml` on a **self-hosted runner on the Wyse** (`self-hosted`, `linux`, `wyse`), which executes `deploy/deploy.sh` (`docker compose up -d --build`).

- Stack: `docker-compose.yml` (Filebrowser + Caddy + gym UI placeholder)  
- Setup: **STEP_BY_STEP.md phase 8**  
- PR checks: `.github/workflows/ci-new-project-server.yml`

The short “Suggested build order” below is only a summary of that guide.

---

## Goals

1. **Personal cloud storage** — external HDD on the Wyse, browsable from other devices.
2. **Gym bot** — lightweight LLM coach with meal/training tracking (`meals.csv`, `workouts.csv`) and image uploads in chat.
3. **Remote access** — use services from another town (e.g. at the gym) on a personal phone.
4. **Security** — only the owner can access; no open anonymous internet exposure.
5. **$0 software stack** — free/self-hosted tools and Tailscale free personal tier (hardware you already own).

Non-goals for v1:

- WhatsApp (no spare SIM on the OnePlus 8; official API not free/simple).
- Running heavy Open WebUI + local big models on the Wyse alone.
- Storing gym bot private files on the shared HDD.

---

## Hardware

| Device | Role | Notes |
|--------|------|--------|
| **Dell Wyse 5060** | Always-on gateway | AMD GX-424 ~2.4 GHz quad, typically **4 GB RAM** (upgradable), **8 GB eMMC** (too small for OS — use USB SSD / install on larger disk). Ethernet to router. |
| **External HDD** | Shared cloud files only | Mounted on Wyse. Keep “clean”: only files meant to share across devices. |
| **OnePlus 8** | Home LLM + gym data | Stays at home, USB power from Wyse (Wi‑Fi for API). **No SIM required.** Holds gym CSVs/images. Runs a small local LLM API. |
| **Personal phone** | Client | Tailscale + browser (or later Telegram). Used at the gym. |

Optional later: Wyse RAM upgrade (8 GB+) improves headroom; not required for the free plan.

---

## Agreed architecture

- **Wyse** hosts:
  - reverse proxy (Caddy or Nginx)
  - **Filebrowser** (or similar) on the external HDD
  - **Gym Web UI** (lightweight chat UI — prefer small UI over full Open WebUI on 4 GB RAM)
  - **Tailscale** as the only remote access path
- **OnePlus 8** hosts:
  - local LLM server (small 1B–3B-class quantized model)
  - gym bot API (chat, CSV read/write, image storage)
  - gym files **only on phone storage** (not on the shared HDD)
- **Personal phone** reaches **only the Wyse** over Tailscale; Wyse proxies gym traffic to the OnePlus on LAN/USB.

```text
[Personal phone @ gym]
        |  Tailscale only (no router port-forward)
        v
[Wyse 5060 — ethernet]
   ├─ /cloud  → Filebrowser → external HDD (shared files)
   └─ /gym    → Web UI → proxy → OnePlus gym API + LLM
                                      ├─ meals.csv / workouts.csv
                                      └─ gym images (phone storage)
```

---

## Architectural schemas

### System context

```mermaid
flowchart LR
  userPhone["Personal phone<br/>gym / travel"]
  wyse["Wyse 5060<br/>always on"]
  oneplus["OnePlus 8<br/>home, USB powered"]
  hdd["External HDD<br/>shared cloud only"]
  phoneStore["Phone storage<br/>gym CSVs + images"]

  userPhone -->|"Tailscale HTTPS"| wyse
  wyse --> hdd
  wyse -->|"LAN / USB net<br/>gym API + LLM"| oneplus
  oneplus --> phoneStore
```

### Request flows

```mermaid
flowchart TB
  subgraph remote ["Remote client"]
    browser["Browser on personal phone"]
  end

  subgraph wyseBox ["Wyse"]
    ts["Tailscale"]
    proxy["Caddy / Nginx"]
    files["Filebrowser"]
    gymui["Gym Web UI"]
  end

  subgraph phoneBox ["OnePlus 8"]
    api["Gym bot API"]
    llm["Local LLM server"]
    csv["meals.csv / workouts.csv"]
    imgs["Gym images"]
  end

  subgraph storage ["Wyse attached storage"]
    hdd2["External HDD"]
  end

  browser --> ts --> proxy
  proxy -->|"/cloud"| files --> hdd2
  proxy -->|"/gym"| gymui --> api
  api --> llm
  api --> csv
  api --> imgs
```

### Trust / security boundary

```mermaid
flowchart TB
  internet["Internet"]
  tailnet["Private Tailscale tailnet<br/>owner devices only"]
  lan["Home LAN / USB link<br/>Wyse ↔ OnePlus"]

  internet -.->|"no port forwards"| blocked["Blocked"]
  internet -->|"owner auth + MFA"| tailnet
  tailnet --> wyseSvc["Wyse services"]
  wyseSvc --> lan
  lan --> phoneApi["OnePlus API<br/>not internet-exposed"]
```

### Data ownership

```mermaid
flowchart LR
  subgraph shared ["Shared across devices"]
    hdd3["External HDD on Wyse<br/>docs, media, backups you choose"]
  end

  subgraph privateGym ["Gym bot private"]
    csv2["CSVs on OnePlus"]
    img2["Chat images on OnePlus"]
  end

  user["You"] --> shared
  user --> privateGym
```

---

## Security model (must-haves)

- **No router port forwarding** for these services.
- **Tailscale** on Wyse + personal phone (and optional laptop). Free personal plan is enough.
- Optional: Tailscale account **MFA**; ACLs so only your devices reach the Wyse.
- Prefer Tailscale **Serve** on the tailnet; avoid **Funnel** (public URLs) unless you knowingly accept that tradeoff.
- OnePlus gym/LLM API bound to LAN/USB (reachable from Wyse only), not exposed as a public service.
- Filebrowser / gym UI behind the proxy; require login even on the tailnet.
- Alternative if you refuse a VPN app: **Cloudflare Tunnel + Zero Trust** (free tier) with email OTP — still $0 software.

---

## Why not some alternatives

| Idea | Decision |
|------|----------|
| Linux Mint on 8 GB eMMC | **No** — disk too small. Install on USB SSD / larger disk; prefer Debian/Ubuntu Server or DietPi over heavy Mint Cinnamon. |
| Full Open WebUI + Ollama on Wyse | **Avoid for v1** — 4 GB RAM is tight with Filebrowser + proxy. |
| Open WebUI on OnePlus | **No** — needs Linux/Docker; impractical on stock Android. |
| WhatsApp bot | **Defer** — needs a number/API; use Web UI (+ optional Telegram later). |
| Local vision LLM for food photos | **Defer** — upload/store images first; cloud vision API optional later. |
| Gym files on external HDD | **No** — keep shared HDD clean; gym data stays on OnePlus. |
| Phone as only always-on host | **No** — Wyse is the stable ethernet gateway; phone is compute + private gym storage. |

---

## Free software blueprint

| Layer | Choice | Cost |
|-------|--------|------|
| OS on Wyse | Debian / Ubuntu Server / DietPi on USB SSD | Free |
| Remote access | Tailscale | Free (personal) |
| Reverse proxy | Caddy or Nginx | Free |
| Cloud UI | Filebrowser (or Nextcloud if needed later) | Free |
| Gym UI | Small self-hosted chat UI on Wyse | Free |
| Gym API + CSV/images | Termux (or similar) service on OnePlus | Free |
| LLM | Small local model on OnePlus | Free |
| Optional fallback | Cloud LLM/vision APIs | Only if enabled later |

Likely **non-zero** cost only if hardware is missing (USB SSD, optional RAM upgrade, electricity).

---

## Gym bot behaviour (v1)

- Chat from personal phone → Wyse Web UI → OnePlus API/LLM.
- Persist:
  - `meals.csv` — intake / calories
  - `workouts.csv` — training log
  - images attached in chat → phone storage, referenced from CSVs or a simple index
- Images in chat = **upload + store + discuss**; automatic calorie-from-photo is optional/later.
- Seed the bot with stable “important info” (goals, preferences) via system prompt / small local profile file on the phone.

---

## Suggested build order

See **[STEP_BY_STEP.md](./STEP_BY_STEP.md)** for commands and tests. Summary:

1. Install light Linux on Wyse (USB SSD); ethernet; mount external HDD.
2. Install Tailscale; confirm personal phone can SSH/HTTP to Wyse off-LAN.
3. Deploy Filebrowser on HDD; protect with auth; proxy under `/cloud`.
4. On OnePlus: Termux LLM server + minimal gym API (health check + echo chat + CSV read/write).
5. On Wyse: gym Web UI + proxy `/gym` → OnePlus; test from personal phone over Tailscale.
6. Add image upload path to phone storage.
7. Harden: MFA, ACLs, bind addresses, updates, backups of phone gym data (optional sync to a **non-share** folder — still not the clean shared HDD tree unless you explicitly want a private backup location).
8. Install Docker + GitHub Actions self-hosted runner on the Wyse; push to `production` to rebuild/restart.

---

## Relation to this repo’s existing stack

The repo root still documents **Open WebUI + Ollama + NGINX** (`docker-compose.yml`, `windows/`, `macos/`). That stack is a good reference for a **more powerful** host.

For the Wyse project:

- reuse the **idea** (chat UI + reverse proxy + local model)
- do **not** assume that Compose stack fits 4 GB RAM + OnePlus offload as-is
- implement the Wyse/OnePlus design in this `new-project-server/` tree as it gets built

---

## Open decisions / next prompts

- Exact gym Web UI (custom minimal vs trimmed Open WebUI on Wyse if RAM upgraded).
- OnePlus networking: Wi‑Fi LAN vs USB tethering/ADB (Wi‑Fi + USB power preferred).
- Backup policy for phone gym files without polluting the shared HDD share root.
- Telegram bot as a second client later (still free; still no OnePlus SIM).

When implementing, start from **Suggested build order** and keep the security boundary: **Tailscale → Wyse → (HDD | OnePlus)**.
