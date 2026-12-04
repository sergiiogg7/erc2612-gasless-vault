# ERC-2612 Gasless Vault

A vault that users can operate with off-chain signatures while a relayer pays the gas.

- **[`PermitToken`](src/PermitToken.sol)**: an ERC-20 with ERC-2612 `permit`, based on OpenZeppelin `ERC20Permit`.
- **[`GaslessVault`](src/GaslessVault.sol)**: holds the token. `depositWithPermit` deposits with a `Permit` signature, and `withdrawBySig` withdraws with a custom EIP-712 `WithdrawAuthorization`.

> **Status:** work in progress, **not audited** and not meant to hold real funds. This is the starting version of the contracts, before hardening.

## Pending

- Hardening: `SafeERC20`, `ReentrancyGuard` and a token received by interface.
- `depositWithPermit` reverts if someone submits the permit first (front-running).
- Cancelling a signed authorization before it is used.
- More tests: line coverage is below the 95 % that CI requires.
- Deploy scripts and a viem client for signing and relaying.

## Usage

```shell
git clone --recurse-submodules https://github.com/sergiiogg7/erc2612-gasless-vault.git
cd erc2612-gasless-vault
forge build
forge test
```
