import { parseAbi } from "viem";

/** Only what the demo uses. The errors are listed so that viem can decode reverts. */
export const tokenAbi = parseAbi([
  "function balanceOf(address account) view returns (uint256)",
  "function nonces(address owner) view returns (uint256)",
  "function eip712Domain() view returns (bytes1 fields, string name, string version, uint256 chainId, address verifyingContract, bytes32 salt, uint256[] extensions)",
  "function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s)",
  "error ERC2612InvalidSigner(address signer, address owner)",
]);

export const vaultAbi = parseAbi([
  "function vaultBalanceOf(address depositor) view returns (uint256)",
  "function nonces(address owner) view returns (uint256)",
  "function eip712Domain() view returns (bytes1 fields, string name, string version, uint256 chainId, address verifyingContract, bytes32 salt, uint256[] extensions)",
  "function depositWithPermit(address owner, uint256 amount, uint256 deadline, uint8 v, bytes32 r, bytes32 s)",
  "function withdrawBySig(address owner, address to, uint256 amount, uint256 deadline, uint8 v, bytes32 r, bytes32 s)",
  "function cancelNonce()",
  "error DeadlineExpired()",
  "error InvalidWithdrawSignature()",
  "error InsufficientVaultBalance()",
  "error ZeroAmount()",
  "error ZeroAddress()",
  // Bubbled up from the token inside depositWithPermit
  "error ERC2612InvalidSigner(address signer, address owner)",
]);
