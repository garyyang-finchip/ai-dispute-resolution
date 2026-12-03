// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFBase, T} from "./ADRFBase.t.sol";
import {IADRFDisputeRegistry} from "adrf/interfaces/IADRFDisputeRegistry.sol";
import {AttestorQuorumRule} from "adrf/examples/AttestorQuorumRule.sol";

/// Warms what the rule's evaluation reads through its public view, then expires the case, in one transaction.
contract WarmThenExpire {
    function run(IADRFDisputeRegistry reg, AttestorQuorumRule rule, bytes32 panel, bytes32 id, uint32 round) external {
        rule.tallyOf(panel, id, 0, round);
        reg.expireDecision(id);
    }
}

/// Reports whether the tally slot of a round is cold at the start of the transaction that calls it.
contract ColdProbe {
    function tallyIsCold(AttestorQuorumRule rule, bytes32 panel, bytes32 id, uint32 round)
        external
        view
        returns (bool)
    {
        uint256 g = gasleft();
        rule.tallyOf(panel, id, 0, round);
        uint256 first = g - gasleft();
        g = gasleft();
        rule.tallyOf(panel, id, 0, round);
        uint256 second = g - gasleft();
        return first >= second + 2_000; // a cold SLOAD costs 2,000 more than a warm one (EIP-2929)
    }
}

/// The ADRFPanelScale cases with real transaction boundaries instead of `vm.cool`: under `forge test --isolate`
/// every top-level call from the test is its own transaction and starts with every account and slot cold, so the
/// warm case warms through a contract inside the expiry transaction, as a caller on a network would. When isolation
/// is off (the default before Foundry 1.10, or `FOUNDRY_ISOLATE=false`) the whole test is one transaction, the
/// slots are already warm, and the tests skip instead of passing without checking anything.
/// Run: forge test --isolate --match-contract ADRFPanelScaleIsolatedTest
/// Report: https://ethereum-magicians.org/t/30121/28
contract ADRFPanelScaleIsolatedTest is ADRFBase {
    uint256 constant N = 301;
    uint32 constant K = 151;

    bytes32 bigPanel;
    ColdProbe probe;

    function setUp() public override {
        super.setUp();
        address[] memory big = new address[](N);
        for (uint256 i = 0; i < N; i++) big[i] = vm.addr(uint256(keccak256(abi.encode("large panel", i))));
        bigPanel = rule.registerPanel(big, K);
        probe = new ColdProbe();
    }

    function _bigCaseWithQuorum() private returns (bytes32 id) {
        T.PolicySpec memory p = servicePolicy(keccak256("large panel"), 1, bytes32(0), false);
        p.methods[2].params = bigPanel;
        policyId = pol.registerPolicy(p);
        bindingId = escrow.bindTo(bindingInput(policyId, T.AcceptanceMode.PRE_COMMIT));
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.prank(provider);
        escrow.deliver(callId, V2);
        vm.prank(provider);
        escrow.settle(callId);
        id = fileAs(client, performanceClaim());
        for (uint256 i = 0; i < K; i++) {
            vm.prank(vm.addr(uint256(keccak256(abi.encode("large panel", i)))));
            rule.attest(bigPanel, id, 0, T.Value.FALSE);
        }
        vm.warp(reg.getClock(id).decisionDeadline + 1);
    }

    function _skipUnlessIsolated(bytes32 id) private {
        uint32 round = reg.getClock(id).roundCount;
        if (!probe.tallyIsCold(rule, bigPanel, id, round)) {
            emit log("skipped: run with forge test --isolate for real transaction boundaries");
            vm.skip(true);
        }
    }

    function _assertPanelAnswer(bytes32 id) private view {
        T.Finding memory f = reg.getFinding(id, 0);
        assertValue(f.value, T.Value.FALSE);
        assertReason(f.reason, T.Reason.NONE);
        assertEq(f.acceptedBy, address(rule));
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.Sustained));
    }

    /// A cold expiry in its own transaction, with a gas limit far above the rule's allowance.
    function test_isolated_coldExpiryRecordsThePanelAnswer() public {
        bytes32 id = _bigCaseWithQuorum();
        _skipUnlessIsolated(id);
        vm.prank(rando);
        reg.expireDecision{gas: 10_000_000}(id);
        _assertPanelAnswer(id);
    }

    /// The tally warmed through the rule's public view in the same transaction as the expiry.
    function test_isolated_warmedExpiryRecordsThePanelAnswer() public {
        bytes32 id = _bigCaseWithQuorum();
        _skipUnlessIsolated(id);
        WarmThenExpire w = new WarmThenExpire();
        vm.prank(rando);
        w.run{gas: 10_000_000}(reg, rule, bigPanel, id, reg.getClock(id).roundCount);
        _assertPanelAnswer(id);
    }
}
