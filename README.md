# K3s Multi-Project GitOps & Disaster Recovery Repository

This repository (`gabrielcjr/k8s_portfolio`) is the central GitOps control plane and automated Disaster Recovery (DR) bootstrap kit for the entire Kubernetes (`k3s`) cluster.

If the host VM is ever reclaimed or deleted, any fresh **Ubuntu 22.04 / 24.04 LTS** instance can be brought from bare OS to 100% live (with all **14** applications, 15 secrets, SSL certificates, databases, persistent volumes, and host cron scripts restored) using `./bootstrap.sh`.

---

## 1. Quick Recovery Runbook ("Day Zero")

### Step 1: Provision a New Ubuntu VM
* Allow incoming TCP ports **22 (SSH)**, **80 (HTTP)**, and **443 (HTTPS)** in your cloud provider's firewall / Security List.
* SSH into the new server:
  ```bash
  ssh ubuntu@<NEW_VM_IP>
  ```

### Step 2: Authenticate GitHub CLI & Run `bootstrap.sh`
```bash
sudo apt-get update && sudo apt-get install -y git gh
gh auth login
git clone https://github.com/gabrielcjr/k8s_portfolio.git
cd k8s_portfolio
./bootstrap.sh
```

### Step 3: Update Cloudflare DNS
* Update your DNS `A` records (`gabrielcjr.website`, `*.gabrielcjr.website`, `atsproof.website`) to point to `<NEW_VM_IP>`.
* Verify all endpoints with:
  ```bash
  ./start_all_services.sh
  ```

---

## 2. Managed Workloads & Services (14 / 14 Apps in ArgoCD)

| Service / App | Namespace | Public URL | Source Repository | Persistent State Backed Up |
| :--- | :--- | :--- | :--- | :--- |
| **Portfolio** | `portfolio` | `https://gabrielcjr.website` | `gabrielcjr/portfolio` | Stateless |
| **ATS MatchProof** | `atsproof` | `https://atsproof.website` | `gabrielcjr/atsproof` | `atsproof-secret` |
| **FindJobs** | `jobs` | `https://findjobs.gabrielcjr.website` | `gabrielcjr/jobs_nestjs_react` | PostgreSQL (`jobs_postgres.sql`) + `jobs-secret` + host sync/prune crons |
| **AMAE** | `amae` | `https://amae.gabrielcjr.website` | `gabrielcjr/amae` | PostgreSQL (`amae_postgres.sql`) + `amae-secret` |
| **Conexão Comunitária** | `conexao` | `https://ccomunitaria.gabrielcjr.website` | `gabrielcjr/conexao-comunitaria` | PostgreSQL (`conexao_postgres.sql`) + `conexao-secret` |
| **Mapa de GCs** | `gcmaps` | `https://mapadegcs.gabrielcjr.website` | `gabrielcjr/mapa-de-gcs` | PostgreSQL (`gcmaps_postgres.sql`) + `gcmaps-secret` |
| **Concursos TI** | `concursos` | `https://concursos.gabrielcjr.website` | `gabrielcjr/concursos-ti` | PostgreSQL (`concursos_postgres.sql`) + Data PVC (`concursos_data.tar.gz`) + `concursos-secret` |
| **KoBo Missões** | `kobo` | `https://missoes.gabrielcjr.website` | `gabrielcjr/k8s-kobo` *(Private)* | SQLite PVC (`kobo-missoes_data.tar.gz`) + `kobo-missoes-auth` |
| **KoBo Evangelismo** | `kobo` | `https://evangelismo.gabrielcjr.website` | `gabrielcjr/k8s-kobo` *(Private)* | SQLite PVC (`kobo-evangelismo_data.tar.gz`) + `kobo-evangelismo-auth` |
| **KoBo Getsêmani** | `kobo` | `https://getsemani.gabrielcjr.website` | `gabrielcjr/k8s-kobo` *(Private)* | SQLite PVC (`kobo-getsemani_data.tar.gz`) + `kobo-getsemani-auth` |
| **Leilões Judiciais** | `leiloes` | `https://leiloes.gabrielcjr.website` | `gabrielcjr/leiloes-judiciais` *(Private)* | SQLite & Datasets (`leiloes_data.tar.gz`) + `leiloes-caixa-admin-secret` + `leiloes-telegram-secret` |
| **EdgeShield** | `edgeshield` | Internal Service | `gabrielcjr/edgeshield` | Redis |
| **SentinelMCP** | `default` | Internal SRE Agent | `gabrielcjr/sentinelmcp` | `sentinelmcp-secrets` + local image build |
| **Jaeger** | `jaeger` | `https://grafana.gabrielcjr.website` | `gabrielcjr/k8s_portfolio` (`jaeger/`) | In-memory traces |

