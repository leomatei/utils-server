# Step-by-step: make the Wyse project usable

Follow these phases in order. After each phase you should have something you can **test** before moving on.

**End state of v1:** from your personal phone (at the gym or another town), open Tailscale and use:

- `https://wyse/cloud` — browse the external HDD  
- `https://wyse/gym` — gym bot chat (backed by OnePlus LLM + CSVs on the phone)

Costs: **$0 software** if you already have the hardware (Wyse, OnePlus 8, ethernet, external HDD, USB SSD for the OS).

---

## Checklist overview

| Phase | Where | Done when |
|-------|--------|-----------|
| 0. Gather gear | Desk | USB SSD + cables ready |
| 1. OS on Wyse | Wyse | SSH over LAN works |
| 2. Mount HDD | Wyse | Files visible under `/mnt/hdd` |
| 3. Tailscale | Wyse + personal phone | Reach Wyse off home Wi‑Fi |
| 4. Cloud UI | Wyse | Filebrowser login works on Tailscale |
| 5. OnePlus LLM + gym API | OnePlus | Wyse can `curl` health + chat |
| 6. Gym Web UI + proxy | Wyse | Chat from personal phone over Tailscale |
| 7. Images + harden | Both | Upload works; MFA/ACLs on |
| 8. CI/CD deploy | Wyse + GitHub | Push to `production` rebuilds/restarts stack |

---

## Phase 0 — What you need

- Dell Wyse 5060 + ethernet to your router  
- **USB SSD** (or large USB stick) for the OS — do **not** install on 8 GB eMMC  
- External HDD for **shared** files only  
- OnePlus 8 (stays at home; USB cable for power; Wi‑Fi to the same LAN)  
- Personal phone (gym client)  
- Another computer to flash the USB installer (or netboot if you know how)

Optional but helpful: extra RAM for the Wyse (8 GB+).

---

## Phase 1 — Install Linux on the Wyse

**Goal:** a light always-on OS you can SSH into.

1. Download **Debian** or **Ubuntu Server** (not full Linux Mint Cinnamon). DietPi is also fine if you prefer guided installs.
2. Flash the installer to a temporary USB stick (balenaEtcher, `dd`, etc.).
3. Boot the Wyse from that installer USB.
4. Install the OS onto the **USB SSD** (select that disk as the install target).
5. Create a normal user with sudo; enable **OpenSSH**.
6. Plug ethernet into the router; finish install; remove the installer stick; boot from the USB SSD.
7. From your laptop on the same LAN:

   ```bash
   ssh YOUR_USER@WYSE_LAN_IP
   ```

8. Update packages:

   ```bash
   sudo apt update && sudo apt upgrade -y
   ```

**Test:** reboot the Wyse; SSH still works after reboot.

---

## Phase 2 — Mount the external HDD (shared cloud only)

**Goal:** HDD available at a fixed path; only put files here you want to share across devices.

1. Plug in the external HDD.
2. Find the device:

   ```bash
   lsblk -f
   ```

3. Create a mount point and mount (example for a single partition `sda1` — use your real device/UUID):

   ```bash
   sudo mkdir -p /mnt/hdd
   sudo blkid
   # Prefer UUID=... in /etc/fstab so the disk remounts on boot
   sudo nano /etc/fstab
   ```

   Example fstab line:

   ```fstab
   UUID=YOUR-UUID-HERE  /mnt/hdd  ext4  defaults,nofail  0  2
   ```

   If the disk is NTFS/exFAT, install drivers (`ntfs-3g` / `exfatprogs`) and use the matching filesystem type.

4. Mount and set ownership for your user (adjust as needed):

   ```bash
   sudo mount -a
   sudo mkdir -p /mnt/hdd/share
   sudo chown -R "$USER:$USER" /mnt/hdd/share
   echo "hello" > /mnt/hdd/share/README.txt
   ```

**Test:** `ls /mnt/hdd/share` shows your file; reboot and it is still mounted.

**Rule:** do **not** put gym CSVs or gym chat images here. Those stay on the OnePlus.

---

