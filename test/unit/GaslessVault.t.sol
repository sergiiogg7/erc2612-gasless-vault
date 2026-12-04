// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {GaslessVault} from "../../src/GaslessVault.sol";
import {PermitToken} from "../../src/PermitToken.sol";
import {Fixture} from "../helpers/Fixture.sol";
import {UnitReentrantToken} from "../mocks/UnitReentrantToken.sol";

contract GaslessVaultTest is Fixture {
    uint256 internal constant AMOUNT = 500e18;
    uint256 internal deadline;

    function setUp() public override {
        super.setUp();
        deadline = block.timestamp + 1 hours;
    }

    // Deployment

    function test_ConstructorSetsToken() public view {
        assertEq(address(vault.token()), address(token));
    }

    function test_RevertWhen_TokenIsZeroAddress() public {
        vm.expectRevert(GaslessVault.ZeroAddress.selector);
        new GaslessVault(PermitToken(address(0)));
    }

    function test_DomainSeparatorUsesVaultNameAndAddress() public view {
        assertEq(vault.DOMAIN_SEPARATOR(), _domainSeparator("GaslessVault", address(vault)));
        assertNotEq(vault.DOMAIN_SEPARATOR(), token.DOMAIN_SEPARATOR());
    }

    function test_WithdrawTypehashMatchesTypeString() public view {
        assertEq(vault.WITHDRAW_TYPEHASH(), WITHDRAW_TYPEHASH);
    }

    // deposit

    function test_DepositCreditsCallerAndEmits() public {
        vm.startPrank(alice);
        token.approve(address(vault), AMOUNT);

        vm.expectEmit(address(vault));
        emit GaslessVault.Deposited(alice, AMOUNT);
        vault.deposit(AMOUNT);
        vm.stopPrank();

        assertEq(vault.vaultBalanceOf(alice), AMOUNT);
        assertEq(token.balanceOf(address(vault)), AMOUNT);
    }

    function test_RevertWhen_DepositAmountIsZero() public {
        vm.expectRevert(GaslessVault.ZeroAmount.selector);
        vault.deposit(0);
    }

    function test_RevertWhen_DepositWithoutAllowance() public {
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(vault), 0, AMOUNT)
        );
        vm.prank(alice);
        vault.deposit(AMOUNT);
    }

    // depositWithPermit

    function test_DepositWithPermitViaRelayerCreditsOwnerAndEmits() public {
        Sig memory sig = _signPermit(ALICE_PK, alice, AMOUNT, deadline);

        vm.expectEmit(address(vault));
        emit GaslessVault.Deposited(alice, AMOUNT);
        vm.prank(relayer);
        vault.depositWithPermit(alice, AMOUNT, deadline, sig.v, sig.r, sig.s);

        assertEq(vault.vaultBalanceOf(alice), AMOUNT);
        assertEq(vault.vaultBalanceOf(relayer), 0);
        assertEq(token.balanceOf(alice), ALICE_AMOUNT - AMOUNT);
        assertEq(token.nonces(alice), 1);
        assertEq(vault.nonces(alice), 0);
    }

    function test_DepositsAccumulate() public {
        _depositWithPermit(ALICE_PK, alice, 200e18);
        _depositWithPermit(ALICE_PK, alice, 300e18);

        assertEq(vault.vaultBalanceOf(alice), 500e18);
    }

    function test_RevertWhen_DepositWithPermitAmountIsZero() public {
        Sig memory sig = _signPermit(ALICE_PK, alice, 0, deadline);

        vm.expectRevert(GaslessVault.ZeroAmount.selector);
        vault.depositWithPermit(alice, 0, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_DepositPermitSignerIsNotOwner() public {
        Sig memory sig = _signPermit(BOB_PK, alice, AMOUNT, deadline);

        vm.expectRevert(abi.encodeWithSelector(ERC20Permit.ERC2612InvalidSigner.selector, bob, alice));
        vault.depositWithPermit(alice, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_DepositAmountDiffersFromSignedValue() public {
        Sig memory sig = _signPermit(ALICE_PK, alice, AMOUNT, deadline);

        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        vault.depositWithPermit(alice, AMOUNT + 1, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_DepositPermitIsExpired() public {
        Sig memory sig = _signPermit(ALICE_PK, alice, AMOUNT, deadline);
        vm.warp(deadline + 1);

        vm.expectRevert(abi.encodeWithSelector(ERC20Permit.ERC2612ExpiredSignature.selector, deadline));
        vault.depositWithPermit(alice, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    /// @notice Documents the accepted limitation: a front-run permit blocks the gasless deposit
    function test_RevertWhen_PermitWasFrontRun() public {
        Sig memory sig = _signPermit(ALICE_PK, alice, AMOUNT, deadline);
        vm.prank(bob);
        token.permit(alice, address(vault), AMOUNT, deadline, sig.v, sig.r, sig.s);

        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        vault.depositWithPermit(alice, AMOUNT, deadline, sig.v, sig.r, sig.s);

        // The allowance stays set, so the owner can still deposit
        vm.prank(alice);
        vault.deposit(AMOUNT);
        assertEq(vault.vaultBalanceOf(alice), AMOUNT);
    }

    // withdraw

    function test_WithdrawSendsTokensAndEmits() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);

        vm.expectEmit(address(vault));
        emit GaslessVault.Withdrawn(alice, bob, 200e18);
        vm.prank(alice);
        vault.withdraw(bob, 200e18);

        assertEq(vault.vaultBalanceOf(alice), AMOUNT - 200e18);
        assertEq(token.balanceOf(bob), 200e18);
    }

    function test_RevertWhen_WithdrawToZeroAddress() public {
        vm.expectRevert(GaslessVault.ZeroAddress.selector);
        vault.withdraw(address(0), 1);
    }

    function test_RevertWhen_WithdrawAmountIsZero() public {
        vm.expectRevert(GaslessVault.ZeroAmount.selector);
        vault.withdraw(bob, 0);
    }

    function test_RevertWhen_WithdrawExceedsBalance() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);

        vm.expectRevert(GaslessVault.InsufficientVaultBalance.selector);
        vm.prank(alice);
        vault.withdraw(alice, AMOUNT + 1);
    }

    // withdrawBySig

    function test_WithdrawBySigViaRelayerSendsTokensAndEmits() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, 200e18, deadline);

        vm.expectEmit(address(vault));
        emit GaslessVault.Withdrawn(alice, bob, 200e18);
        vm.prank(relayer);
        vault.withdrawBySig(alice, bob, 200e18, deadline, sig.v, sig.r, sig.s);

        assertEq(vault.vaultBalanceOf(alice), AMOUNT - 200e18);
        assertEq(token.balanceOf(bob), 200e18);
        assertEq(vault.nonces(alice), 1);
    }

    function test_RevertWhen_WithdrawSignatureIsExpired() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);
        vm.warp(deadline + 1);

        vm.expectRevert(GaslessVault.DeadlineExpired.selector);
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_WithdrawBySigToZeroAddress() public {
        vm.expectRevert(GaslessVault.ZeroAddress.selector);
        vault.withdrawBySig(alice, address(0), 1, deadline, 27, bytes32(0), bytes32(0));
    }

    function test_RevertWhen_WithdrawBySigAmountIsZero() public {
        vm.expectRevert(GaslessVault.ZeroAmount.selector);
        vault.withdrawBySig(alice, bob, 0, deadline, 27, bytes32(0), bytes32(0));
    }

    function test_RevertWhen_WithdrawBySigExceedsBalance() public {
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);

        vm.expectRevert(GaslessVault.InsufficientVaultBalance.selector);
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_WithdrawSignerIsNotOwner() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(BOB_PK, alice, bob, AMOUNT, deadline);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_RelayerChangesRecipient() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, relayer, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_WithdrawSignatureIsReplayed() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, 100e18, deadline);
        vault.withdrawBySig(alice, bob, 100e18, deadline, sig.v, sig.r, sig.s);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, bob, 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_WithdrawSignatureIsSentToAnotherVault() public {
        GaslessVault other = new GaslessVault(token);
        vm.startPrank(alice);
        token.approve(address(other), AMOUNT);
        other.deposit(AMOUNT);
        vm.stopPrank();
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        other.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_ChainIdChangesAfterSigning() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);
        vm.chainId(block.chainid + 1);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_SignatureIsMalleable() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);
        uint256 order = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;
        bytes32 highS = bytes32(order - uint256(sig.s));
        uint8 flippedV = sig.v == 27 ? 28 : 27;

        vm.expectRevert(abi.encodeWithSelector(ECDSA.ECDSAInvalidSignatureS.selector, highS));
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, flippedV, sig.r, highS);
    }

    // cancelNonce

    function test_CancelNonceUsesOnlyTheCallersVaultNonceAndEmits() public {
        vm.expectEmit(address(vault));
        emit GaslessVault.NonceCancelled(alice, 0);
        vm.prank(alice);
        vault.cancelNonce();

        assertEq(vault.nonces(alice), 1);
        assertEq(vault.nonces(bob), 0);
        assertEq(token.nonces(alice), 0);
    }

    function test_RevertWhen_WithdrawSignatureWasCancelled() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, AMOUNT, deadline);
        vm.prank(alice);
        vault.cancelNonce();

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, bob, AMOUNT, deadline, sig.v, sig.r, sig.s);
        assertEq(vault.vaultBalanceOf(alice), AMOUNT);
    }

    // SafeERC20

    function test_RevertWhen_TokenTransferReturnsFalse() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        vm.mockCall(address(token), abi.encodeWithSelector(token.transfer.selector), abi.encode(false));

        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(token)));
        vm.prank(alice);
        vault.withdraw(alice, AMOUNT);
    }

    // Reentrancy

    function test_RevertWhen_ReenteringDeposit() public {
        _etchReentrantToken(GaslessVault.deposit.selector);

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        vault.deposit(1);
    }

    function test_RevertWhen_ReenteringDepositWithPermit() public {
        _etchReentrantToken(GaslessVault.depositWithPermit.selector);

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        vault.depositWithPermit(alice, 1, deadline, 27, bytes32(0), bytes32(0));
    }

    function test_RevertWhen_ReenteringWithdraw() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        _etchReentrantToken(GaslessVault.withdraw.selector);

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        vm.prank(alice);
        vault.withdraw(alice, 1);
    }

    function test_RevertWhen_ReenteringWithdrawBySig() public {
        _depositWithPermit(ALICE_PK, alice, AMOUNT);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, 1, deadline);
        _etchReentrantToken(GaslessVault.withdrawBySig.selector);

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        vault.withdrawBySig(alice, bob, 1, deadline, sig.v, sig.r, sig.s);
    }

    function _etchReentrantToken(bytes4 target) internal {
        UnitReentrantToken mock = new UnitReentrantToken(address(vault), target);
        vm.etch(address(token), address(mock).code);
    }
}
