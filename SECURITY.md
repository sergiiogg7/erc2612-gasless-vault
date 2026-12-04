# Security

## Status

**Not audited.** Work in progress: the contracts have known issues and accepted limitations (listed below) and are not meant to hold real funds. Nothing is deployed on a public network.

## Measures in place

| Measure | Where |
|---|---|
| Signatures expire (`deadline`) | `GaslessVault.withdrawBySig`; `permit` in OpenZeppelin `ERC20Permit` |
| Replay protection with a per-owner nonce | `Nonces` in `GaslessVault`; `ERC20Permit` in `PermitToken` |
| A signed withdrawal can be cancelled before it is submitted | `GaslessVault.cancelNonce` |
| EIP-712 domain bound to chain id and contract address | `EIP712` in both contracts |
| Malleable signatures rejected | OpenZeppelin `ECDSA.recover` |
| The recipient and the amount of a signed withdrawal are part of the signature | `WITHDRAW_TYPEHASH` |
| Checks, Effects, Interactions: state is updated and events are emitted before external calls | `deposit`, `depositWithPermit`, `withdraw`, `withdrawBySig` |
| `SafeERC20` for every token transfer | `GaslessVault` |
| `nonReentrant` on every function that moves funds | `deposit`, `depositWithPermit`, `withdraw`, `withdrawBySig` |

## Invariants

- The vault's token balance covers the sum of all `vaultBalanceOf`. It can be larger, because anyone can send tokens to the vault with a plain `transfer`. **No invariant test checks this yet.**

## Design notes

- The token and the vault have separate EIP-712 domains and separate nonces.
- `withdrawBySig` can be submitted by anyone. The signer fixes the recipient and the amount.
- The relayer receives no fee.

## Known issues

| # | Issue | Impact | Status |
|---|---|---|---|
| 1 | `depositWithPermit` reverts if someone sends the same `permit` to the token first (front-running) | The deposit is blocked; no funds are lost | Accepted limitation (see below) |
| 2 | A `Permit` signature for the vault authorizes an allowance, but whoever holds it can also decide to execute the deposit through `depositWithPermit` | Tokens are deposited, credited to the owner, with a signature that does not say "deposit" | Accepted limitation (see below) |
| 3 | The return value of `transfer` and `transferFrom` is not checked (no `SafeERC20`) | No impact with `PermitToken`, the only supported token, which reverts on failure | Fixed: `SafeERC20` |
| 4 | No `ReentrancyGuard` | No known exploit: `PermitToken` has no transfer callbacks | Fixed: `nonReentrant` |
| 5 | No function to cancel a signed `WithdrawAuthorization` | The owner can only invalidate it by using that nonce with another authorization | Fixed: `cancelNonce` |
| 6 | The constructor does not reject the zero address as token | A wrong deployment produces an unusable vault | Open |

## Accepted limitations of `depositWithPermit` (issues 1 and 2)

The function lets a relayer deposit with a single `Permit` signature, and the vault treats that signature as the owner's consent to deposit.

- **Front-running.** Anyone who sees the signature can send it to the token first. The nonce is consumed and `depositWithPermit` reverts. The attacker pays gas and gains nothing. The allowance stays set, so the owner can call `deposit` (paying gas), or sign a new `Permit` for the relayer, which can be front-run again.
- **Intent.** OpenZeppelin's guidance in `IERC20Permit` is that a permit expresses only an allowance, and that a failing `permit` should be tolerated, with `msg.sender` as the owner. This vault does not follow it: using `msg.sender` would remove the gasless deposit.
- **Why not just ignore a failed `permit`.** With `owner` as a parameter, anyone could then deposit for any account that has an allowance, using an invalid signature. Doing it safely needs a second signature or extra verification in the vault; both were left out to keep the contract small.

## Other limitations

- A signed `Permit` cannot be cancelled through the vault: its nonce belongs to the token.
- `cancelNonce` can itself be front-run by whoever holds the signature: the withdrawal executes first.
- The vault is written for `PermitToken` only. Other tokens are not supported.
- Only externally owned accounts can sign: contract wallets (ERC-1271) are not supported.
- Tokens sent to the vault with a plain `transfer` cannot be recovered.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting: **Security** tab, **Report a vulnerability**. Do not open a public issue.
