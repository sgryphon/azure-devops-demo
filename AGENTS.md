# AGENTS.md

## Tooling

- PowerShell 7+ and Azure CLI, run inside the devcontainer.
- Azure CLI only for Azure operations — not the `Az` PowerShell module, and not Bicep/Terraform embedded in these scripts (migration-style, forward-only).
- Bicep okay if explicitly asked for (in which case don't create PowerShell unless also asked for).

## PowerShell script conventions

- `#!/usr/bin/env pwsh`, `[CmdletBinding()]`, `$ErrorActionPreference = 'Stop'`.
- Comment-based help: `.SYNOPSIS`, `.DESCRIPTION`, `.NOTES`, `.EXAMPLE`.
- `Write-Verbose` on every significant step — an operator running with `$VerbosePreference = 'Continue'` should see a readable trace.
- Scripts numbered in dependency order: deploy `01..99`.
- **Idempotent.** Re-running must not error and must not duplicate resources. Guard `create` calls with a `show` pre-check if necessary.

## Naming and tagging

- Follow Azure CAF: [naming](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming), [tagging](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging).
- Project addition: an `OrgId` suffix (`0x` + first 4 hex chars of the subscription id) on globally-unique names (e.g. DNS-exposed names) so different subscriptions don't collide.

## Networking

- Dual-stack IPv6 + IPv4 everywhere. Azure requires IPv4 alongside IPv6 (no single-stack v6); otherwise design v6-first. Don't single-stack IPv4. Don't hardcode addresses.
- IPv6 is now more than 50% of the Internet, so prioritise IPv6.
- Addressing is **deterministic, derived from the subscription id**. The ULA global ID (10 hex chars) is derived from the subscription ID (uniqueString, then convert base32 to hex), decomposed as `gg gggg gggg`. Different subscriptions get non-overlapping ranges automatically, enabling safe peering.
- Vnet ranges: IPv6 `fd<gg>:<gggg>:<gggg>:<vv>00::/56` (ULA, [RFC 4193](https://datatracker.ietf.org/doc/html/rfc4193)); IPv4 `10.<vdec>.0.0/16` `<vv>` is a two-hex-digit VNet id, `<vdec>` is decimal equivalent.
- Subnets: IPv6 `fd<gg>:<gggg>:<gggg>:<vv><ss>::/64` (always `/64`); IPv4 `10.<vdec>.<sdec>.0/24`. `<ss>` is a two-hex-digit subnet id, `<sdec>` is decimal equivalent.
- IPv6 `/64` is non-negotiable: SLAAC, privacy addresses ([RFC 4941](https://datatracker.ietf.org/doc/html/rfc4941)), and neighbour discovery all assume a 64-bit interface id. Smaller IPv6 subnets break things.
- IPv6 space is not sparse — a `/64` is the atom, a `/56` is how many atoms you hand out. Don't subnet defensively "to save addresses".
- Distinguish a **subnet** (routing / firewall scope, always `/64`) from an **allocation range** inside it (e.g. a DHCPv6 / VPN pool — narrower, purely a convenience).
- Azure limitations: some features are IPv4-only; `az` CLI cannot create `Icmpv6` NSG rules. (But Bicep can)

## Secrets and private material

- `./temp/` at the repo root is **gitignored**; it holds generated files.
- Scripts accept secrets via parameter or env var, never via a file checked into the repo.
- Don't commit anything from `./temp/`.
