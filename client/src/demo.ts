/**
 * GaslessVault end to end on a local Anvil node.
 *
 * The user owns tokens and no ETH: they only sign. The relayer sends every transaction and pays the gas.
 *   deposit:  the user signs the token's ERC-2612 `Permit`          (domain = the TOKEN)
 *   withdraw: the user signs the vault's `WithdrawAuthorization`    (domain = the VAULT)
 *
 * Usage:
 *   TOKEN=0x.. VAULT=0x.. npm run demo
 *
 * The keys below are public development keys. Never use them on a real network.
 */
import {
  BaseError,
  ContractFunctionRevertedError,
  createPublicClient,
  createTestClient,
  createWalletClient,
  formatEther,
  getAddress,
  http,
  parseEther,
  parseSignature,
  toHex,
  type Address,
  type Hex,
} from "viem";
import { privateKeyToAccount, type PrivateKeyAccount } from "viem/accounts";
import { foundry } from "viem/chains";
import { tokenAbi, vaultAbi } from "./abi.js";

const RPC_URL = process.env.RPC_URL ?? "http://127.0.0.1:8545";

function env(name: string): Address {
  const value = process.env[name];
  if (!value) throw new Error(`Missing ${name}. Run script/LocalDeploy.s.sol and export the printed addresses.`);
  return getAddress(value);
}

const TOKEN = env("TOKEN");
const VAULT = env("VAULT");

// Relayer: Anvil account 0. User: the key LocalDeploy funds with tokens only. Recipient: Anvil account 2.
const relayer = privateKeyToAccount("0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80");
const user = privateKeyToAccount(toHex(0xa11cen, { size: 32 }));
const stranger = privateKeyToAccount("0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba");
const RECIPIENT: Address = "0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC";

const transport = http(RPC_URL);
const publicClient = createPublicClient({ chain: foundry, transport });
const relayerClient = createWalletClient({ account: relayer, chain: foundry, transport });
const testClient = createTestClient({ mode: "anvil", chain: foundry, transport });

const permitTypes = {
  Permit: [
    { name: "owner", type: "address" },
    { name: "spender", type: "address" },
    { name: "value", type: "uint256" },
    { name: "nonce", type: "uint256" },
    { name: "deadline", type: "uint256" },
  ],
} as const;

const withdrawTypes = {
  WithdrawAuthorization: [
    { name: "owner", type: "address" },
    { name: "to", type: "address" },
    { name: "amount", type: "uint256" },
    { name: "nonce", type: "uint256" },
    { name: "deadline", type: "uint256" },
  ],
} as const;

const log = (msg: string) => console.log(msg);

/** Reads the EIP-712 domain from the contract (ERC-5267) instead of assuming it. */
async function domainOf(address: Address) {
  const [, name, version, chainId, verifyingContract] = await publicClient.readContract({
    address,
    abi: tokenAbi,
    functionName: "eip712Domain",
  });
  return { name, version, chainId: Number(chainId), verifyingContract };
}

const split = (signature: Hex) => {
  const { r, s, yParity } = parseSignature(signature);
  return [yParity + 27, r, s] as const;
};

async function signPermit(signer: PrivateKeyAccount, value: bigint, deadline: bigint) {
  const nonce = await publicClient.readContract({
    address: TOKEN,
    abi: tokenAbi,
    functionName: "nonces",
    args: [user.address],
  });
  return split(
    await signer.signTypedData({
      domain: await domainOf(TOKEN),
      types: permitTypes,
      primaryType: "Permit",
      message: { owner: user.address, spender: VAULT, value, nonce, deadline },
    }),
  );
}

async function signWithdraw(signer: PrivateKeyAccount, to: Address, amount: bigint, deadline: bigint) {
  const nonce = await publicClient.readContract({
    address: VAULT,
    abi: vaultAbi,
    functionName: "nonces",
    args: [user.address],
  });
  return split(
    await signer.signTypedData({
      domain: await domainOf(VAULT),
      types: withdrawTypes,
      primaryType: "WithdrawAuthorization",
      message: { owner: user.address, to, amount, nonce, deadline },
    }),
  );
}

type Sig = readonly [number, Hex, Hex];

/** Simulates first, so a revert is decoded before any gas is spent, then sends from the relayer. */
async function relayDeposit(amount: bigint, deadline: bigint, sig: Sig) {
  const { request } = await publicClient.simulateContract({
    account: relayer,
    address: VAULT,
    abi: vaultAbi,
    functionName: "depositWithPermit",
    args: [user.address, amount, deadline, ...sig],
  });
  const hash = await relayerClient.writeContract(request);
  await publicClient.waitForTransactionReceipt({ hash });
}

