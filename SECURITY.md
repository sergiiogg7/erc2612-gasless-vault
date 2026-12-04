# Security

## Status

**Not audited.** Work in progress: the contracts have known issues (listed below) and are not meant to hold real funds. Nothing is deployed on a public network.

## Measures in place

| Measure | Where |
|---|---|
| Signatures expire (`deadline`) | `GaslessVault.withdrawBySig`; `permit` in OpenZeppelin `ERC20Permit` |
| Replay protection with a per-owner nonce | `Nonces` in `GaslessVault`; `ERC20Permit` in `PermitToken` |
| EIP-712 domain bound to chain id and contract address | `EIP712` in both contracts |
| Malleable signatures rejected | OpenZeppelin `ECDSA.recover` |
| The recipient and the amount of a signed withdrawal are part of the signature | `WITHDRAW_TYPEHASH` |
| Balances updated before tokens are transferred | `deposit`, `depositWithPermit`, `withdraw`, `withdrawBySig` |

## Invariants

- The vault's token balance covers the sum of all `vaultBalanceOf`. It can be larger, because anyone can send tokens to the vault with a plain `transfer`. **No invariant test checks this yet.**

## Design notes

- The token and the vault have separate EIP-712 domains and separate nonces.
- `withdrawBySig` can be submitted by anyone. The signer fixes the recipient and the amount.
- The relayer receives no fee.

## Known issues

| # | Issue | Impact | Status |
|---|---|---|---|
| 1 | `depositWithPermit` reverts if someone sends the same `permit` to the token first (front-running) | The deposit is blocked; no funds are lost | Open |
| 2 | A `Permit` signature for the vault authorizes an allowance, but whoever holds it can also decide to execute the deposit through `depositWithPermit` | Tokens are deposited, credited to the owner, with a signature that does not say "deposit" | Open |
| 3 | The return value of `transfer` and `transferFrom` is not checked (no `SafeERC20`) | Safe with `PermitToken`, which reverts on failure; unsafe with a token that returns `false` | Open |
| 4 | No `ReentrancyGuard` | No known exploit with `PermitToken`; required once other tokens are accepted | Open |
| 5 | No function to cancel a signed `WithdrawAuthorization` | The owner can only invalidate it by using that nonce with another authorization | Open |
| 6 | The constructor does not reject the zero address as token | A wrong deployment produces an unusable vault | Open |

## Other limitations

- Only externally owned accounts can sign: contract wallets (ERC-1271) are not supported.
- Tokens sent to the vault with a plain `transfer` cannot be recovered.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting: **Security** tab, **Report a vulnerability**. Do not open a public issue.
