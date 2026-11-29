// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFBase, T, E} from "./ADRFBase.t.sol";
import {IADRFEvidenceRule} from "adrf/interfaces/IADRFEvidenceRule.sol";
import {ADRFDisputeRegistry} from "adrf/ADRFDisputeRegistry.sol";

/// Revision 7: the reference attestor rule keeps the counts of each round as attestations arrive, so its evaluation
/// reads the same few storage slots at any panel size. A caller can warm state in the same transaction before an
/// expiry (an access list, an earlier call such as `tallyOf`) but never cool it; with a cost that grew with the
/// panel, a large enough panel let the caller choose between the panel's answer and TIMEOUT. Report:
/// https://ethereum-magicians.org/t/30121/20
contract ADRFPanelScaleTest is ADRFBase {
    uint256 constant N = 301;
    uint32 constant K = 151;

    address[] big;
    bytes32 bigPanel;

    function setUp() public override {
        super.setUp();
        for (uint256 i = 0; i < N; i++) big.push(vm.addr(uint256(keccak256(abi.encode("large panel", i)))));
        bigPanel = rule.registerPanel(big, K);
    }

    /// Every account a cold expiry touches, cooled with its storage: a fresh transaction.
    function _coolAll() private {
        vm.cool(address(rule));
        vm.cool(address(registry));
        vm.cool(address(pol));
        vm.cool(registry.bindingModule());
        vm.cool(registry.filingModule());
        vm.cool(registry.resolutionModule());
        vm.cool(registry.decisionModule());
        vm.cool(registry.recordModule());
        vm.cool(registry.outcomeModule());
    }

    /// A performance claim under a policy whose evidenced method is the rule with the large panel, with the
    /// panel's FALSE quorum formed inside the window, past the decision deadline.
    function _bigCaseWithQuorum() private returns (bytes32 id) {
        T.PolicySpec memory p = servicePolicy(keccak256("large panel"), 1, bytes32(0), false);
        p.methods[2].params = bigPanel;
        policyId = pol.registerPolicy(p);
        bindingId = escrow.bindTo(bindingInput(policyId, T.AcceptanceMode.PRE_COMMIT));
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.startPrank(provider);
        escrow.deliver(callId, V2);
        escrow.settle(callId);
        vm.stopPrank();
        id = fileAs(client, performanceClaim());
        for (uint256 i = 0; i < K; i++) {
            vm.prank(big[i]);
            rule.attest(bigPanel, id, 0, T.Value.FALSE);
        }
        vm.warp(reg.getClock(id).decisionDeadline + 1);
    }

    function _coldEvaluationGas(bytes32 id, bytes32 panel) private returns (uint256 used) {
        _coolAll();
        uint256 g = gasleft();
        rule.evaluate(id, 0, PROP_PERFORMED, panel, "");
        used = g - gasleft();
    }

    function test_largePanel_expiryRecordsTheSameAnswerColdOrWarm() public {
        bytes32 id = _bigCaseWithQuorum();
        uint256 snap = vm.snapshotState();

        _coolAll();
        reg.expireDecision(id);
        T.Finding memory cold = reg.getFinding(id, 0);
        vm.revertToState(snap);

        (uint32 yes, uint32 no) = rule.tallyOf(bigPanel, id, 0, 1); // warms what an evaluation reads
        assertEq(yes, 0);
        assertEq(no, K);
        reg.expireDecision(id);
        T.Finding memory warm = reg.getFinding(id, 0);

        assertValue(cold.value, T.Value.FALSE);
        assertReason(cold.reason, T.Reason.NONE);
        assertEq(cold.acceptedBy, address(rule));
        assertValue(warm.value, cold.value);
        assertReason(warm.reason, cold.reason);
        assertEq(warm.resultHash, cold.resultHash);
        assertEq(warm.supportKinds, cold.supportKinds);
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.Sustained));
    }

    /// The cold cost of an evaluation does not depend on the panel: 301 attestors cost what 3 cost, a small
    /// fraction of the 1,000,000 allowance.
    function test_evaluationCostDoesNotGrowWithThePanel() public {
        bytes32 bigCase = _bigCaseWithQuorum();
        bytes32 smallCase = fileAs(client, qualityClaim()); // any admitted case; the fixture panel's counts are zero
        uint256 large = _coldEvaluationGas(bigCase, bigPanel);
        uint256 small = _coldEvaluationGas(smallCase, panelId);
        assertApproxEqAbs(large, small, 1_000, "the same slots, whatever the panel");
        assertLt(large, 60_000, "far below the allowance with every slot cold");
    }

    /// The counts are kept per sub-question and per round, and an attestor's revision moves its vote.
    function test_countsAreKeptPerSubQuestionAndRound() public {
        T.ClaimInput memory c = performanceClaim();
        c.subQuestions = new T.SubQuestionInput[](2);
        c.subQuestions[0] = sub(keccak256("the delivery reached the client"), T.QuestionType.EVIDENCED, KIND_RESULT, bytes32(0));
        c.subQuestions[1] = sub(PROP_PERFORMED, T.QuestionType.EVIDENCED, KIND_RESULT, bytes32(0));
        c.decisive = 1;
        bytes32 id = fileAs(client, c);

        vm.prank(attestors[0]);
        rule.attest(panelId, id, 0, T.Value.TRUE);
        vm.prank(attestors[0]);
        rule.attest(panelId, id, 1, T.Value.TRUE);
        vm.prank(attestors[0]);
        rule.attest(panelId, id, 1, T.Value.FALSE); // revised before a quorum
        vm.prank(attestors[1]);
        rule.attest(panelId, id, 1, T.Value.FALSE);
        (uint32 yes0, uint32 no0) = rule.tallyOf(panelId, id, 0, 1);
        (uint32 yes1, uint32 no1) = rule.tallyOf(panelId, id, 1, 1);
        assertEq(yes0, 1);
        assertEq(no0, 0);
        assertEq(yes1, 0);
        assertEq(no1, 2);

        reg.resolveEvidenced(id, 1, "");
        assertValue(reg.getFinding(id, 1).value, T.Value.FALSE);
        reg.decide(id);
        vm.prank(provider);
        uint32[] memory targets = new uint32[](1);
        targets[0] = 1;
        reg.requestReview(id, T.REVIEW_EVIDENCE, targets);
        (uint32 yes2, uint32 no2) = rule.tallyOf(panelId, id, 1, 2);
        assertEq(yes2 + no2, 0, "a review round starts from zero");
        (yes1, no1) = rule.tallyOf(panelId, id, 1, 1);
        assertEq(no1, 2, "round 1 keeps its counts");
        vm.prank(attestors[2]);
        rule.attest(panelId, id, 1, T.Value.TRUE);
        (yes2, no2) = rule.tallyOf(panelId, id, 1, 2);
        assertEq(yes2, 1);
        assertEq(no2, 0);
    }

    /// Registration keeps the panel rules with the membership map: a duplicate or a zero attestor is refused.
    function test_panelRules_holdForTheMembershipMap() public {
        address[] memory dup = new address[](3);
        dup[0] = address(0x1);
        dup[1] = address(0x2);
        dup[2] = address(0x1);
        vm.expectRevert(abi.encodeWithSignature("Rule_BadPanel()"));
        rule.registerPanel(dup, 2);
        dup[2] = address(0);
        vm.expectRevert(abi.encodeWithSignature("Rule_BadPanel()"));
        rule.registerPanel(dup, 2);
        assertEq(rule.registerPanel(big, K), bigPanel, "registering the same panel again returns it");
        vm.prank(address(0xBEEF));
        vm.expectRevert(abi.encodeWithSignature("Rule_NotAttestor(address)", address(0xBEEF)));
        rule.attest(bigPanel, bytes32(0), 0, T.Value.TRUE);
    }
}
