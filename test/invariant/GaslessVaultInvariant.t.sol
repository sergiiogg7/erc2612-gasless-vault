// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GaslessVault} from "../../src/GaslessVault.sol";
import {PermitToken} from "../../src/PermitToken.sol";
import {Fixture} from "../helpers/Fixture.sol";

/// @notice Drives the vault with several signers and keeps its own record of what should have happened
contract VaultHandler is Fixture {
    uint256 internal constant ACTORS = 3;

    address[ACTORS] public actors;
    uint256[ACTORS] internal keys;

    mapping(address actor => uint256 amount) public ghostBalance;
    mapping(address actor => uint256 uses) public ghostNonceUses;
    uint256 public ghostDonated;

    constructor(PermitToken token_, GaslessVault vault_) {
        token = token_;
        vault = vault_;
        for (uint256 i; i < ACTORS; ++i) {
            keys[i] = i + 1;
            actors[i] = vm.addr(keys[i]);
        }
    }

    function deposit(uint256 seed, uint256 amount) external {
        address actor = actors[seed % ACTORS];
        uint256 available = token.balanceOf(actor);
        if (available == 0) return;
        amount = bound(amount, 1, available);

        vm.startPrank(actor);
        token.approve(address(vault), amount);
        vault.deposit(amount);
        vm.stopPrank();

        ghostBalance[actor] += amount;
    }

    function depositWithPermit(uint256 seed, uint256 amount) external {
        uint256 i = seed % ACTORS;
        address actor = actors[i];
        uint256 available = token.balanceOf(actor);
        if (available == 0) return;
        amount = bound(amount, 1, available);

        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(keys[i], actor, amount, deadline);
        vault.depositWithPermit(actor, amount, deadline, sig.v, sig.r, sig.s);

        ghostBalance[actor] += amount;
    }

    function withdraw(uint256 seed, uint256 amount) external {
        address actor = actors[seed % ACTORS];
        if (ghostBalance[actor] == 0) return;
        amount = bound(amount, 1, ghostBalance[actor]);

        vm.prank(actor);
        vault.withdraw(actor, amount);

        ghostBalance[actor] -= amount;
    }

    function withdrawBySig(uint256 seed, uint256 toSeed, uint256 amount) external {
        uint256 i = seed % ACTORS;
        address actor = actors[i];
        address to = actors[toSeed % ACTORS];
        if (ghostBalance[actor] == 0) return;
        amount = bound(amount, 1, ghostBalance[actor]);

        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signWithdraw(keys[i], actor, to, amount, deadline);
        vault.withdrawBySig(actor, to, amount, deadline, sig.v, sig.r, sig.s);

        ghostBalance[actor] -= amount;
        ghostNonceUses[actor] += 1;
    }

    function cancelNonce(uint256 seed) external {
        address actor = actors[seed % ACTORS];

        vm.prank(actor);
        vault.cancelNonce();

        ghostNonceUses[actor] += 1;
    }

    function donate(uint256 seed, uint256 amount) external {
        address actor = actors[seed % ACTORS];
        amount = bound(amount, 0, token.balanceOf(actor) / 10);

        vm.prank(actor);
        token.transfer(address(vault), amount);

        ghostDonated += amount;
    }
}

contract GaslessVaultInvariantTest is Fixture {
    VaultHandler internal handler;

    function setUp() public override {
        super.setUp();
        handler = new VaultHandler(token, vault);
        for (uint256 i; i < 3; ++i) {
            token.transfer(handler.actors(i), 100_000e18);
        }

        bytes4[] memory selectors = new bytes4[](6);
        selectors[0] = VaultHandler.deposit.selector;
        selectors[1] = VaultHandler.depositWithPermit.selector;
        selectors[2] = VaultHandler.withdraw.selector;
        selectors[3] = VaultHandler.withdrawBySig.selector;
        selectors[4] = VaultHandler.cancelNonce.selector;
        selectors[5] = VaultHandler.donate.selector;
        targetContract(address(handler));
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
    }

    /// @notice The vault holds exactly the sum of all balances plus what was sent to it directly
    function invariant_TokenBalanceEqualsDepositsPlusDonations() public view {
        uint256 sum;
        for (uint256 i; i < 3; ++i) {
            sum += vault.vaultBalanceOf(handler.actors(i));
        }
        assertEq(token.balanceOf(address(vault)), sum + handler.ghostDonated());
    }

    /// @notice Each balance equals what that account deposited minus what it withdrew
    function invariant_BalancesMatchTheRecordedOperations() public view {
        for (uint256 i; i < 3; ++i) {
            address actor = handler.actors(i);
            assertEq(vault.vaultBalanceOf(actor), handler.ghostBalance(actor));
        }
    }

    /// @notice The vault nonce advances once per signed withdrawal or cancellation, and for nothing else
    function invariant_VaultNonceCountsSignedWithdrawalsAndCancellations() public view {
        for (uint256 i; i < 3; ++i) {
            address actor = handler.actors(i);
            assertEq(vault.nonces(actor), handler.ghostNonceUses(actor));
        }
    }
}
