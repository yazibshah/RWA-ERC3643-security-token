// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IdentityRegistry
/// @notice Minimal on-chain registry of KYC/AML-verified investor addresses.
/// @dev In a production ERC-3643 style system this would wrap OnchainID
///      (ERC-734/735) claims. For v1 we keep it to a simple verified +
///      country-code whitelist, which is enough to gate transfers and is
///      easy to extend later.
contract IdentityRegistry {
    address public owner;

    /// @notice agents are allowed to register/revoke identities on behalf of the issuer
    mapping(address => bool) public agents;

    struct Identity {
        bool verified;
        uint16 country; // ISO 3166-1 numeric country code, 0 = unset
    }

    mapping(address => Identity) private _identities;

    event AgentSet(address indexed agent, bool allowed);
    event IdentityRegistered(address indexed investor, uint16 country);
    event IdentityRevoked(address indexed investor);

    error NotOwner();
    error NotAgent();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyAgent() {
        if (!agents[msg.sender] && msg.sender != owner) revert NotAgent();
        _;
    }

    constructor(address _owner) {
        owner = _owner;
        agents[_owner] = true;
    }

    function setAgent(address agent, bool allowed) external onlyOwner {
        agents[agent] = allowed;
        emit AgentSet(agent, allowed);
    }

    /// @notice Register (or update) an investor's verified identity.
    /// @param investor The wallet address being verified.
    /// @param country ISO 3166-1 numeric country code for jurisdiction checks.
    function registerIdentity(address investor, uint16 country) external onlyAgent {
        _identities[investor] = Identity({verified: true, country: country});
        emit IdentityRegistered(investor, country);
    }

    /// @notice Revoke a previously verified identity (e.g. failed re-KYC, sanctions hit).
    function revokeIdentity(address investor) external onlyAgent {
        delete _identities[investor];
        emit IdentityRevoked(investor);
    }

    function isVerified(address investor) external view returns (bool) {
        return _identities[investor].verified;
    }

    function countryOf(address investor) external view returns (uint16) {
        return _identities[investor].country;
    }
}
