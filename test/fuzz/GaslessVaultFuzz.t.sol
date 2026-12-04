// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {GaslessVault} from "../../src/GaslessVault.sol";
import {Fixture} from "../helpers/Fixture.sol";

contract GaslessVaultFuzzTest is Fixture {
    function testFuzz_DepositWithPermitThenWithdrawBySig(uint256 deposited, uint256 withdrawn, uint256 deadline)
        public
    {
        deposited = bound(deposited, 1, ALICE_AMOUNT);
        withdrawn = bound(withdrawn, 1, deposited);
        deadline = bound(deadline, block.timestamp, type(uint256).max);

        Sig memory permitSig = _signPermit(ALICE_PK, alice, deposited, deadline);
        vault.depositWithPermit(alice, deposited, deadline, permitSig.v, permitSig.r, permitSig.s);
        Sig memory sig = _signWithdraw(ALICE_PK, alice, bob, withdrawn, deadline);
        vault.withdrawBySig(alice, bob, withdrawn, deadline, sig.v, sig.r, sig.s);

        assertEq(vault.vaultBalanceOf(alice), deposited - withdrawn);
        assertEq(token.balanceOf(address(vault)), deposited - withdrawn);
        assertEq(token.balanceOf(bob), withdrawn);
    }

    function testFuzz_RevertWhen_PermitSignerIsNotOwner(uint256 pk) public {
        pk = bound(pk, 1, SECP256K1_ORDER - 1);
        vm.assume(pk != ALICE_PK);
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(pk, alice, 100e18, deadline);

        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        vault.depositWithPermit(alice, 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function testFuzz_RevertWhen_WithdrawSignerIsNotOwner(uint256 pk) public {
        pk = bound(pk, 1, SECP256K1_ORDER - 1);
        vm.assume(pk != ALICE_PK);
        _depositWithPermit(ALICE_PK, alice, 100e18);
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signWithdraw(pk, alice, bob, 100e18, deadline);

        vm.expectRevert(GaslessVault.InvalidWithdrawSignature.selector);
        vault.withdrawBySig(alice, bob, 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function testFuzz_RevertWhen_WithdrawExceedsBalance(uint256 deposited, uint256 excess) public {
        deposited = bound(deposited, 1, ALICE_AMOUNT);
        excess = bound(excess, 1, type(uint256).max - deposited);
        _depositWithPermit(ALICE_PK, alice, deposited);

        vm.expectRevert(GaslessVault.InsufficientVaultBalance.selector);
        vm.prank(alice);
        vault.withdraw(alice, deposited + excess);
    }
}
