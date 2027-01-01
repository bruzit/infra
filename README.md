# BruzIT Infra

[![License](https://img.shields.io/github/license/bruzit/infra)](LICENSE)
[![Last commit](https://img.shields.io/github/last-commit/bruzit/infra)](https://github.com/bruzit/infra/commits)
[![MegaLinter](https://github.com/bruzit/infra/actions/workflows/megalinter.yaml/badge.svg)](https://github.com/bruzit/infra/actions/workflows/megalinter.yaml)
[![Terraform Test](https://github.com/bruzit/infra/actions/workflows/terraform-test.yaml/badge.svg)](https://github.com/bruzit/infra/actions/workflows/terraform-test.yaml)
[![Semantic Release](https://github.com/bruzit/infra/actions/workflows/semantic-release.yaml/badge.svg)](https://github.com/bruzit/infra/actions/workflows/semantic-release.yaml)
[![Terraform](https://github.com/bruzit/infra/actions/workflows/terraform.yaml/badge.svg)](https://github.com/bruzit/infra/actions/workflows/terraform.yaml)

Infrastructure blueprints for workstations, home network, edge Kubernetes lab, and self-hosted services, provisioned with Ansible and Terraform under GitOps.

Maturity: `v0`, best-effort support.

## Contents

<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->

- [Features](#features)
- [Requirements](#requirements)
- [Installation and Setup](#installation-and-setup)
  - [Hosts](#hosts)
  - [Bootstrap](#bootstrap)
  - [Controller](#controller)
- [Usage](#usage)
  - [Provision Hosts](#provision-hosts)
  - [Claude Code Status Line](#claude-code-status-line)
  - [Claude Code Permissions](#claude-code-permissions)
  - [Cloud](#cloud)
- [Support](#support)
- [Testing](#testing)
- [Integration and Deployment](#integration-and-deployment)
- [Contributing](#contributing)
- [License and Copyright](#license-and-copyright)
- [References](#references)
- [Stats](#stats)

<!-- END doctoc generated TOC please keep comment here to allow auto update -->

## Features

| Blueprint       | Scope                                              | Status      | Provisioned                                               |
|-----------------|----------------------------------------------------|-------------|-----------------------------------------------------------|
| `PC`            | Workstations, laptops, gaming desktop, peripherals | In progress | `workstations`, `wsl`; peripherals not yet                |
| `home-net`      | Routers, APs, switches, UPS, cabling               | Planned     | None                                                      |
| `home-lab`      | Bare-metal servers, storage, Kubernetes            | Planned     | None; `appliances` inventory only                         |
| `home-services` | Self-hosted services and their backups             | In progress | `media` (Kodi); backups not yet                           |
| `home-web`      | Edge static hosting, CDN, domains                  | In progress | `cloud` test server (Terraform, Hetzner); hosting not yet |

Status: Provisioned (whole scope converged by `site.yaml` or Terraform), In progress (part of the scope), Planned (not started).

## Requirements

- Ubuntu 24.04 or newer; `appliances` (Synology DSM) are inventory only.
- ansible-core 2.20 or newer (required by [BruzIT Ansible Collection](https://github.com/bruzit/ansible-collection)), collections in [`requirements.yaml`](requirements.yaml).
- Cloud: Terraform 1.15 or newer 1.x, direnv, a Hetzner Cloud project and a Cloudflare R2 bucket for state.

## Installation and Setup

### Hosts

| Group          | Hosts                                        | Connection          |
|----------------|----------------------------------------------|---------------------|
| `workstations` | `pc0` (lab), `pc2` (backup), `pc4` (primary) | SSH                 |
| `media`        | `pc3` (lab), `pc1`                           | SSH                 |
| `k3s`          | `pc1`                                        | SSH                 |
| `wsl`          | `wsl-beta` (backup)                          | Local               |
| `cloud`        | `cloud0` (Hetzner, `hcloud.yaml`)            | SSH                 |
| `wireguard`    | `cloud0` (hub), `wsl-beta`                   | SSH, Local          |
| `appliances`   | `nas0`, `nas1`                               | None (Synology DSM) |

Tier groups set `bruzit_tier`: `test` (`pc0`, `pc3`, `cloud0`), `prod` (the rest); the playbook fails hosts without a valid tier.

### Bootstrap

On a Kubuntu workstation installed with LUKS, [`install/bruzit-bootstrap`](install/bruzit-bootstrap) replaces the manual steps after the first boot: upgrades, drivers, firmware, TPM enrolment, both playbook runs and the LUKS recovery key. Download it at a reviewed commit, read it, then run it as your user; re-run it after each stage until it reports done:

```bash
wget https://raw.githubusercontent.com/bruzit/infra/<commit>/install/bruzit-bootstrap
less bruzit-bootstrap
chmod +x bruzit-bootstrap
./bruzit-bootstrap
```

Otherwise, by hand: on a fresh system, install git and Ansible, then clone over HTTPS into `~/Projects`; the `git` role skips existing clones. apt ships ansible-core 2.20 from Ubuntu 26.04; on 24.04, use `pipx install ansible`.

```bash
sudo apt install -y git ansible-core
git clone https://github.com/bruzit/infra.git ~/Projects/infra
cd ~/Projects/infra
ansible-galaxy collection install --no-deps -r requirements.yaml
```

Add the host to [`inventory.yaml`](inventory.yaml) under `workstations`, `media` or `wsl`, then run the playbook locally; it authorizes the keys from `github.com/bruzina.keys` and installs the SSH server:

```bash
ansible-playbook -K -c local -l <host> site.yaml
```

After that, run it from any controller. It reaches SSH hosts by hostname; on Ubuntu 25.10 and newer it becomes root via `sudo.ws` automatically.

Add the host's ed25519 key to [`ssh_known_hosts`](ssh_known_hosts), the public registry of SSH host keys, read on the host itself, then open a PR:

```bash
echo "<host> $(cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)" >> ssh_known_hosts
```

Machines outside the playbook trust the hosts with `curl -fsS https://raw.githubusercontent.com/bruzit/infra/main/ssh_known_hosts >> ~/.ssh/known_hosts`.

### Controller

Every `workstations` and `wsl` host is a controller, a machine that runs Ansible: `pc4` is the primary one, `pc2` and `wsl-beta` are backups. The first local run installs gh (git credential helper) and direnv, and generates the SSH key `~/.ssh/id_ed25519` and the commit signing key `~/.ssh/id_ed25519_signing`. Log in to GitHub and register both keys; if you're already logged in, run `gh auth refresh -h github.com -s admin:public_key,admin:ssh_signing_key` first:

```bash
gh auth login -h github.com -p https -w -s admin:public_key,admin:ssh_signing_key
gh ssh-key add ~/.ssh/id_ed25519.pub -t <host>
gh ssh-key add ~/.ssh/id_ed25519_signing.pub --type signing -t <host>
gh auth refresh -h github.com -r admin:public_key,admin:ssh_signing_key
```

Clone the private repository with the shared Claude instructions; the next playbook run copies them to `~/.claude/CLAUDE.md` and replaces an existing file. Later, pull it before a run on the controller you run from, the playbook doesn't:

```bash
gh repo clone bruzit/claude-plugins-internal ~/Projects/claude-plugins-internal
```

Copy the `.env*` files and GitHub App PEMs from an existing controller into the matching checkouts under `~/Projects`, then run `direnv allow` in each. From an existing controller, re-run the playbook on the other SSH hosts so they authorize the new key, then verify:

```bash
ansible-playbook -K -l <host> site.yaml
ansible -m ping workstations:media
```

## Usage

### Provision Hosts

Define accounts once in [`group_vars/all/accounts.yaml`](group_vars/all/accounts.yaml); the playbook clones each account's `repositories` into `~/Projects`. Roles per group, from [`site.yaml`](site.yaml), which checks the tiers and imports one playbook per host class from [`playbooks/`](playbooks):

| Group                            | Roles                                                                                                                                                                                                                                        |
|----------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| All but `appliances`             | apt, users, coredump, sysctl, pam (last, one host at a time; strict on `media`, `cloud`)                                                                                                                                                     |
| All but `appliances`             | journald (persistent, 1 GB, log file permissions), file_audit (weekly report to the journal)                                                                                                                                                 |
| `cloud`, `prod` but `appliances` | alloy: node metrics and journal to Grafana Cloud                                                                                                                                                                                             |
| `workstations`, `wsl`            | SSH key, git (identity, SSH commit signing, clones), claude, direnv, starship, gh, bitwarden_cli, terraform, docker, jq, pwgen, yq, mc, tmux                                                                                                 |
| `workstations`, `media`, `cloud` | ssh_server, fail2ban, kernel_modules, tmp (tmpfs `/tmp`, `noexec` but on `workstations`; `/dev/shm` `noexec`), apparmor                                                                                                                      |
| `workstations`, `media`          | grub (10 s menu), nfs_client: `nas0` `mm` read-only; on `workstations` also `nas1` `mb`, `bruzit` read-write                                                                                                                                 |
| `workstations`                   | kde (screen lock ≤ 15 min, no removable-media automount), krusader, kdiff3, kget, krename, snap, obsidian, thunderbird, widelands, nerd_font, vscode, vscodium, google_chrome, bitwarden_chrome, openttd; unattended_upgrades without reboot |
| `workstations`                   | countersign: agent plans on Bitwarden, approved in `countersign serve`; restart it by hand after an update                                                                                                                                   |
| `pc0`, `pc2`                     | steam (Flatpak): Cities: Skylines                                                                                                                                                                                                            |
| `pc4`                            | molecule: Ansible role tests                                                                                                                                                                                                                 |
| All but `appliances`             | cron: tables for root only, crontabs only for root and admins                                                                                                                                                                                |
| `pc1`, `pc4`                     | ansible_pull: the host applies `site.yaml` from `main` to itself, weekly and on demand                                                                                                                                                       |
| `media`, `cloud`                 | unattended_upgrades with automatic reboot                                                                                                                                                                                                    |
| `media`                          | kodi_youtube, kodi_netflix: Kodi with YouTube, Netflix and InputStream Adaptive add-ons, web remote control, Avahi discovery                                                                                                                 |
| `k3s`                            | k3s, argocd; on `prod` also nfs_client, rsnapshot: etcd snapshots and volumes to the host's own `nas0` share, daily                                                                                                                          |
| `media`                          | wifi: `wlp1s0` joins the Wi-Fi network named in `.env`                                                                                                                                                                                       |
| `wsl`                            | wsl: systemd, snapd purged, Windows browser for `gh` and `xdg-open`; vault link; no nftables firewall                                                                                                                                        |

Always limit the run with `-l`. `-K` prompts for the sudo password; without a TTY, use a password file:

```bash
ansible-playbook -K -l <host> site.yaml
ANSIBLE_BECOME_PASSWORD_FILE=~/.ansible_become ansible-playbook -l <host> site.yaml
```

`pc1` and `pc4` also apply `main` themselves, on Sundays at 02:00 or after the next boot, so what is merged reaches them without a controller. To apply it at once, and to read the log:

```bash
ssh -t <host> sudo systemctl start ansible-pull
journalctl -u ansible-pull -e
sudo systemctl disable --now ansible-pull.timer # until the next run, also an on-demand one
```

To add a host, extend `hosts` in [`playbooks/ansible_pull.yaml`](playbooks/ansible_pull.yaml) and the secrets in [`group_vars/all/ansible_pull.yaml`](group_vars/all/ansible_pull.yaml), then run the playbook from a controller once. That run copies the host's secrets to its `/etc/ansible-pull.env`; repeat it after changing one. Pull runs skip the shared Claude instructions, which are in a private repository.

The playbook never undoes a role dropped from a host: uninstall its software by hand, then remove its nftables rules on the host. `/etc/nftables.d` must list only roles still applied; never remove `ssh_server.nft`, in `enforce` mode that locks SSH out.

```bash
ls /etc/nftables.d
sudo rm /etc/nftables.d/<role>.nft && sudo nft -f /etc/nftables.conf
```

Host notes:

- `workstations` except `pc0`, `pc2`: the first play fails unless `mokutil --sb-state` prints `SecureBoot enabled`. For a host that can't, exclude it in that play's `hosts` (`workstations:!<host>`).
- `workstations`: `/tmp` stays executable, unlike CIS 1.1.2.1.4, for the `claude` role, `go test` and `do-release-upgrade`; `udf` stays loadable for UDF discs and Windows ISO images.
- `media`, `cloud`: before `do-release-upgrade`, run `sudo mount -o remount,exec /tmp`; the next boot restores `noexec`.
- `pam`: 5 failed logins lock an account, root never. `media` and `cloud` unlock after 15 min, use umask 027 and log out idle shells after 15 min; `workstations` and `wsl` unlock after 1 min and keep Ubuntu's umask. SSH keys and `sudo` without a password still work while locked; `sudo faillock --user <user> --reset` or a reboot unlocks. `su` works only from root. Apply it alone with `playbooks/pam.yaml` instead of `site.yaml`.
- `workstations`, `media`: NAS shares mount under `/mnt/<nas>/<share>` on first access. Set up the NFS exports by hand in DSM, restricted to these hosts.
- `media`: set the Kodi web server password as `KODI_WEBSERVER_PASSWORD` and the Wi-Fi network as `WIFI_SSID`, `WIFI_PASSWORD` in `.env`. `pc1` outputs to its `HDMI-A-1` TV with HDMI audio.
- `k3s`: k3s, then Argo CD, which reconciles [`kubernetes/`](kubernetes) from `main`. The server token is the Bitwarden secure note `k3s Server Token <tier>`, read with `BW_SESSION` set. Create it by hand before the first run and never change it; a snapshot restore needs the same value. On `prod`, rsnapshot copies the etcd snapshots and all local-path volumes daily at 05:30 to `nas0` share `<host>.bup`, mounted at `/mnt/nas/<host>.bup`; create the share and its NFS export, read-write to that host only, squash `Map root to admin`, by hand in DSM. Heartbeat: `rsnapshot_last_success_timestamp_seconds`.
- `cloud`: `users` keeps only the GitHub keys and the CI key `bruzit-infra-ci` ([`group_vars/cloud/users.yaml`](group_vars/cloud/users.yaml)); keep it in step with `terraform/hetzner/main.tf`.
- `cloud`, `prod` but `appliances`: Grafana Cloud stack endpoints for Alloy are in [`group_vars/all/alloy.yaml`](group_vars/all/alloy.yaml). Each host pushes with its own token, the Bitwarden secure note `Grafana Cloud Token <host>`, read with `BW_SESSION` set; `cloud` hosts share their tier's token `Grafana Cloud Token <tier>` ([`group_vars/cloud/alloy.yaml`](group_vars/cloud/alloy.yaml)), in CI the secret `GRAFANA_CLOUD_TOKEN` of the environments `<tier>` and `<tier>-plan`. Create tokens by hand in the Grafana Cloud access policy `hosts` (scopes `metrics:write`, `logs:write`), named after the host or tier, expiring after 1 year.
- `wsl`: `~/Documents/mb` links to the Obsidian vault on the Windows side; set its path as `WSL_VAULT` in `.env`. After the first run, run `wsl --shutdown` from Windows. `ansible.builtin.reboot` refuses local connections, so keep `system_reboot_when_needed` false and reboot by hand after kernel upgrades. `wsl-beta` resolves DNS via the WSL NAT gateway. I deliberately skip the default-deny inbound nftables firewall here: WSL NAT exposes the host only to Windows, whose firewall applies, so the `nftables` role is off on WSL by default.

### Claude Code Status Line

The playbook installs [`claude/statusline`](claude/statusline) as `~/.claude/statusline` (`claude_statusline_src` in [`group_vars/all/claude.yaml`](group_vars/all/claude.yaml)). It needs `jq`; `git` and `timeout` are optional. It prints two rows above Claude Code's mode row. Percentages are green below 50 %, yellow from 50 %, red from 80 %; `–` means no data.

![Claude Code with the status line: model and directory row, context, cache and rate limit row, Claude Code's mode row below](claude/statusline.png)

| Row 1          | Meaning                                                                      |
|----------------|------------------------------------------------------------------------------|
| **Opus 5.5**   | Model                                                                        |
| &#x26A1;       | Fast mode on                                                                 |
| ∅ think        | Thinking off                                                                 |
| · medium       | Effort level                                                                 |
| `~/Projects/x` | Working directory, original one in a worktree; `…` = truncated from the left |
| +N             | Added directories                                                            |

| Row 2                      | Meaning                                                                            |
|----------------------------|------------------------------------------------------------------------------------|
| ctx ██░░░░░░░░ 21% 208k/1M | Context window used, input tokens / window size                                    |
| ⚑                          | Over 200k tokens                                                                   |
| ⚠ /compact                 | Context ≥ 80 % used                                                                |
| cache ✓ 59m                | Prompt cache warm, minutes left; yellow ≤ 10 min (≤ 2 min for 5m TTL), red < 1 min |
| cache ✗ 150k               | Prompt cache cold, tokens to re-cache                                              |
| 42% ⚠ cause                | Cache hit ratio < 80 % with misses, top miss cause                                 |
| 5h 4% ↻ 13:10              | 5-hour rate limit used, reset time                                                 |
| 7d 14% ↻ Tue 21:00         | 7-day rate limit used, reset time                                                  |
| ▲                          | Rate limit used ahead of even pace by more than 5 points                           |
| $ 30% ↻ …                  | Spend limit used, reset time                                                       |

| Row 2, right   | Meaning                                                                                                     |
|----------------|-------------------------------------------------------------------------------------------------------------|
| `main` ✱ ↑1 ↓2 | Git branch (short commit when detached), uncommitted changes, commits ahead, behind                         |
| ⎇ name         | Worktree                                                                                                    |
| #12 ✓ approved | Pull request (`!12` = GitLab merge request), clickable; ✓ approved, ● pending, ✗ changes requested, ◌ draft |

On a narrow terminal, it drops token counts first, then the 7-day reset time, cache miss cause and spend reset time; the right segment drops the pull request label, then moves to a third row.

### Claude Code Permissions

`claude_permissions` in [`group_vars/all/claude.yaml`](group_vars/all/claude.yaml) holds the agent permission rules. The playbook writes them to `~/.claude/settings.json` on every host with the `claude` role. A group with its own `claude_settings`, such as `wsl`, sets `permissions` to `claude_permissions`. The role replaces lists, so the next run drops a deny or ask rule added by hand.

- Denied, secrets: `bw`, `env`, `printenv` (also through `direnv exec`), `terraform state`, `show` and `output`, reads of `.env` files, PEMs, Terraform state and `Secrets` directories.
- Denied, changes to infrastructure: `terraform apply` and `destroy`. Run them in your own terminal.
- Ask first: `ansible-playbook`, `gh pr merge`, `gh workflow run`, `gh api` writes, push to `main`, changes through the Google connectors.

The `Bash` rules match command text. They stop the usual form of a command and are [not a security boundary](https://code.claude.com/docs/en/permissions#bash-rule-limits):

- Not matched: the same program started another way (`bash -c`, `gh -R <repo> pr merge`), `gh api` fields before the path or attached to the flag (`-fkey=value`), a bare `git push` on `main`, a script that reads a denied file.
- Matched by accident: a rule also sees the whole compound command, so a command that starts with `terraform` and has the word `state`, `show`, `output`, `apply` or `destroy` later, such as `terraform plan | grep output` or `terraform fmt && git commit -m "show the plan"`, is denied. Run the commands separately. `gh api --method GET` asks; put the parameters in the URL (`?key=value`).

### Cloud

[`terraform/hetzner/`](terraform/hetzner) manages one Terraform workspace per tier, each in its own Hetzner Cloud project ("BruzIT Test", "BruzIT Prod"), with the tier's resources in `<tier>.tfvars`. `test` has server `cloud0` (`cx23`, `hel1`, Ubuntu 26.04), a firewall allowing only SSH (22/tcp, key-only) and ICMP inbound and, as the host nftables baseline, only DNS (53, 853/tcp), HTTP(S), NTP (123/udp, NTS 4460/tcp) and ICMP outbound, and an SSH key per key on `github.com/bruzina.keys`, plus the CI key `bruzit-infra-ci` (private half in the environment secret `SSH_PRIVATE_KEY` and the Bitwarden secure note `SSH CI bruzit/infra`).
cloud-init creates user `mb` with those keys and passwordless sudo, and disables root and password login. `prod` has the DNS zones, record sets keyed `<name> <type>` (`bruzit.com`, `bruzit.cz`, `bruzina.com`, `cronobot.com`, `xebis.com`: null MX, SPF and DMARC rejecting all mail; `bruzinovi.cz` empty); zones are delete-protected, and the output `nameservers` lists the nameservers to delegate to at the registrar. State lives in the R2 bucket `bruzit-terraform-hetzner-<tier>` (`$AWS_BUCKET`). Addresses are private: outputs are sensitive and the workflow masks IP addresses.

Credentials come from direnv: `.env` (shared, from `.env.tmpl`) and `.env.<env>.<mode>` (from `.env.<env>.<mode>.tmpl`), selected by `TF_ENV` (default `test`) and `TF_MODE` (`plan`, the default, with read-only tokens, or `apply` with read-write tokens). The templates hold placeholders; take `AWS_BUCKET`, `GITHUB_APP_ID` and `GITHUB_APP_INSTALLATION_ID` from the variables `AWS_TF_BUCKET`, `GH_TF_APP_ID` and `GH_TF_APP_INSTALLATION_ID` of the matching GitHub environment (`test-plan`, `test`, `prod-plan`, `prod`, `cloudflare-prod-plan`, `cloudflare-prod`), e.g. `gh variable get AWS_TF_BUCKET --repo bruzit/infra --env test-plan`.

Bootstrap each tier's workspace once; the read-only R2 token can't create it:

```bash
TF_ENV=prod TF_MODE=apply direnv exec . terraform -chdir=terraform/hetzner init -backend-config="bucket=$AWS_BUCKET"
```

Plan, apply and destroy locally:

```bash
terraform -chdir=terraform/hetzner init -backend-config="bucket=$AWS_BUCKET"
terraform -chdir=terraform/hetzner plan -lock=false -var-file="$TF_WORKSPACE.tfvars"
TF_MODE=apply direnv exec . terraform -chdir=terraform/hetzner apply -var-file="$TF_WORKSPACE.tfvars"
TF_MODE=apply direnv exec . terraform -chdir=terraform/hetzner destroy -var-file="$TF_WORKSPACE.tfvars"
```

SSH in: `ssh mb@"$(terraform -chdir=terraform/hetzner output -json ipv4_address | jq -r .cloud0)"`.

The hcloud inventory plugin discovers the servers ([hetzner.hcloud: hcloud inventory plugin documentation](https://docs.ansible.com/ansible/latest/collections/hetzner/hcloud/hcloud_inventory.html)) via [`hcloud.yaml`](hcloud.yaml) with `HCLOUD_TOKEN`. Servers labeled `role=cloud` form the inventory group `cloud`; their `env` label (the Terraform workspace, i.e. the tier) sets the tier group and `bruzit_tier`. Ansible reaches them by public IPv4 as `mb` (passwordless sudo, no `-K`). `hcloud.yaml` isn't in `ansible.cfg` because it fails without a token, so pass both inventories. `TF_ENV` picks the token and so the Hetzner project; `-l 'cloud:&<env>'` guards against a mismatched `TF_ENV`, which then selects no hosts. The `Ansible` workflow converges the tier's cloud hosts after each `Terraform` apply, on pushes to `main` (`prod`) and on dispatch, after approval in the tier's environment; pull requests run it in check mode against `test`. It skips tiers without servers and connects with the environment secret `SSH_PRIVATE_KEY`. Converge locally:

```bash
TF_ENV=test direnv exec . ansible-playbook -i inventory.yaml -i hcloud.yaml -l 'cloud:&test' site.yaml
```

WireGuard: the hub is the server with `wireguard_hub = true` in the tfvars (label `wireguard=hub`, group `wireguard_hub`); peers are the `wireguard` group, each with `wireguard_address` and `wireguard_public_key` in `host_vars`. The preshared key per spoke is `WIREGUARD_PSK_<HUB>_<SPOKE>` in `.env`, and in the GitHub environment secrets for CI. The hub's private key is `WIREGUARD_PRIVATE_KEY_<HUB>`, from the Bitwarden secure note `<hub> WireGuard`, in the same places, so a rebuilt hub keeps its public key. A new spoke generates its key on the first run, which then fails on the missing public key; commit the printed key and run again. `wsl-beta` doesn't start the tunnel at boot: `sudo systemctl start wg-quick@wg0` outside the employer network.

Then run the workflow with `destroy`. Unknown host keys are accepted on first contact; if a recycled address comes with a changed key, run `ssh-keygen -R <address>`.

[`terraform/cloudflare/`](terraform/cloudflare) manages the Cloudflare account: the R2 state buckets `bruzit-terraform-<technology>-<tier>` (jurisdiction `eu`, its own included), a bucket-scoped R2 token per GitHub environment (`R` reads, `RW` writes), its own read-only provider token and the Pages deploy tokens. It also manages the Cloudflare Pages project `martin-bruzina-cz` (direct upload, production branch `main`) and its custom domain `martin.bruzina.cz`. The domain's CNAME to `martin-bruzina-cz.pages.dev` lives in the Hetzner `prod` zone. Add the domain before the CNAME: the CNAME alone returns Cloudflare error 522. It writes the tokens to the GitHub environment secrets through the GitHub App `bruzit-secrets`, its own to the `infra` environments `cloudflare-prod-plan` and `cloudflare-prod`; the sensitive outputs `r2` and `api_tokens` hold them for local runs. Permission groups are looked up by name from the Cloudflare API. It runs locally with `TF_ENV=cloudflare` (`.env.cloudflare.<mode>` from `.env.cloudflare.<mode>.tmpl`).

Cloudflare doesn't let a token create a token that manages tokens, so the apply token is made by hand: account token `BruzIT Cloudflare API Prod RW` (Account API Tokens Edit, Workers R2 Storage Edit, Cloudflare Pages Edit, Account Settings Read; expiry at most one year). Bootstrap once with it as `CLOUDFLARE_API_TOKEN`, on local state since the state bucket doesn't exist yet:

```bash
printf 'terraform {\n  backend "local" {}\n}\n' > terraform/cloudflare/backend_override.tf
TF_ENV=cloudflare TF_MODE=apply direnv exec . terraform -chdir=terraform/cloudflare init
TF_ENV=cloudflare TF_MODE=apply direnv exec . terraform -chdir=terraform/cloudflare apply
terraform -chdir=terraform/cloudflare output -json
```

Fill `.env.cloudflare.<mode>` from the outputs, then move the state into its bucket:

```bash
rm terraform/cloudflare/backend_override.tf
TF_ENV=cloudflare TF_MODE=apply direnv exec . terraform -chdir=terraform/cloudflare init -migrate-state -backend-config="bucket=$AWS_BUCKET"
```

The `Terraform Cloudflare` workflow plans pull requests, pushes to `main`, manual runs and weekly, the weekly plan failing on drift; if the plan has changes, it applies pushes to `main` and manual runs on `main` after approval in the `cloudflare-prod` environment. Its logs show only the changed addresses and the `Plan:` line. It refuses to replace or delete its own tokens; apply those changes locally:

```bash
TF_ENV=cloudflare direnv exec . terraform -chdir=terraform/cloudflare plan -lock=false
TF_ENV=cloudflare TF_MODE=apply direnv exec . terraform -chdir=terraform/cloudflare apply
```

## Support

[Open a GitHub issue](../../issues). This repository is a demo, a reference implementation of BruzIT products in use, so I answer best effort.

## Testing

Pull requests run MegaLinter (Ansible, Terraform, YAML, Markdown, GitHub Actions) and Terraform `fmt`, `validate` and `test` with mocked providers. Run the Terraform tests locally:

```bash
terraform -chdir=terraform/hetzner init -backend=false && terraform -chdir=terraform/hetzner test
terraform -chdir=terraform/cloudflare init -backend=false && terraform -chdir=terraform/cloudflare test
```

## Integration and Deployment

| Workflow                                                            | Trigger                              | Purpose                                                                                                                                                                          |
|---------------------------------------------------------------------|--------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [MegaLinter](.github/workflows/megalinter.yaml)                     | Pull request                         | Lint changed files; required check `Required (MegaLinter)`                                                                                                                       |
| [Terraform Test](.github/workflows/terraform-test.yaml)             | Pull request                         | Terraform `fmt`, `validate`, `test`; required check `Required (Terraform Test)`                                                                                                  |
| [MegaLinter Scheduled](.github/workflows/megalinter-scheduled.yaml) | Weekly, Monday 06:31 UTC; manual     | Lint the whole codebase                                                                                                                                                          |
| [Semantic Release](.github/workflows/semantic-release.yaml)         | Push to `main`                       | Version, changelog and GitHub release                                                                                                                                            |
| [Terraform](.github/workflows/terraform.yaml)                       | Pull request, push to `main`, manual | `Plan` read-only in `<tier>-plan` (pull requests: `test` and `prod`); `Apply` after approval of `<tier>` (push: `prod`; manual: tier, `apply` or `destroy`, destroy only `test`) |
| [Grype](.github/workflows/grype.yaml)                               | Pull request, weekly, manual         | Scan the Home Assistant image with Grype, on pull requests only when `kubernetes/` changes; fails on fixable Critical vulnerabilities, not a required check                      |

The `Terraform` workflow writes the IP-masked plan to the job summary; `Apply` plans again before applying or destroying. Destroy promptly after testing; the server is billed hourly.

## Contributing

Open a pull request to `main`. Write commits per the [Conventional Commits 1.0.0 specification](https://www.conventionalcommits.org/en/v1.0.0/); semantic-release sets the version and changelog from them.

## License and Copyright

MIT License: [`LICENSE`](LICENSE)  
Copyright © 2026 Martin Bružina

## References

- [BruzIT Ansible Collection](https://github.com/bruzit/ansible-collection)
- [BruzIT GitHub Actions and Workflows](https://github.com/bruzit/github-actions-and-workflows)
- [hetznercloud/hcloud: Terraform provider documentation](https://registry.terraform.io/providers/hetznercloud/hcloud/latest/docs)

## Stats

| Metric           | Badges                                                                                                                                                                                                                                                                                                                                                                                                                     |
|------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Commits          | [![Commits total](https://img.shields.io/github/commit-activity/t/bruzit/infra?label=commits%20total)](https://github.com/bruzit/infra/commits/main)                                                                                                                                                                                                                                                                       |
| Issues           | [![Issues open](https://img.shields.io/github/issues/bruzit/infra?label=issues)](https://github.com/bruzit/infra/issues) [![Issues total](https://img.shields.io/github/issues-search?query=repo%3Abruzit%2Finfra%20is%3Aissue&label=issues%20total)](https://github.com/bruzit/infra/issues?q=is%3Aissue)                                                                                                                 |
| Pull requests    | [![Pull requests open, not draft](https://img.shields.io/github/issues-search?query=repo%3Abruzit%2Finfra%20is%3Apr%20is%3Aopen%20draft%3Afalse&label=PRs%20open)](https://github.com/bruzit/infra/pulls?q=is%3Apr+is%3Aopen+draft%3Afalse) [![Pull requests total](https://img.shields.io/github/issues-search?query=repo%3Abruzit%2Finfra%20is%3Apr&label=PRs%20total)](https://github.com/bruzit/infra/pulls?q=is%3Apr) |
| Checks on `main` | [![Checks on main](https://img.shields.io/github/check-runs/bruzit/infra/main?label=checks%20%28main%29)](https://github.com/bruzit/infra/actions?query=branch%3Amain)                                                                                                                                                                                                                                                     |
| Releases         | [![Latest release](https://img.shields.io/github/v/release/bruzit/infra)](https://github.com/bruzit/infra/releases/latest) [![Commits since latest release](https://img.shields.io/github/commits-since/bruzit/infra/latest)](https://github.com/bruzit/infra/releases)                                                                                                                                                    |
| Community        | [![Stargazers](https://img.shields.io/github/stars/bruzit/infra)](https://github.com/bruzit/infra/stargazers) [![Forks](https://img.shields.io/github/forks/bruzit/infra)](https://github.com/bruzit/infra/forks) [![Contributors](https://img.shields.io/github/contributors/bruzit/infra)](https://github.com/bruzit/infra/graphs/contributors)                                                                          |