async function relayWithdraw(to: Address, amount: bigint, deadline: bigint, sig: Sig) {
  const { request } = await publicClient.simulateContract({
    account: relayer,
    address: VAULT,
    abi: vaultAbi,
    functionName: "withdrawBySig",
    args: [user.address, to, amount, deadline, ...sig],
  });
  const hash = await relayerClient.writeContract(request);
  await publicClient.waitForTransactionReceipt({ hash });
}

async function expectRevert(label: string, errorName: string, run: () => Promise<unknown>) {
  try {
    await run();
  } catch (error) {
    if (error instanceof BaseError) {
      const revert = error.walk((e) => e instanceof ContractFunctionRevertedError);
      if (revert instanceof ContractFunctionRevertedError && revert.data?.errorName === errorName) {
        log(`   rejected as expected (${errorName}): ${label}`);
        return;
      }
    }
    throw error;
  }
  throw new Error(`"${label}" should have reverted with ${errorName}`);
}

async function status(step: string) {
  const [eth, wallet, inVault] = await Promise.all([
    publicClient.getBalance({ address: user.address }),
    publicClient.readContract({ address: TOKEN, abi: tokenAbi, functionName: "balanceOf", args: [user.address] }),
    publicClient.readContract({ address: VAULT, abi: vaultAbi, functionName: "vaultBalanceOf", args: [user.address] }),
  ]);
  log(`${step}\n   user: ${formatEther(eth)} ETH, ${formatEther(wallet)} PTK in wallet, ${formatEther(inVault)} PTK in vault`);
  return { eth, wallet, inVault };
}

async function main() {
  const deadline = (await publicClient.getBlock()).timestamp + 3600n;
  const start = await status("0. start");

  const deposit = parseEther("500");
  const permit = await signPermit(user, deposit, deadline);
  await relayDeposit(deposit, deadline, permit);
  await status("1. user signed a Permit, relayer sent depositWithPermit");

  const amount = parseEther("200");
  const withdrawal = await signWithdraw(user, RECIPIENT, amount, deadline);
  await relayWithdraw(RECIPIENT, amount, deadline, withdrawal);
  const end = await status("2. user signed a WithdrawAuthorization, relayer sent withdrawBySig");

  if (end.eth !== start.eth) throw new Error("the user should not have spent ETH");
  if (end.inVault - start.inVault !== deposit - amount) throw new Error("unexpected vault balance");

  log("\n=== Things that must be rejected ===");
  await expectRevert("replaying the withdrawal", "InvalidWithdrawSignature", () =>
    relayWithdraw(RECIPIENT, amount, deadline, withdrawal),
  );

  const fresh = await signWithdraw(user, RECIPIENT, amount, deadline);
  await expectRevert("relayer changes the recipient", "InvalidWithdrawSignature", () =>
    relayWithdraw(relayer.address, amount, deadline, fresh),
  );
  await expectRevert("signed by someone else", "InvalidWithdrawSignature", async () =>
    relayWithdraw(RECIPIENT, amount, deadline, await signWithdraw(stranger, RECIPIENT, amount, deadline)),
  );
  await expectRevert("expired authorization", "DeadlineExpired", async () =>
    relayWithdraw(RECIPIENT, amount, 1n, await signWithdraw(user, RECIPIENT, amount, 1n)),
  );

  log("\n=== Cancelling a signed withdrawal ===");
  // cancelNonce is the one action the user must send, so Anvil gives them ETH for it
  await testClient.setBalance({ address: user.address, value: parseEther("1") });
  const userClient = createWalletClient({ account: user, chain: foundry, transport });
  const cancel = await userClient.writeContract({ address: VAULT, abi: vaultAbi, functionName: "cancelNonce" });
  await publicClient.waitForTransactionReceipt({ hash: cancel });
  await expectRevert("withdrawal signed before the cancellation", "InvalidWithdrawSignature", () =>
    relayWithdraw(RECIPIENT, amount, deadline, fresh),
  );

  log("\n=== Accepted limitation: the permit is front-run ===");
  const exposed = await signPermit(user, deposit, deadline);
  const frontRun = await relayerClient.writeContract({
    address: TOKEN,
    abi: tokenAbi,
    functionName: "permit",
    args: [user.address, VAULT, deposit, deadline, ...exposed],
  });
  await publicClient.waitForTransactionReceipt({ hash: frontRun });
  await expectRevert("depositWithPermit after someone sent the permit", "ERC2612InvalidSigner", () =>
    relayDeposit(deposit, deadline, exposed),
  );

  log("\nDone.");
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
