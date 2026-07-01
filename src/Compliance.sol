// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IdentityRegistry} from "./IdentityRegistry.sol";

/// @title Compliance
/// @notice Modular compliance rules engine for the RWA token. Kept as its
///         own contract (rather than baked into the token) so rules can be
///         swapped or extended without redeploying the token itself -
///         mirrors how ERC-3643's ModularCompliance works in production
///         systems.
contract Compliance {
    address public owner;
    IdentityRegistry public identityRegistry;

    /// @notice country codes that are blocked outright (e.g. sanctioned jurisdictions)
    mapping(uint16 => bool) public blockedCountry;

    /// @notice accounts frozen by an agent (e.g. suspected fraud, legal hold)
    mapping(address => bool) public frozen;

    /// @notice optional cap on number of distinct token holders (common in Reg D style offerings)
    uint256 public maxHolders;
    uint256 public currentHolders;

    event BlockedCountrySet(uint16 country, bool blocked);
    event Frozen(address indexed account, bool isFrozen);
    event MaxHoldersSet(uint256 maxHolders);

    error NotOwner();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor(address _owner, IdentityRegistry _identityRegistry, uint256 _maxHolders) {
        owner = _owner;
        identityRegistry = _identityRegistry;
        maxHolders = _maxHolders;
    }

    function setBlockedCountry(uint16 country, bool blocked) external onlyOwner {
        blockedCountry[country] = blocked;
        emit BlockedCountrySet(country, blocked);
    }

    function setFrozen(address account, bool isFrozen) external onlyOwner {
        frozen[account] = isFrozen;
        emit Frozen(account, isFrozen);
    }

    function setMaxHolders(uint256 _maxHolders) external onlyOwner {
        maxHolders = _maxHolders;
        emit MaxHoldersSet(_maxHolders);
    }

    /// @notice called by the token BEFORE a transfer to decide if it's allowed.
    /// @dev mint is modeled as `from == address(0)`, burn as `to == address(0)`.
    function canTransfer(address from, address to, uint256 /*amount*/ ) external view returns (bool) {
        // frozen accounts can neither send nor receive
        if (frozen[from] || frozen[to]) return false;

        // minting: recipient must be verified and not from a blocked jurisdiction
        if (from == address(0)) {
            return _investorAllowed(to);
        }

        // burning (redemption): sender must still be a recognized investor
        if (to == address(0)) {
            return identityRegistry.isVerified(from);
        }

        // ordinary transfer: both parties must be verified + not blocked
        return _investorAllowed(from) && _investorAllowed(to);
    }

    function _investorAllowed(address investor) internal view returns (bool) {
        if (!identityRegistry.isVerified(investor)) return false;
        uint16 country = identityRegistry.countryOf(investor);
        if (blockedCountry[country]) return false;
        return true;
    }

    /// @notice pre-flight check used specifically for minting, so we don't
    ///         exceed maxHolders when onboarding a brand new investor.
    function canMint(address to, bool toIsNewHolder) external view returns (bool) {
        if (!_investorAllowed(to)) return false;
        if (toIsNewHolder && maxHolders != 0 && currentHolders >= maxHolders) return false;
        return true;
    }

    function registerNewHolder() external {
        currentHolders += 1;
    }

    function deregisterHolder() external {
        if (currentHolders > 0) currentHolders -= 1;
    }
}
