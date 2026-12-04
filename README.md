# ERC-2612 Gasless Vault

[![CI](https://github.com/sergiiogg7/erc2612-gasless-vault/actions/workflows/test.yml/badge.svg)](https://github.com/sergiiogg7/erc2612-gasless-vault/actions/workflows/test.yml) ![Solidity](https://img.shields.io/badge/Solidity-0.8.24-363636) ![Foundry](https://img.shields.io/badge/Foundry-1.7.1-orange) ![Tests](https://img.shields.io/badge/tests-50-brightgreen) ![Coverage](https://img.shields.io/badge/coverage-100%25-brightgreen) ![License](https://img.shields.io/badge/license-MIT-blue)

A token vault that users can operate with off-chain signatures: the user signs, and anyone else (a relayer) sends the transaction and pays the gas. The [viem client](client/src/demo.ts) deposits and withdraws for a user that holds **zero ETH**.

> **Status:** educational project, **not audited** and not meant to hold real funds. Accepted limitations are listed in [`SECURITY.md`](SECURITY.md). Not deployed on a public network.

## Contracts

- **[`PermitToken`](src/PermitToken.sol)**: an ERC-20 with ERC-2612 `permit`, based on OpenZeppelin `ERC20Permit`.
- **[`GaslessVault`](src/GaslessVault.sol)**: holds that token and keeps a balance per depositor.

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
       |                        |                         | vaultBalanceOf[owner] += amount
       |                        |                         |------------ permit ----------->|  checks signer, sets allowance
       |                        |                         |--------- transferFrom -------->|  moves the tokens
```

The ERC-2612 signature replaces the `approve` transaction, and the owner needs no ETH.

**Known limitation:** someone who copies the signature can send the `permit` to the token first and make this call revert. No funds are at risk. See [`SECURITY.md`](SECURITY.md).

## What is signed

```text
domain:                { name: <token name>, version: "1", chainId, verifyingContract: <token> }
Permit:                { owner, spender: <vault>, value: amount, nonce: token.nonces(owner), deadline }

domain:                { name: "GaslessVault", version: "1", chainId, verifyingContract: <vault> }
WithdrawAuthorization: { owner, to, amount, nonce: vault.nonces(owner), deadline }
```

The relayer sends the signatures:

```solidity
vault.depositWithPermit(owner, amount, deadline, v, r, s);
vault.withdrawBySig(owner, to, amount, deadline, v, r, s);
```

## Run it end to end

Requires Foundry and Node.js.

```shell
git clone --recurse-submodules https://github.com/sergiiogg7/erc2612-gasless-vault.git
cd erc2612-gasless-vault

# terminal 1
anvil

# terminal 2: deploy, then copy the printed TOKEN and VAULT addresses
forge script script/LocalDeploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast

cd client
npm install
TOKEN=0x... VAULT=0x... npm run demo
```

The demo deposits and withdraws through the relayer, checks that the user spent no ETH, and shows the rejected cases: replay, changed recipient, wrong signer, expired and cancelled authorizations, and the front-run `permit`.

## Build and test

```shell
forge build
forge test                         # 50 tests
FOUNDRY_PROFILE=ci forge test      # exhaustive fuzz and invariants
forge coverage --no-match-coverage "script|test" --report summary
```

| Suite | Contents |
|---|---|
| [`test/unit`](test/unit) | Every function, custom error and event; signature replay across contracts and chains; malleable signatures; reentrancy on the four functions that move funds |
| [`test/fuzz`](test/fuzz) | Amounts, deadlines and signing keys |
| [`test/invariant`](test/invariant) | The vault holds exactly the sum of balances plus direct transfers; balances and nonces match an independent record |

## Deploy

Copy `.env.example` to `.env`, fill it in, and run:

```shell
source .env
forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast
```

## License

[MIT](LICENSE).
