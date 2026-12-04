// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @notice Token code that calls back into the vault during a transfer. Its runtime code is placed on the
/// real token address with `vm.etch`, because the vault's token is immutable.
contract UnitReentrantToken {
    address private immutable VAULT;
    bytes4 private immutable TARGET;

    constructor(address vault_, bytes4 target_) {
        VAULT = vault_;
        TARGET = target_;
    }

    function permit(address, address, uint256, uint256, uint8, bytes32, bytes32) external {}

    function transfer(address, uint256) external returns (bool) {
        _reenter();
        return true;
    }

    function transferFrom(address, address, uint256) external returns (bool) {
        _reenter();
        return true;
    }

    /// @dev Calls the target function with zeroed arguments and bubbles up the revert
    function _reenter() private {
        (bool ok, bytes memory data) = VAULT.call(abi.encodePacked(TARGET, new bytes(224)));
        if (!ok) {
            assembly {
                revert(add(data, 32), mload(data))
            }
        }
    }
}
