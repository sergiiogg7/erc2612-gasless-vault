// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {GaslessVault} from "../../src/GaslessVault.sol";
import {PermitToken} from "../../src/PermitToken.sol";

/// @notice Shared deployment and an independent implementation of the off-chain hashing
abstract contract Fixture is Test {
    bytes32 internal constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 internal constant PERMIT_TYPEHASH =
        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");
    bytes32 internal constant WITHDRAW_TYPEHASH =
        keccak256("WithdrawAuthorization(address owner,address to,uint256 amount,uint256 nonce,uint256 deadline)");

    uint256 internal constant INITIAL_SUPPLY = 1_000_000e18;
    uint256 internal constant ALICE_AMOUNT = 10_000e18;
    uint256 internal constant ALICE_PK = 0xA11CE;
    uint256 internal constant BOB_PK = 0xB0B;

    PermitToken internal token;
    GaslessVault internal vault;

    address internal alice;
    address internal bob;
    address internal relayer = makeAddr("relayer");

    struct Sig {
        uint8 v;
        bytes32 r;
        bytes32 s;
    }

    function setUp() public virtual {
        alice = vm.addr(ALICE_PK);
        bob = vm.addr(BOB_PK);

        token = new PermitToken("PermitToken", "PTK", INITIAL_SUPPLY);
        vault = new GaslessVault(token);
        token.transfer(alice, ALICE_AMOUNT);
    }

    function _domainSeparator(string memory name, address verifyingContract) internal view returns (bytes32) {
        return keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256(bytes(name)), keccak256("1"), block.chainid, verifyingContract)
        );
    }

    function _sign(uint256 pk, bytes32 domainSeparator, bytes32 structHash) internal pure returns (Sig memory sig) {
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
        (sig.v, sig.r, sig.s) = vm.sign(pk, digest);
    }

    /// @dev Permit of `owner` for the vault, with the token's current nonce
    function _signPermit(uint256 pk, address owner, uint256 value, uint256 deadline)
        internal
        view
        returns (Sig memory)
    {
        bytes32 structHash = keccak256(
            abi.encode(PERMIT_TYPEHASH, owner, address(vault), value, token.nonces(owner), deadline)
        );
        return _sign(pk, _domainSeparator("PermitToken", address(token)), structHash);
    }

    /// @dev WithdrawAuthorization of `owner`, with the vault's current nonce
    function _signWithdraw(uint256 pk, address owner, address to, uint256 amount, uint256 deadline)
        internal
        view
        returns (Sig memory)
    {
        bytes32 structHash = keccak256(abi.encode(WITHDRAW_TYPEHASH, owner, to, amount, vault.nonces(owner), deadline));
        return _sign(pk, _domainSeparator("GaslessVault", address(vault)), structHash);
    }

    function _depositWithPermit(uint256 pk, address owner, uint256 amount) internal {
        uint256 deadline = block.timestamp + 1 hours;
        Sig memory sig = _signPermit(pk, owner, amount, deadline);
        vm.prank(relayer);
        vault.depositWithPermit(owner, amount, deadline, sig.v, sig.r, sig.s);
    }
}
