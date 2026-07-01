# RWA Permissioned Token — Project 1

A minimal ERC-3643-style permissioned security token, built with Foundry. This is the first
project from the RWA developer roadmap (Phase 2: Token Standards & Compliance Infrastructure).

## What this is

Real-world-asset tokens can't behave like normal ERC20s — every transfer has to pass through
a compliance check (is this wallet KYC'd? is it in a sanctioned jurisdiction? is it frozen?)
before it's allowed to settle. This project implements that pattern with three contracts:

- **`IdentityRegistry.sol`** — the source of truth for which wallets are KYC-verified, and
  what jurisdiction they're in. Mirrors the role OnchainID (ERC-734/735) plays in production
  ERC-3643 systems, simplified to a plain whitelist + country code.
- **`Compliance.sol`** — a standalone rules engine. Checks `canTransfer` before every mint,
  burn, and transfer: frozen-account checks, jurisdiction blocks, and an optional max-holder
  cap (common in Reg D-style private offerings). Kept separate from the token so rules can
  evolve without redeploying the token contract — the same separation ERC-3643's
  `ModularCompliance` uses.
- **`RWAToken.sol`** — the ERC20 itself (built on OpenZeppelin). Every `issue` (mint),
  `redeem` (burn), `transfer`, and `transferFrom` routes through the Compliance module.
  Also includes `forcedTransfer`, an agent-only recovery function for lost keys or court
  orders — a standard feature of regulated security tokens that has no equivalent in a
  normal ERC20.

## Project structure

```
rwa-permissioned-token/
├── foundry.toml
├── remappings.txt
├── src/
│   ├── IdentityRegistry.sol
│   ├── Compliance.sol
│   └── RWAToken.sol
├── test/
│   └── RWAToken.t.sol
└── lib/              (installed via forge install, see below)
```

## Setup

This was built and compile-verified in a sandboxed environment without network access to
Foundry's binary releases, so **you'll need to run `forge build`/`forge test` locally** —
the contracts have already been verified to compile cleanly against OpenZeppelin v5.0.2 via
solc directly, but haven't been run through Foundry's own test runner yet. That's your first
step:

```bash
# if you don't have Foundry yet:
curl -L https://foundry.paradigm.xyz | bash
foundryup

# from inside the project directory:
forge install foundry-rs/forge-std --no-commit
forge install OpenZeppelin/openzeppelin-contracts@v5.0.2 --no-commit

forge build
forge test -vv
```

You should see 14 passing tests covering: verified-only issuance, jurisdiction blocking,
frozen-account transfers, redemption + holder deregistration, forced transfer (legal
recovery), agent permissions, and max-holder-cap enforcement.

## What to try next (extends this project)

1. **Add OnchainID-style claims** instead of a flat `verified` bool — e.g. separate claims
   for "KYC passed," "accredited investor," "AML cleared," each with an issuer and expiry.
2. **Add a partition/tranche system** (ERC-1400 style) so a single token contract can
   represent multiple share classes with different rights.
3. **Wire in a Chainlink price feed** to value the underlying asset and expose a
   `netAssetValue()` view on the token.
4. **Build the pool layer on top** — a Centrifuge-style lending pool that issues this token
   as the investor's claim on a loan book, with a simple waterfall for interest distribution.
5. **Add multi-chain issuance** — deploy the same token logic via CREATE2 across two chains
   and think through what "compliance" means when the identity registry needs to be
   consistent across both.

Any of these is a solid follow-up project — happy to scope the next one out with you whenever
you're ready.
