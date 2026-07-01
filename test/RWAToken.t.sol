// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {Compliance} from "../src/Compliance.sol";
import {RWAToken} from "../src/RWAToken.sol";

contract RWATokenTest is Test {
    IdentityRegistry registry;
    Compliance compliance;
    RWAToken token;

    address issuer = address(this);
    address alice = address(0xA11CE); // verified, US
    address bob = address(0xB0B);     // verified, US
    address carol = address(0xCA401); // NOT verified
    address dave = address(0xDA5E);   // verified, blocked country

    uint16 constant US = 840;
    uint16 constant SANCTIONED = 999;

    function setUp() public {
        registry = new IdentityRegistry(issuer);
        compliance = new Compliance(issuer, registry, 0); // no holder cap for base tests

        token = new RWAToken("Tokenized Fund Share", "TFS", registry, compliance, issuer);

        registry.registerIdentity(alice, US);
        registry.registerIdentity(bob, US);
        registry.registerIdentity(dave, SANCTIONED);
        compliance.setBlockedCountry(SANCTIONED, true);
        // carol intentionally left unverified
    }

    // ---------------- Issuance ----------------

    function test_IssueToVerifiedInvestor_Succeeds() public {
        token.issue(alice, 100 ether);
        assertEq(token.balanceOf(alice), 100 ether);
    }

    function test_IssueToUnverifiedInvestor_Reverts() public {
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.issue(carol, 100 ether);
    }

    function test_IssueToBlockedCountry_Reverts() public {
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.issue(dave, 100 ether);
    }

    function test_NonAgentCannotIssue() public {
        vm.prank(alice);
        vm.expectRevert(RWAToken.NotAgent.selector);
        token.issue(bob, 1 ether);
    }

    // ---------------- Transfers ----------------

    function test_TransferBetweenVerifiedInvestors_Succeeds() public {
        token.issue(alice, 100 ether);
        vm.prank(alice);
        token.transfer(bob, 40 ether);
        assertEq(token.balanceOf(alice), 60 ether);
        assertEq(token.balanceOf(bob), 40 ether);
    }

    function test_TransferToUnverifiedRecipient_Reverts() public {
        token.issue(alice, 100 ether);
        vm.prank(alice);
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.transfer(carol, 10 ether);
    }

    function test_TransferFromFrozenAccount_Reverts() public {
        token.issue(alice, 100 ether);
        compliance.setFrozen(alice, true);
        vm.prank(alice);
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.transfer(bob, 10 ether);
    }

    function test_TransferToFrozenAccount_Reverts() public {
        token.issue(alice, 100 ether);
        compliance.setFrozen(bob, true);
        vm.prank(alice);
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.transfer(bob, 10 ether);
    }

    // ---------------- Redemption ----------------

    function test_Redeem_BurnsAndDeregistersHolder() public {
        token.issue(alice, 100 ether);
        assertEq(compliance.currentHolders(), 1);

        vm.prank(alice);
        token.redeem(100 ether);

        assertEq(token.balanceOf(alice), 0);
        assertEq(compliance.currentHolders(), 0);
    }

    function test_Redeem_RevokedIdentityCannotRedeem() public {
        token.issue(alice, 100 ether);
        registry.revokeIdentity(alice);

        vm.prank(alice);
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.redeem(50 ether);
    }

    // ---------------- Forced transfer (legal recovery) ----------------

    function test_ForcedTransfer_MovesTokensBetweenVerifiedAccounts() public {
        token.issue(alice, 100 ether);
        token.forcedTransfer(alice, bob, 100 ether, "lost wallet - court order");
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), 100 ether);
    }

    function test_ForcedTransfer_ToUnverifiedRecipient_Reverts() public {
        token.issue(alice, 100 ether);
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.forcedTransfer(alice, carol, 100 ether, "attempted recovery");
    }

    function test_NonAgentCannotForceTransfer() public {
        token.issue(alice, 100 ether);
        vm.prank(bob);
        vm.expectRevert(RWAToken.NotAgent.selector);
        token.forcedTransfer(alice, bob, 100 ether, "not allowed");
    }

    // ---------------- Holder cap ----------------

    function test_MaxHolders_BlocksNewHolderOnceCapReached() public {
        compliance.setMaxHolders(1);
        token.issue(alice, 100 ether); // holder #1, fine
        vm.expectRevert(RWAToken.NotCompliant.selector);
        token.issue(bob, 1 ether); // would be holder #2, over cap
    }

    function test_MaxHolders_DoesNotBlockToppingUpExistingHolder() public {
        compliance.setMaxHolders(1);
        token.issue(alice, 100 ether);
        token.issue(alice, 50 ether); // same holder, should still work
        assertEq(token.balanceOf(alice), 150 ether);
    }
}
