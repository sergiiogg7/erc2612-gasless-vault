# CLAUDE.md

Vault operated with off-chain signatures (ERC-2612 `permit` and EIP-712). Takes precedence over the parent folder `CLAUDE.md`. Work in progress.

## Scope

Shared best practices, nonce cancellation, viem client verified on Anvil. The vault works only with `PermitToken` (no token interface, owner decision). `permit` front-running in `depositWithPermit` is an accepted limitation, documented in `SECURITY.md` (owner decision): do not change it. No relayer fee. Anything else needs the owner's request.

## Commands

```bash
forge build && forge test
FOUNDRY_PROFILE=ci forge test                # exhaustive fuzz and invariants
forge fmt --check
forge coverage --no-match-coverage "script|test" --report summary
forge snapshot --check                       # run `forge snapshot` after intentional gas changes
slither . --exclude-dependencies --config-file slither.config.json --fail-low   # needs a venv
```

## Architecture

- `src/PermitToken.sol`: ERC-20 with ERC-2612 `permit` (OpenZeppelin `ERC20Permit`).
- `src/GaslessVault.sol`: `deposit`, `depositWithPermit` (token's `Permit` signature), `withdraw`, `withdrawBySig` (the vault's own EIP-712 `WithdrawAuthorization`), `cancelNonce` (invalidates it).
- The token and the vault have different EIP-712 domains and separate nonces.

## Tests

`test/unit/`. Naming: `test_`, `test_RevertWhen_`, `testFuzz_`, `invariant_` (existing tests do not follow it yet).

## Conventions

- Custom errors, no `require` with strings. `SafeERC20`, `ReentrancyGuard` and Checks-Effects-Interactions.
- Explain each concept before changing the code.
- No commit or push without the owner's approval. Push right after each commit. No `Co-Authored-By` lines.
- Never claim an audit. Real keys only in `.env` (ignored).
- When an issue is fixed or found, update `SECURITY.md` (known issues, measures, invariants) in the same step.
