// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {GaslessVault} from "../src/GaslessVault.sol";
import {PermitToken} from "../src/PermitToken.sol";

/// @notice Deploys the token and the vault with the configuration read from the environment (see `.env.example`)
/// @dev forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast
contract Deploy is Script {
    function run() external returns (PermitToken token, GaslessVault vault) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        string memory name = vm.envString("TOKEN_NAME");
        string memory symbol = vm.envString("TOKEN_SYMBOL");
        uint256 supply = vm.envUint("TOKEN_SUPPLY");

        vm.startBroadcast(deployerKey);
        token = new PermitToken(name, symbol, supply);
        vault = new GaslessVault(token);
        vm.stopBroadcast();

        console.log("PermitToken ", address(token));
        console.log("GaslessVault", address(vault));
    }
}
