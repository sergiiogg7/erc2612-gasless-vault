// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {PermitToken} from "../../src/PermitToken.sol";
import {Fixture} from "../helpers/Fixture.sol";

contract PermitTokenTest is Fixture {
    function test_ConstructorMintsSupplyToDeployer() public view {
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balanceOf(address(this)), INITIAL_SUPPLY - ALICE_AMOUNT);
        assertEq(token.symbol(), "PTK");
    }

    function test_DomainSeparatorUsesTokenNameAndAddress() public view {
        assertEq(token.DOMAIN_SEPARATOR(), _domainSeparator("PermitToken", address(token)));
    }

    function test_PermitSetsAllowanceAndUsesNonce() public {
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(ALICE_PK, alice, 100e18, deadline);

        vm.prank(relayer);
        token.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);

        assertEq(token.allowance(alice, address(vault)), 100e18);
        assertEq(token.nonces(alice), 1);
    }

    function test_RevertWhen_PermitIsExpired() public {
        uint256 deadline = block.timestamp - 1;
        Sig memory sig = _signPermit(ALICE_PK, alice, 100e18, deadline);

        vm.expectRevert(abi.encodeWithSelector(ERC20Permit.ERC2612ExpiredSignature.selector, deadline));
        token.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_PermitSignerIsNotOwner() public {
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(BOB_PK, alice, 100e18, deadline);

        vm.expectRevert(abi.encodeWithSelector(ERC20Permit.ERC2612InvalidSigner.selector, bob, alice));
        token.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_PermitIsReplayed() public {
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(ALICE_PK, alice, 100e18, deadline);
        token.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);

        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        token.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);
    }

    function test_RevertWhen_PermitIsSentToAnotherToken() public {
        PermitToken clone = new PermitToken("PermitToken", "PTK", INITIAL_SUPPLY);
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(ALICE_PK, alice, 100e18, deadline);

        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        clone.permit(alice, address(vault), 100e18, deadline, sig.v, sig.r, sig.s);
    }
}