### Host-Level Standalone Routines Also Backed Up
* **`alerta-cgr`** (`~/alerta-cgr`) — Archived in `host/alerta-cgr.tar.gz` (script, `.env`, `historico.csv`, `vistos.json`) and re-scheduled daily at `09:40 UTC` by `bootstrap.sh`.
* **`alerta-voos`** (`~/alerta-voos`) — Archived in `host/alerta-voos.tar.gz` and restored by `cluster_restore.sh --phase pre-deploy`.

---

## 3. Repository Layout

* **`bootstrap.sh`** — Master 10-step provisioning and disaster recovery script:
  1. Installs system packages, Docker, and GitHub CLI (`gh`).
  2. Verifies GitHub authentication.
  3. Installs `k3s` and configures `/root/.kube/config` and `~/.kube/config`.
  4. Creates all 12 cluster namespaces (`00-namespaces.yaml`) and installs ArgoCD (`v3.5.2`).
  5. Runs `scripts/cluster_restore.sh --phase pre-deploy` to restore all 15 sanitized Kubernetes secrets (including private GitHub repo credentials), `/etc/letsencrypt` SSL certificates, and host standalone scripts (`alerta-cgr`, `alerta-voos`).
  6. Clones `gabrielcjr/sentinelmcp`, builds `sentinelmcp:latest`, and imports it into `k3s` containerd.
  7. Applies `argocd/applications.yaml` to deploy all 14 workloads via GitOps.
  8. Runs `scripts/cluster_restore.sh --phase data` to wait for database pods to become ready and restores all 5 PostgreSQL clusters, Concursos `/data` PVC, all 3 KoBo SQLite PVCs, and the Leilões SQLite PVC.
  9. Configures host Nginx reverse proxy (`nginx/conf.d/*` + `nginx/sites-available/*`) and opens TCP ports `80` and `443` in host `iptables`.
  10. Applies SSH and `rpcbind` security hardening and installs scheduled host crons (daily `03:30 UTC` backup, FindJobs sync/prune, and `alerta-cgr`).
* **`scripts/cluster_backup.sh`** — Automated backup script:
  * Exports PostgreSQL cluster dumps (`pg_dumpall --clean --if-exists`) for `amae`, `jobs`, `conexao`, `gcmaps`, and `concursos`.
  * Archives Concursos TI `/data` PVC (PDFs, images, backups).
  * Performs hot, corruption-free online backups of all SQLite databases across all 3 KoBo PVCs (`-c kobo-server`) and Leilões using Python's `sqlite3.Connection.backup()` API.
  * Exports and sanitizes all 15 Kubernetes secrets (stripping cluster-specific `uid` and `resourceVersion`).
  * Archives `/etc/letsencrypt`, `/etc/nginx` (`sites-available`, `sites-enabled`, `conf.d`), and host scripts (`alerta-cgr`, `alerta-voos`).
  * Uploads the compressed archive to the private [`gabrielcjr/cluster-backups`](https://github.com/gabrielcjr/cluster-backups) repository as a GitHub Release (`latest` + timestamped tag) and prunes releases older than the 14 most recent snapshots.
* **`scripts/cluster_restore.sh`** — Two-phase restore script (`--phase pre-deploy`, `--phase data`, or `--phase all`).
* **`start_all_services.sh`** — Health check script that verifies `k3s`, `nginx`, and all public HTTPS endpoints.

---

## 4. Manual Backup & Restore Commands

```bash
# Run an immediate manual backup to gabrielcjr/cluster-backups
./scripts/cluster_backup.sh

# Restore only secrets, SSL certs & host scripts
./scripts/cluster_restore.sh --phase pre-deploy

# Restore only databases & PVCs (PostgreSQL, SQLite, Concursos /data)
./scripts/cluster_restore.sh --phase data

# Run full restore (both phases)
./scripts/cluster_restore.sh --phase all
```
