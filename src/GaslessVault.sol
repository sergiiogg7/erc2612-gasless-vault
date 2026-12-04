// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {PermitToken} from "./PermitToken.sol";

/// @title GaslessVault
/// @notice Holds `PermitToken` balances per depositor. Deposits and withdrawals can be authorized with
/// off-chain signatures, so that a relayer sends the transaction and pays the gas.
/// @dev Deposits use the token's ERC-2612 `Permit` (token domain). Withdrawals use the vault's own EIP-712
/// `WithdrawAuthorization` (vault domain). Not audited.
contract GaslessVault is EIP712, Nonces, ReentrancyGuard {
    using SafeERC20 for PermitToken;

    /// @notice EIP-712 type hash of the withdrawal authorization
    bytes32 public constant WITHDRAW_TYPEHASH =
        keccak256("WithdrawAuthorization(address owner,address to,uint256 amount,uint256 nonce,uint256 deadline)");

    /// @notice The only token this vault accepts
    PermitToken public immutable token;

    /// @notice Tokens each depositor can withdraw
    mapping(address depositor => uint256 amount) public vaultBalanceOf;

    /// @notice Tokens were credited to a depositor
    /// @param depositor Account credited
    /// @param amount Tokens deposited
    event Deposited(address indexed depositor, uint256 amount);

    /// @notice Tokens left the vault
    /// @param owner Account debited
    /// @param to Recipient of the tokens
    /// @param amount Tokens withdrawn
    event Withdrawn(address indexed owner, address indexed to, uint256 amount);

    /// @notice An owner invalidated a vault nonce without using it
    /// @param owner Account whose nonce was cancelled
    /// @param nonce The cancelled nonce
    event NonceCancelled(address indexed owner, uint256 nonce);

    /// @notice The authorization is past its deadline
    error DeadlineExpired();
    /// @notice The signature was not made by the owner over these exact values and the current nonce
    error InvalidWithdrawSignature();
    /// @notice The owner's vault balance is lower than the amount
    error InsufficientVaultBalance();
    /// @notice The amount is zero
    error ZeroAmount();
    /// @notice A required address is the zero address
    error ZeroAddress();

    /// @param _token Token held by the vault
    constructor(PermitToken _token) EIP712("GaslessVault", "1") {
        if (address(_token) == address(0)) revert ZeroAddress();
        token = _token;
    }

    /// @notice Deposit tokens from the caller. Requires a previous allowance.
    /// @param amount Tokens to deposit
    function deposit(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();

        vaultBalanceOf[msg.sender] += amount;
        emit Deposited(msg.sender, amount);

        token.safeTransferFrom(msg.sender, address(this), amount);
    }

    /// @notice Deposit tokens of `owner` using an ERC-2612 `Permit` signature. Anyone can send the call.
    /// @dev The vault treats the permit as consent to deposit. If someone sends the permit to the token first,
    /// this call reverts. Both are accepted limitations, explained in `SECURITY.md`.
    /// @param owner Account that signed the permit and is credited
    /// @param amount Tokens to deposit, equal to the signed value
    /// @param deadline Expiry of the permit
    /// @param v Recovery byte of the permit signature
    /// @param r First half of the permit signature
    /// @param s Second half of the permit signature
    function depositWithPermit(address owner, uint256 amount, uint256 deadline, uint8 v, bytes32 r, bytes32 s)
        external
        nonReentrant
    {
        if (amount == 0) revert ZeroAmount();

        // Effects first: the whole transaction reverts if either call below fails
        vaultBalanceOf[owner] += amount;
        emit Deposited(owner, amount);

        token.permit(owner, address(this), amount, deadline, v, r, s);
        // The permit above proves that `owner` signed for this vault and amount
        // slither-disable-next-line arbitrary-send-erc20-permit
        token.safeTransferFrom(owner, address(this), amount);
    }

    /// @notice Withdraw tokens of the caller
    /// @param to Recipient of the tokens
    /// @param amount Tokens to withdraw
    function withdraw(address to, uint256 amount) external nonReentrant {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (vaultBalanceOf[msg.sender] < amount) revert InsufficientVaultBalance();

        vaultBalanceOf[msg.sender] -= amount;
        emit Withdrawn(msg.sender, to, amount);

        token.safeTransfer(to, amount);
    }

    /// @notice Withdraw tokens of `owner` with a signed `WithdrawAuthorization`. Anyone can send the call.
    /// @dev The signature fixes recipient, amount, nonce and deadline, so the sender cannot change them.
    /// @param owner Account that signed and is debited
    /// @param to Recipient of the tokens
    /// @param amount Tokens to withdraw
    /// @param deadline Expiry of the authorization
    /// @param v Recovery byte of the signature
    /// @param r First half of the signature
    /// @param s Second half of the signature
    function withdrawBySig(address owner, address to, uint256 amount, uint256 deadline, uint8 v, bytes32 r, bytes32 s)
        external
        nonReentrant
    {
        // An expiry is the purpose of this comparison
        // slither-disable-next-line timestamp
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (vaultBalanceOf[owner] < amount) revert InsufficientVaultBalance();

        // `_useNonce` reads and increments the nonce, which prevents replay
        bytes32 structHash = keccak256(abi.encode(WITHDRAW_TYPEHASH, owner, to, amount, _useNonce(owner), deadline));
        address signer = ECDSA.recover(_hashTypedDataV4(structHash), v, r, s);
        if (signer != owner) revert InvalidWithdrawSignature();

        vaultBalanceOf[owner] -= amount;
        emit Withdrawn(owner, to, amount);

        token.safeTransfer(to, amount);
    }

    /// @notice Invalidate the caller's current vault nonce, and any `WithdrawAuthorization` signed with it
    /// @dev Does not affect the token's `Permit` nonce
    function cancelNonce() external {
        emit NonceCancelled(msg.sender, _useNonce(msg.sender));
    }

    /// @notice EIP-712 domain separator of the vault
    /// @return Domain separator for the current chain
    // The name is the one ERC-2612 established
    // slither-disable-next-line naming-convention
    function DOMAIN_SEPARATOR() external view returns (bytes32) {
        return _domainSeparatorV4();
    }
}
