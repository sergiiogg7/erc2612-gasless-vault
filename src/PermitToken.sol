// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";

/// @title PermitToken
/// @notice ERC-20 with ERC-2612 `permit`: an allowance can be granted with an off-chain EIP-712 signature.
/// @dev All behavior comes from OpenZeppelin `ERC20Permit`. The token name is also the EIP-712 domain name.
contract PermitToken is ERC20, ERC20Permit {
    /// @param name_ Token name and EIP-712 domain name
    /// @param symbol_ Token symbol
    /// @param initialSupply Amount minted to the deployer, in base units
    constructor(string memory name_, string memory symbol_, uint256 initialSupply)
        ERC20(name_, symbol_)
        ERC20Permit(name_)
    {
        _mint(msg.sender, initialSupply);
    }
}
