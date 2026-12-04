// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {GaslessVault} from "../src/GaslessVault.sol";
import {PermitToken} from "../src/PermitToken.sol";

/// @notice Deploys on a local Anvil node and funds the demo user with tokens, but no ETH
/// @dev Uses Anvil's PUBLIC development key 0. Never use it on a real network.
///      forge script script/LocalDeploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
contract LocalDeploy is Script {
    uint256 internal constant ANVIL_KEY_0 = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
    /// @dev Address of the demo user key in `client/src/demo.ts`
    uint256 internal constant DEMO_USER_KEY = 0xA11CE;
    uint256 internal constant SUPPLY = 1_000_000e18;
    uint256 internal constant USER_TOKENS = 1_000e18;

    function run() external returns (PermitToken token, GaslessVault vault) {
        vm.startBroadcast(ANVIL_KEY_0);
        token = new PermitToken("PermitToken", "PTK", SUPPLY);
        vault = new GaslessVault(token);
        token.transfer(vm.addr(DEMO_USER_KEY), USER_TOKENS);
        vm.stopBroadcast();

        console.log("TOKEN=%s", address(token));
        console.log("VAULT=%s", address(vault));
    }
}