## Phase 3 — Tailscale (secure remote access)

**Goal:** reach the Wyse from another town without opening router ports.

1. On the Wyse:

   ```bash
   curl -fsSL https://tailscale.com/install.sh | sh
   sudo tailscale up
   ```

   Log in with your Tailscale account (browser/link). Note the Tailscale IP or MagicDNS name (e.g. `wyse`).

2. On your **personal phone**: install Tailscale from the store; log into the **same** account; enable the VPN.

3. Turn off home Wi‑Fi on the phone (use mobile data) and test:

   ```bash
   # from a Termux/ssh client on the phone, or from a laptop on mobile hotspot
   ssh YOUR_USER@WYSE_TAILSCALE_NAME_OR_IP
   ```

4. In the Tailscale admin console: enable **MFA** on your account; optionally restrict which devices can talk to the Wyse (ACLs).

**Test:** SSH (or ping) to the Wyse works on mobile data.  
**Do not** port-forward 80/443 on the router for this project.

---

## Phase 4 — Cloud storage UI (Filebrowser)

**Goal:** browse `/mnt/hdd/share` in a browser via Tailscale.

### 4a. Install Filebrowser on the Wyse

Use the official one-line install or a static binary from [filebrowser.org](https://filebrowser.org/). Example pattern:

```bash
curl -fsSL https://raw.githubusercontent.com/filebrowser/get/master/get.sh | bash
sudo mv filebrowser /usr/local/bin/
sudo mkdir -p /var/lib/filebrowser
filebrowser config init --database /var/lib/filebrowser/filebrowser.db
filebrowser users add admin 'CHANGE_ME_STRONG_PASSWORD' --perm.admin --database /var/lib/filebrowser/filebrowser.db
filebrowser config set --address 127.0.0.1 --port 8080 --root /mnt/hdd/share --database /var/lib/filebrowser/filebrowser.db
```

Run it under systemd so it survives reboot (create `/etc/systemd/system/filebrowser.service` that runs `filebrowser -d /var/lib/filebrowser/filebrowser.db`, then `daemon-reload && enable --now`).

Bind to **127.0.0.1** so only local proxy/Tailscale path can reach it — not the whole LAN anonymously if you later misconfigure something.

### 4b. Reverse proxy (Caddy example)

Install Caddy, then a minimal Caddyfile (adjust hostname to your Tailscale MagicDNS name):

```caddyfile
wyse.tailnet-name.ts.net {
  bind 0.0.0.0
  handle_path /cloud* {
    reverse_proxy 127.0.0.1:8080
  }
  handle /gym* {
    reverse_proxy 127.0.0.1:3000
  }
}
```

(Exact Tailscale HTTPS / Serve setup can also use `tailscale serve` instead of public TLS — prefer **Tailscale Serve** so certificates stay on the tailnet.)

Simpler first milestone with Tailscale Serve:

```bash
sudo tailscale serve --bg --https=443 http://127.0.0.1:8080
```

Then open `https://WYSE_TAILSCALE_NAME/` from the phone on mobile data and log into Filebrowser.

**Test:** upload a random file from the phone; see it under `/mnt/hdd/share` on the Wyse.

Later, when gym UI exists, put Filebrowser under `/cloud` and gym under `/gym` with one proxy as in the handover README.

---

## Phase 5 — OnePlus 8: LLM + gym API (files stay on phone)

**Goal:** Wyse can call a small API on the OnePlus; CSVs live only on phone storage.

1. Keep the OnePlus plugged into the Wyse (or a charger) for power; connect it to **home Wi‑Fi** (same LAN as the Wyse). USB power + Wi‑Fi is simpler than USB networking.
2. Install **Termux** (and Termux:Boot if you want auto-start).
3. In Android settings: disable battery optimization for Termux; allow running in background.
4. In Termux, install basics (package names may vary):

   ```bash
   pkg update && pkg upgrade
   pkg install python git
   ```

5. Create a data directory on phone storage, e.g.:

   ```bash
   mkdir -p ~/gym-bot/data/images
   printf 'date,meal,calories,notes\n' > ~/gym-bot/data/meals.csv
   printf 'date,exercise,sets,reps,notes\n' > ~/gym-bot/data/workouts.csv
   ```

6. Run a **minimal** gym API (you will implement or generate this in-repo later): endpoints like:
   - `GET /health`
   - `POST /chat` — calls local LLM, may append CSV rows
   - `GET/POST` for meals/workouts
   - `POST /images` — saves under `~/gym-bot/data/images`

7. Start a small local LLM server in Termux (llama.cpp / similar) with a **1B–3B** quantized model. Confirm it answers on `localhost`.

8. Bind the gym API to the phone’s **LAN IP** (or only the Wyse IP via firewall app if you have one). From the Wyse:

   ```bash
   curl http://ONEPLUS_LAN_IP:PORT/health
   ```

**Test:** health OK; a test chat returns text; `meals.csv` updates on the phone — **not** on the HDD.

Until the real API exists, you can stub `/health` and `/chat` with a tiny FastAPI/Flask app that echoes messages and writes a CSV line.

---

## Phase 6 — Gym Web UI on the Wyse

**Goal:** chat UI on the Wyse that talks to the OnePlus API; usable from the personal phone over Tailscale.

1. On the Wyse, run a lightweight static/simple web chat on `127.0.0.1:3000` (or similar) that:
   - sends messages to `http://ONEPLUS_LAN_IP:PORT/chat`
   - can list recent CSV summaries via the API
2. Point the reverse proxy / Tailscale Serve path `/gym` at that UI (or proxy API + UI as you prefer).
3. From personal phone (mobile data + Tailscale), open the gym URL and send a message.

**Test:** reply comes back; checking the OnePlus files shows the new CSV row.

Prefer a **small** UI on 4 GB RAM. Full Open WebUI on the Wyse is optional only after a RAM upgrade.

---

## Phase 7 — Images + hardening

1. In the gym UI, add image upload → OnePlus `POST /images` → store under phone `data/images`, reference path in CSV or a simple JSON index.
2. Vision/calorie-from-photo: **skip for v1** (or optional cloud API later).
3. Hardening checklist:
   - [ ] Tailscale MFA on  
   - [ ] No router port forwards for these apps  
   - [ ] Filebrowser strong password (or SSO later)  
   - [ ] OnePlus API not reachable from guest Wi‑Fi / internet  
   - [ ] Wyse + OnePlus auto-update strategy you accept  
   - [ ] Optional private backup of phone gym folder (not into the public `/mnt/hdd/share` tree)

**Test:** upload a meal photo from the gym phone; file appears on the OnePlus; chat still works after Wyse reboot and OnePlus Termux restart.

---

## Phase 8 — CI/CD: push `production` → rebuild & restart on Wyse

**Goal:** every push (or merge) to the `production` branch rebuilds and restarts the Wyse Docker stack. No router ports opened — the Wyse runs a **self-hosted GitHub Actions runner** that pulls jobs outbound.

### What is already in the repo

| Path | Role |
|------|------|
| `.github/workflows/deploy-production.yml` | On push to `production`, runs deploy on runner labels `self-hosted, linux, wyse` |
| `.github/workflows/ci-new-project-server.yml` | PR/main checks (shellcheck + compose config) on GitHub-hosted runners |
| `new-project-server/deploy/deploy.sh` | `docker compose up -d --build` |
| `new-project-server/docker-compose.yml` | Filebrowser + Caddy + gym UI placeholder |

The OnePlus gym API is **not** restarted by this pipeline (it lives on the phone).

### 8a. One-time: Docker on the Wyse

```bash
# Debian/Ubuntu — follow current Docker Engine install docs, then:
sudo usermod -aG docker "$USER"
# log out/in, then:
docker compose version
```

Create the HDD share path and env file:

```bash
sudo mkdir -p /mnt/hdd/share
cd /path/to/utils-server/new-project-server   # after you clone the repo once
cp .env.example .env
nano .env   # set HDD_SHARE_PATH, UID/GID
```

Manual smoke deploy:

```bash
bash deploy/deploy.sh
curl -fsS http://127.0.0.1:8088/healthz
```

First time Filebrowser may need an admin user (see [Filebrowser docs](https://filebrowser.org/) for `filebrowser users add` via `docker compose exec`, or set credentials through its bootstrap env if you customize the compose file).

### 8b. One-time: self-hosted runner on the Wyse

1. GitHub → repo **Settings → Actions → Runners → New self-hosted runner**.
2. Choose Linux x64; follow the download/config commands **on the Wyse**.
3. When prompted for labels, include: `wyse` (in addition to defaults). The workflow needs: `self-hosted`, `linux`, `wyse`.
4. Install as a service so it survives reboot:

   ```bash
   sudo ./svc.sh install
   sudo ./svc.sh start
   ```

5. Confirm the runner shows **Idle** in the GitHub UI.

Security notes:

- Prefer a fine-grained / classic PAT only if the installer asks; use GitHub’s runner registration token from the UI.
- The runner can execute whatever is in the workflow — keep the repo private or review PRs before merging to `production`.
- Do **not** use `pull_request` from forks to deploy; this workflow only listens to `production` pushes + `workflow_dispatch`.

### 8c. Create and use the `production` branch

```bash
# from a machine with git access (after this PR is on main):
git checkout main
git pull
git checkout -b production
git push -u origin production
```

Later workflow:

1. Develop on a feature branch / `main`.  
2. When ready to go live: merge into `production` (PR or fast-forward) and push.  
3. GitHub Actions job **Deploy production (Wyse)** runs on the Wyse runner → `deploy.sh` → containers rebuilt/restarted.  
4. Or: Actions tab → **Deploy production (Wyse)** → **Run workflow**.

**Test:** change the gym placeholder HTML, merge to `production`, wait for the green check, refresh `http://127.0.0.1:8088/gym/` on the Wyse (or via Tailscale Serve).

### 8d. Tailscale Serve in front (recommended)

```bash
sudo tailscale serve --bg --https=443 http://127.0.0.1:8088
```

Then from your personal phone on Tailscale: open the Wyse MagicDNS URL → `/cloud` and `/gym`.

---

## Day-to-day use

1. Leave Wyse on + ethernet; OnePlus charging + Wi‑Fi.  
2. On personal phone: enable Tailscale.  
3. Open cloud URL → manage shared HDD files.  
4. Open gym URL → log meals/workouts / chat with the bot.  
5. Ship updates: merge to `production` → Actions deploys on the Wyse automatically.

---

## If something fails

| Symptom | Check |
|---------|--------|
| Can’t SSH on LAN | Ethernet, IP (`ip a`), ssh service |
| Tailscale connects but no SSH | ACL / wrong MagicDNS name / Wyse asleep |
| Filebrowser empty | Mount `/mnt/hdd`, Filebrowser `--root` path |
| Gym UI loads, no reply | OnePlus Wi‑Fi IP changed; update Wyse config; Termux killed by battery saver |
| Disk full on Wyse | OS is on tiny disk — use USB SSD; don’t fill eMMC |
| HDD missing after reboot | `fstab` UUID / `nofail`; cable power |

---

## What is *not* done by this guide alone

This guide is the **ops path**. The repo still needs the actual gym API/UI code (OpenSpec changes under `openspec/changes/`). When coding:

1. Open `new-project-server/` in Cursor  
2. Use `/openspec-propose` for the first slice (e.g. “OnePlus gym API stub + CSV write”)  
3. `/openspec-apply-change` to implement  
4. Deploy the built pieces onto the Wyse / OnePlus following the matching phase above  

---

## Quick “minimum usable” bar

You can call the project **usable** when all of these are true:

1. Personal phone + Tailscale reaches the Wyse off home Wi‑Fi  
2. You can upload/download a file on the external HDD via Filebrowser  
3. You can send a gym chat message that updates `meals.csv` or `workouts.csv` on the OnePlus  

Everything else (images, nicer UI, Telegram, vision) is improvement on top of that bar.
