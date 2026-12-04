# CLAUDE.md

Vault operated with off-chain signatures (ERC-2612 `permit` and EIP-712), with a viem client that acts as signer and relayer. Takes precedence over the parent folder `CLAUDE.md`.

## Scope

Closed: shared best practices, nonce cancellation, viem client verified on Anvil. The vault works only with `PermitToken` (no token interface, owner decision). `permit` front-running in `depositWithPermit` is an accepted limitation, documented in `SECURITY.md` (owner decision): do not change it. No relayer fee. Anything else needs the owner's request.

## Commands

```bash
forge build && forge test                    # 50 tests
FOUNDRY_PROFILE=ci forge test                # exhaustive fuzz and invariants
forge fmt --check
forge coverage --no-match-coverage "script|test" --report summary
forge snapshot --check                       # run `forge snapshot` after intentional gas changes
slither . --exclude-dependencies --config-file slither.config.json --fail-low   # needs a venv
cd client && npm install && npm run typecheck
cd client && TOKEN=0x.. VAULT=0x.. npm run demo   # needs anvil and script/LocalDeploy.s.sol
```

## Architecture

- `src/PermitToken.sol`: ERC-20 with ERC-2612 `permit` (OpenZeppelin `ERC20Permit`).
- `src/GaslessVault.sol`: `deposit`, `depositWithPermit` (token's `Permit` signature), `withdraw`, `withdrawBySig` (the vault's own EIP-712 `WithdrawAuthorization`), `cancelNonce`.
- The token and the vault have different EIP-712 domains and separate nonces.
- `script/Deploy.s.sol` reads the environment; `script/LocalDeploy.s.sol` funds the demo user with tokens and no ETH.
- `client/src/demo.ts`: its types must match the contracts exactly; domains are read through `eip712Domain()`.

## Tests

- `test/helpers/Fixture.sol`: shared setup and an independent implementation of the off-chain hashing.
- `test/unit/`, `test/fuzz/`, `test/invariant/` (handler with ghost variables). Naming: `test_`, `test_RevertWhen_`, `testFuzz_`, `invariant_`.
- `test/mocks/UnitReentrantToken.sol` is placed on the token address with `vm.etch`.
- With `vm.expectRevert`, compute signatures before it: any external call in between consumes the expectation.

## Conventions

- Custom errors, no `require` with strings. `SafeERC20`, `ReentrancyGuard` and Checks-Effects-Interactions.
- Slither silences are inline, with the reason. No global detector exclusion.
- Explain each concept before changing the code.
- No commit or push without the owner's approval. Push right after each commit. No `Co-Authored-By` lines.
- Never claim an audit. Real keys only in `.env` (ignored). The keys in `LocalDeploy.s.sol` and `demo.ts` are public development keys.
- When an issue is fixed or found, update `SECURITY.md` (issues, measures, invariants) in the same step.
