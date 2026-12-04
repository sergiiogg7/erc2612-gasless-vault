# ERC-2612 Gasless Vault

![Solidity](https://img.shields.io/badge/Solidity-0.8.24-363636) ![Foundry](https://img.shields.io/badge/Foundry-1.7.1-orange) ![Tests](https://img.shields.io/badge/tests-24-brightgreen) ![License](https://img.shields.io/badge/license-MIT-blue)

A token vault that users can operate with off-chain signatures: the user signs, and anyone else (a relayer) sends the transaction and pays the gas.

> **Status:** work in progress, **not audited** and not meant to hold real funds. The contracts have known issues, listed in [`SECURITY.md`](SECURITY.md).

## Contracts

- **[`PermitToken`](src/PermitToken.sol)**: an ERC-20 with ERC-2612 `permit`, based on OpenZeppelin `ERC20Permit`.
- **[`GaslessVault`](src/GaslessVault.sol)**: holds the token and keeps a balance per depositor.

| Vault function | Who sends the transaction | What the owner signs |
|---|---|---|
| `deposit` | The owner, after `approve` | Nothing off-chain |
| `depositWithPermit` | Anyone | `Permit` (ERC-2612), under the **token's** EIP-712 domain |
| `withdraw` | The owner | Nothing off-chain |
| `withdrawBySig` | Anyone | `WithdrawAuthorization` (EIP-712), under the **vault's** domain |
| `cancelNonce` | The owner | Nothing: it invalidates a signed `WithdrawAuthorization` |

## Gasless deposit flow

```text
 owner (off-chain)           relayer                    GaslessVault                  PermitToken
       | sign Permit(owner, vault, amount, nonce, deadline)                <- domain = the TOKEN
       |------ signature ------>|
       |                        |-- depositWithPermit --->|
       |                        |                         |------------ permit ----------->|  checks signer, sets allowance
       |                        |                         |--------- transferFrom -------->|  moves the tokens
       |                        |                         | vaultBalanceOf[owner] += amount
```

The ERC-2612 signature replaces the `approve` transaction. The owner needs no ETH.

**Known limitation:** someone who copies the signature can send the `permit` to the token first and make this call revert. No funds are at risk. See [`SECURITY.md`](SECURITY.md).

## Usage example

**1. Gasless deposit.** The owner signs this typed data off-chain:

```text
domain:  { name: <token name>, version: "1", chainId, verifyingContract: <token> }
Permit:  { owner, spender: <vault>, value: amount, nonce: token.nonces(owner), deadline }
```

The relayer sends it:

```solidity
vault.depositWithPermit(owner, amount, deadline, v, r, s);
```

**2. Gasless withdrawal.** The owner signs a second message, with the vault as verifying contract:

```text
domain:                 { name: "GaslessVault", version: "1", chainId, verifyingContract: <vault> }
WithdrawAuthorization:  { owner, to, amount, nonce: vault.nonces(owner), deadline }
```

The relayer sends it:

```solidity
vault.withdrawBySig(owner, to, amount, deadline, v, r, s);
```

Both flows can be run as tests, which build the digests and sign them with `vm.sign`:

```shell
forge test --match-test "test_depositWithPermitViaRelayer|test_withdrawBySigTransfersTokens" -vvvv
```

## Build and test

```shell
git clone --recurse-submodules https://github.com/sergiiogg7/erc2612-gasless-vault.git
cd erc2612-gasless-vault
forge build
forge test
```

## Pending

- Unit, fuzz and invariant tests up to full coverage.
- Deploy scripts and a viem client for signing and relaying.

## License

[MIT](LICENSE).
