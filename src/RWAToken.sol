// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IdentityRegistry} from "./IdentityRegistry.sol";
import {Compliance} from "./Compliance.sol";

/// @title RWAToken
/// @notice A permissioned ERC20 representing a fractional claim on an
///         off-chain / real-world asset (e.g. a fund share, a note, a
///         pool position). Every mint, transfer, and burn is routed
///         through an IdentityRegistry + Compliance check before it's
///         allowed to settle - this is the core pattern behind ERC-3643
///         (T-REX) style security tokens.
/// @dev This is a teaching/portfolio-project implementation, not audited.
///      Do not use in production without a real audit and legal review.
contract RWAToken is ERC20, Ownable {
    IdentityRegistry public identityRegistry;
    Compliance public compliance;

    /// @notice agents can mint (issue) and force-transfer (recover) tokens
    ///         on behalf of the issuer - e.g. a transfer agent role.
    mapping(address => bool) public agents;

    event AgentSet(address indexed agent, bool allowed);
    event ForcedTransfer(address indexed from, address indexed to, uint256 amount, string reason);
    event Redeemed(address indexed investor, uint256 amount);

    error NotAgent();
    error NotCompliant();
    error ZeroAddress();

    modifier onlyAgent() {
        if (!agents[msg.sender] && msg.sender != owner()) revert NotAgent();
        _;
    }

    constructor(
        string memory name_,
        string memory symbol_,
        IdentityRegistry _identityRegistry,
        Compliance _compliance,
        address initialOwner
    ) ERC20(name_, symbol_) Ownable(initialOwner) {
        identityRegistry = _identityRegistry;
        compliance = _compliance;
        agents[initialOwner] = true;
    }

    function setAgent(address agent, bool allowed) external onlyOwner {
        agents[agent] = allowed;
        emit AgentSet(agent, allowed);
    }

    // ---------------------------------------------------------------
    // Issuance (mint) - only agents can issue, and only to verified,
    // compliant investors.
    // ---------------------------------------------------------------

    /// @notice Issue new tokens to a verified investor.
    function issue(address to, uint256 amount) external onlyAgent {
        if (to == address(0)) revert ZeroAddress();
        bool isNewHolder = balanceOf(to) == 0;
        if (!compliance.canMint(to, isNewHolder)) revert NotCompliant();
        if (isNewHolder) compliance.registerNewHolder();
        _mint(to, amount);
    }

    // ---------------------------------------------------------------
    // Redemption (burn) - investor redeems their claim against the
    // real-world asset off-chain; agent burns the on-chain token to
    // match once the off-chain settlement instruction is confirmed.
    // ---------------------------------------------------------------

    /// @notice Investor-initiated redemption of their own tokens.
    function redeem(uint256 amount) external {
        if (!compliance.canTransfer(msg.sender, address(0), amount)) revert NotCompliant();
        bool willBeEmpty = balanceOf(msg.sender) == amount;
        _burn(msg.sender, amount);
        if (willBeEmpty) compliance.deregisterHolder();
        emit Redeemed(msg.sender, amount);
    }

    /// @notice Agent-initiated forced transfer - used for legal recovery
    ///         (lost keys, court order, sanctions) which is a standard
    ///         feature of regulated security tokens and not something
    ///         you'd ever add to a normal ERC20.
    function forcedTransfer(address from, address to, uint256 amount, string calldata reason) external onlyAgent {
        if (!identityRegistry.isVerified(to)) revert NotCompliant();
        bool fromWillBeEmpty = balanceOf(from) == amount;
        bool toIsNewHolder = balanceOf(to) == 0;
        _transfer(from, to, amount);
        if (fromWillBeEmpty) compliance.deregisterHolder();
        if (toIsNewHolder) compliance.registerNewHolder();
        emit ForcedTransfer(from, to, amount, reason);
    }

    // ---------------------------------------------------------------
    // Standard transfer path - gated through compliance on every hop.
    // ---------------------------------------------------------------

    function _update(address from, address to, uint256 value) internal override {
        // mint and burn go through issue()/redeem()/forcedTransfer() above,
        // which already performed their own compliance checks - but we
        // still gate here as defense in depth for the plain transfer path.
        if (from != address(0) && to != address(0)) {
            if (!compliance.canTransfer(from, to, value)) revert NotCompliant();
        }
        super._update(from, to, value);
    }

    /// @dev overridden so a plain `transfer()` also updates holder bookkeeping
    function transfer(address to, uint256 value) public override returns (bool) {
        bool toIsNewHolder = balanceOf(to) == 0;
        bool fromWillBeEmpty = balanceOf(msg.sender) == value;
        bool ok = super.transfer(to, value);
        if (toIsNewHolder && value > 0) compliance.registerNewHolder();
        if (fromWillBeEmpty && value > 0) compliance.deregisterHolder();
        return ok;
    }

    function transferFrom(address from, address to, uint256 value) public override returns (bool) {
        bool toIsNewHolder = balanceOf(to) == 0;
        bool fromWillBeEmpty = balanceOf(from) == value;
        bool ok = super.transferFrom(from, to, value);
        if (toIsNewHolder && value > 0) compliance.registerNewHolder();
        if (fromWillBeEmpty && value > 0) compliance.deregisterHolder();
        return ok;
    }
}
