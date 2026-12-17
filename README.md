# Africanking

> **BeEnergy — cooperative generation credit management on Stellar.**

[![Live Demo](https://img.shields.io/badge/🌐_Live_Demo-be--energy--six.vercel.app-00537A?style=for-the-badge)](https://be-energy-six.vercel.app)
[![Network](https://img.shields.io/badge/Stellar-Testnet-FFD500?style=for-the-badge&logo=stellar)](https://stellar.org)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue?style=for-the-badge)](LICENSE)

---

## Recognition

| Award | Event |
|-------|-------|
| 🥇 **Featured Project** | [Stellar Buenos Aires Hackathon 2025](https://dorahacks.io/buidl/36793) |
| 🏅 **Innovation Certificate** | Stellar Jury — Buenos Aires 2025 |
| 🌍 **Selected** | [ClimateLaunchpad 2026](https://climatelaunchpad.org/) — world's largest green startup competition, powered by Climate-KIC & Chrysalis LEAP |

---

## The Problem

Electricity cooperatives in Argentina generate renewable energy and share it among members under Ley 27.424. Splitting that generation fairly and verifiably is still a manual, spreadsheet-driven process:

- No standardized way to record per-member generation credits
- No verifiable, auditable record that members can inspect independently
- Paper-based billing reconciliation that is slow and error-prone
- No digital tooling equivalent to what the Brazilian market already has (Exa Energia, Nex Energy)

BeEnergy closes that gap.

---

## The Solution

BeEnergy is a cooperative management dashboard combined with on-chain generation credit infrastructure on **Stellar**.

Each kWh recorded by a cooperative becomes a **generation credit**: a verifiable, on-chain record tied to a real meter, a real cooperative, and a real time period — assigned proportionally to the cooperative's members.

```
Smart meter sends reading → POST /api/meters/readings
         ↓
BeEnergy validates & mints a generation credit on Stellar (1 token = 1 kWh)
         ↓
Credit is distributed to cooperative members by participation %
         ↓
Each member can verify their balance on-chain
         ↓
Credit backs the member's billing adjustment — auditable, immutable
```

The credit stays inside the cooperative. It is a record of generation and allocation, not a product sold to an external buyer.

> **What BeEnergy records are not:** A BeEnergy token is not an I-REC, not an ESG certificate, and not a Scope 2 claim. I-REC certificates in Argentina are issued by IRAM and registered in Evident — a separate system. See `docs/domain-model.md`.

---

## How It Works

### For Cooperatives

```
1. Register the cooperative on BeEnergy
2. Add smart meters (or use the testnet meter simulator)
3. Meters send generation readings automatically via API
4. BeEnergy records generation credits on Stellar and distributes them to members
5. Manage members, view generation stats, track credit history
```

### Authentication

BeEnergy supports two access methods:

**Email + OTP** (for cooperative admins and members)
```
/login → OTP sent → verified → JWT issued → /dashboard
```
> Demo: `demo@beenergy.coop` / `Demo2026!`

**Stellar Wallet** (for members with Freighter / xBull / Lobstr)
```
Connect wallet → Server issues challenge → User signs with private key
→ Signature verified on-chain → JWT issued → /dashboard
```

Both methods issue the same JWT and give full platform access.

---

## Stellar Integration

Stellar is load-bearing infrastructure, not a wrapper:

| What | How |
|------|-----|
| **Credit issuance** | Mint SEP-41 tokens on Stellar Testnet |
| **On-chain burn** | Retire a credit (permanently auditable) |
| **Member allocation** | `energy_distribution` contract splits tokens by participation % |
| **Governance** | `community_governance` contract for cooperative proposals |
| **Wallet auth** | Challenge-response signature verification |
| **Token standard** | SEP-41 (fungible) with OpenZeppelin Stellar Pausable + Upgradeable |

### Deployed Contracts — Stellar Testnet

| Contract | Address | Purpose |
|----------|---------|---------|
| `energy_token` | [`CCYOVOFD...MRPBA6`](https://stellar.expert/explorer/testnet/contract/CCYOVOFDJ5BVBSI6HADLWETTUF3BU423MEAWBSBWV2X5UVNKSJMRPBA6) | SEP-41 token — 1 token = 1 kWh generation credit |
| `energy_distribution` | [`CBTDPLFN...NX2UDZ`](https://stellar.expert/explorer/testnet/contract/CBTDPLFNFGWVOD4HXDKW4EH5L3D2YGOY5CWTFCJM5TEWFL4VQTNX2UDZ) | Distributes credits to members proportionally |
| `community_governance` | [`CCH2EXXN...BJD6YI`](https://stellar.expert/explorer/testnet/contract/CCH2EXXNSDW2BAKBIPFAG6CCZS6LV4VJFUP2CZZCW5LEY4JOAXBJD6YI) | Cooperative on-chain governance (proposals; voting WIP) |

Built with **OpenZeppelin Stellar Contracts v0.5.1** + **Soroban SDK 23.1.0** — 65 tests passing.

---

## Live Demo

**Platform:** https://be-energy-six.vercel.app  
**Network:** Stellar Testnet  
**Demo login:** `demo@beenergy.coop` / `Demo2026!`

**[Watch Demo Video →](https://www.youtube.com/watch?v=c5avxNUI18Y)**

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Blockchain | Stellar Testnet (Soroban smart contracts) |
| Smart Contracts | Rust + OpenZeppelin Stellar v0.5.1 |
| Token Standard | SEP-41 fungible token |
| Frontend | Next.js 16 + React 19 + TypeScript |
| Styling | Tailwind CSS v4 + shadcn/ui |
| Auth | JWT + Stellar wallet signature challenge |
| Wallet Support | Freighter, xBull, Lobstr (via Stellar Wallets Kit) |
| Backend | Standalone Next.js API service + Supabase |
| Deployment | Vercel |
| Monorepo | Turborepo + pnpm |

---

## Monorepo Structure

```
Africanking/
├── apps/
│   ├── contracts/           # Soroban smart contracts (Rust)
│   │   ├── energy_token/         # SEP-41 generation credit token
│   │   ├── energy_distribution/  # Member allocation logic
│   │   ├── community_governance/ # Cooperative proposals (voting WIP)
│   │   └── cooperative_factory/  # Factory for per-coop deployments (implemented, not deployed)
│   ├── api/                 # Standalone Next.js API service (port 3001)
│   └── web/                 # Next.js dashboard (port 3000)
│       ├── app/             # App Router pages
│       ├── components/      # UI components
│       └── lib/             # Auth, wallet, Stellar utils
├── packages/
│   └── stellar/             # Shared wallet & config utilities
├── scripts/
│   ├── generate-manifest.ts # Build provenance manifest
│   ├── smart-meter-mock.ts  # Meter simulator (testnet)
│   └── simulate-testnet.ts  # Testnet simulation (legacy)
├── docs/
│   ├── domain-model.md          # Legal/regulatory model for Argentina GD
│   ├── architecture-map.md      # Service boundaries, routes, responsibility map
│   └── releases/
│       ├── api-rollout-policy.md    # Expand-migrate-contract, deprecation policy
│       └── build-provenance.md      # Release manifest and /api/health
└── tooling/
```

For a detailed service map, routes, and data ownership, see [`docs/architecture-map.md`](docs/architecture-map.md).

---

## Quick Start

```bash
git clone https://github.com/daree-dev/Africanking.git
cd Africanking
pnpm install
# Copy and fill required values
cp apps/api/.env.example apps/api/.env.local
cp apps/web/.env.example apps/web/.env.local
pnpm dev
```

Frontend: `http://localhost:3000`  
API: `http://localhost:3001`

**Build and test contracts:**
```bash
cd apps/contracts
stellar contract build
cargo test
```

**Deploy the cooperative contracts to Testnet:** see
[`apps/contracts/DEPLOYMENT.md`](apps/contracts/DEPLOYMENT.md) for secure key
setup, dry-run previews, deployment, and generated manifests. The deployment
flow supports cooperative member generation-credit allocation; it is not an
external certificate marketplace or I-REC/ESG certification.

API and web tests run in CI on every pull request (`.github/workflows/ci.yml`).
The workflow installs with a frozen lockfile (`pnpm install --frozen-lockfile`),
caches the pnpm store, and fails the PR on any regression.

---

## Environment Variables — Ownership & Rotation Matrix

This matrix is the source of truth for configuration. It is kept in sync with
`apps/api/.env.example`, `apps/web/.env.example`, and the runtime config reads in
`apps/api/lib/config.ts` and `apps/web/lib/config.ts`. Verify with:

```bash
# Compare documented names against both example files
grep -oE '^[A-Z0-9_]+' apps/api/.env.example apps/web/.env.example | sort -u
# Confirm runtime reads match the documented names
grep -rhoE 'process\.env\.[A-Z0-9_]+' apps/api apps/web --include='*.ts' --include='*.tsx' | sort -u
```

### Ownership, environments, secrecy, and defaults

| Variable | Owning service | Required in | Secrecy | Safe default / behavior when unset |
|----------|----------------|-------------|---------|--------------------------------------|
| `NEXT_PUBLIC_API_URL` | web | dev, staging, prod | Public (inlined into client bundle) | `http://localhost:3001` in dev; **required** in prod — build fails clearly if missing |
| `NEXT_PUBLIC_STELLAR_NETWORK` | web | dev, staging, prod | Public | `testnet`; invalid values fail fast at startup |
| `NEXT_PUBLIC_STELLAR_RPC_URL` | web | dev, staging, prod | Public | Stellar testnet RPC; **required** in prod |
| `NEXT_PUBLIC_ENERGY_TOKEN_CONTRACT_ID` | web | dev, staging, prod | Public | Unset → credit views render as inactive with a clear "not configured" notice |
| `NEXT_PUBLIC_ENERGY_DISTRIBUTION_CONTRACT_ID` | web | dev, staging, prod | Public | Unset → distribution views inactive |
| `NEXT_PUBLIC_COMMUNITY_GOVERNANCE_CONTRACT_ID` | web | dev, staging, prod | Public | Unset → governance views inactive |
| `NEXT_PUBLIC_SUPABASE_URL` | web | dev, staging, prod | Public | **Required** in prod; missing fails the build with an explicit error |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | web | dev, staging, prod | Public (RLS-protected) | **Required** in prod; missing fails the build |
| `NEXT_PUBLIC_DFNS_APP_ID` | web | optional | Public | Unset → DFNS wallet integration stays inactive |
| `NEXT_PUBLIC_DEFINDEX_VAULT_ID` | web | optional | Public | Unset → DeFindex vault integration stays inactive |
| `API_PORT` | api | dev, staging, prod | Non-secret | `3001` |
| `API_BASE_URL` | api | dev, staging, prod | Non-secret | `http://localhost:3001`; **required** in prod |
| `JWT_SECRET` | api | dev, staging, prod | **Secret** | Dev-only fallback; **required** in prod — API refuses to start without it |
| `JWT_EXPIRES_IN` | api | dev, staging, prod | Non-secret | `7d` |
| `SUPABASE_URL` | api | dev, staging, prod | Non-secret | **Required** in prod; startup fails clearly if missing |
| `SUPABASE_SERVICE_ROLE_KEY` | api | dev, staging, prod | **Secret** (bypasses RLS) | **Required** in prod; startup fails clearly if missing |
| `STELLAR_NETWORK` | api | dev, staging, prod | Non-secret | `testnet` |
| `STELLAR_RPC_URL` | api | dev, staging, prod | Non-secret | Stellar testnet RPC; **required** in prod |
| `STELLAR_HORIZON_URL` | api | dev, staging, prod | Non-secret | Stellar testnet Horizon |
| `STELLAR_NETWORK_PASSPHRASE` | api | dev, staging, prod | Non-secret | Testnet passphrase; must match `STELLAR_NETWORK` |
| `ENERGY_TOKEN_CONTRACT_ID` | api | dev, staging, prod | Non-secret | Unset → minting endpoints return `503` with "contract not configured" |
| `ENERGY_DISTRIBUTION_CONTRACT_ID` | api | dev, staging, prod | Non-secret | Unset → distribution endpoints inactive (`503`) |
| `COMMUNITY_GOVERNANCE_CONTRACT_ID` | api | dev, staging, prod | Non-secret | Unset → governance endpoints inactive (`503`) |
| `COOPERATIVE_FACTORY_CONTRACT_ID` | api | optional | Non-secret | Unset → factory deployment endpoint inactive |
| `STELLAR_ADMIN_SECRET_KEY` | api | dev, staging, prod | **Secret** (signs mint/burn) | Unset → write operations disabled; **required** in prod for credit issuance |
| `METER_API_KEY` | api | dev, staging, prod | **Secret** (shared with meters) | Unset → `/api/meters/readings` rejects with `401`; **required** in prod |
| `DFNS_API_KEY` | api | optional | **Secret** | Unset → DFNS integration inactive |
| `DFNS_APP_ID` | api | optional | Non-secret | Unset → DFNS integration inactive |
| `DEFINDEX_API_KEY` | api | optional | **Secret** | Unset → DeFindex integration inactive |
| `DEFINDEX_VAULT_ID` | api | optional | Non-secret | Unset → DeFindex integration inactive |
| `RESEND_API_KEY` | api | dev, staging, prod | **Secret** | Unset → OTP emails logged to console in dev; **required** in prod |
| `EMAIL_FROM` | api | dev, staging, prod | Non-secret | `BeEnergy <no-reply@beenergy.coop>` |
| `SENTRY_DSN` | api, web | optional | Non-secret (write-only ingest key) | Unset → error reporting disabled |
| `LOG_LEVEL` | api | dev, staging, prod | Non-secret | `info` |

### Required vs. optional behavior

- **Required production values** (`JWT_SECRET`, `SUPABASE_URL`,
  `SUPABASE_SERVICE_ROLE_KEY`, `STELLAR_ADMIN_SECRET_KEY`, `METER_API_KEY`,
  `RESEND_API_KEY`, `API_BASE_URL`, `STELLAR_RPC_URL`, and the web
  `NEXT_PUBLIC_*` API/Supabase values) are validated at startup. When any is
  missing in `NODE_ENV=production`, the service exits non-zero with a message
  naming the missing variable — it never silently falls back to a dev default.
- **Optional integrations** (DFNS, DeFindex, cooperative factory, Sentry) are
  marked inactive when unconfigured: their routes return `503` with an explicit
  "integration not configured" body and their UI surfaces show a disabled state.
  They never throw at import time.
- **Public (`NEXT_PUBLIC_*`) values** are compiled into the browser bundle and
  must never hold secrets. Anything secret belongs in the API service only.

### Rotation procedure (sensitive values)

Rotate `JWT_SECRET`, `SUPABASE_SERVICE_ROLE_KEY`, `STELLAR_ADMIN_SECRET_KEY`,
`METER_API_KEY`, `RESEND_API_KEY`, `DFNS_API_KEY`, and `DEFINDEX_API_KEY` on a
schedule and immediately on suspected exposure.

1. **Generate** the new value (e.g. `openssl rand -base64 48` for `JWT_SECRET`;
   for Stellar keys use a fresh keypair and fund/authorize it per
   `apps/contracts/DEPLOYMENT.md`).
2. **Stage** the new value alongside the old one where dual-read is supported
   (`JWT_SECRET` accepts a comma-separated list during rollout; `METER_API_KEY`
   accepts old+new during a meter fleet rollout).
3. **Deploy** the API first, then the web app, then update external callers
   (meters, email provider, DFNS/DeFindex dashboards).
4. **Verify** with `curl -fsS $API_BASE_URL/api/health` and a smoke login; confirm
   no `401`/`503` regressions in logs.
5. **Revoke** the old value at the provider and remove it from the env list.
6. **Record** the rotation date and operator in the ops log.

### Incident response for leaked secrets

1. **Contain** — revoke the exposed credential at its source (Supabase, Stellar
   key, Resend, DFNS, DeFindex, meter fleet) before anything else.
2. **Rotate** — issue a replacement following the procedure above; for
   `STELLAR_ADMIN_SECRET_KEY`, pause minting (`energy_token` pausable) until the
   new key is active.
3. **Assess** — review API/DB logs for use of the leaked value; check for
   unauthorized mints, burns, or member allocations.
4. **Notify** — inform cooperative admins if member data or credits may be
   affected; follow `docs/operations/runbooks.md` for escalation.
5. **Close out** — document timeline, root cause, and the rotation in the ops
   log; add a regression check if the leak came from a config gap.

---

## Service-Level Objectives & Degradation Policy

Operational targets for the cooperative-management platform. Generation credits
are assigned to cooperative members; this is not an external certificate
marketplace or a claim of I-REC/ESG certification.
