// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFBase, T, E} from "./ADRFBase.t.sol";
import {UndeterminedVerifier} from "./mocks/UndeterminedVerifier.sol";

/// Revision 7: every round keeps the policy's whole resolution interval — the time between the close of its
/// evidence window and its decision deadline, at least 300 seconds — so that a method's UNDETERMINED can always be
/// resolved. Revision 8: a review can be requested only while a whole review round, evidence window and interval,
/// still fits before the hard deadline, so no review round is ever cut by it. Reports:
/// https://ethereum-magicians.org/t/30121/20 and https://ethereum-magicians.org/t/30121/28
contract ADRFResolutionIntervalTest is ADRFBase {
    uint64 constant INTERVAL = 2 * DAY; // the fixture track: a 3-day evidence window inside a 5-day decision window
    uint64 constant DECISION = 5 * DAY;

    function _attest(bytes32 id, uint32 sq, T.Value v, uint256 n) private {
        for (uint256 i = 0; i < n; i++) {
            vm.prank(attestors[i]);
            rule.attest(panelId, id, sq, v);
        }
    }

    /// Round 1 of a performance claim with a quorum, decided late — `beforeHard` before the hard deadline — by an
    /// expiry that reads it.
    function _decidedLate(uint64 beforeHard) private returns (bytes32 id, uint64 hard) {
        id = fileAs(client, performanceClaim());
        _attest(id, 0, T.Value.FALSE, 2);
        hard = reg.getClock(id).hardDeadline;
        vm.warp(hard - beforeHard);
        reg.expireDecision(id);
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.Sustained));
    }

    function test_reviewWindowClosesWhileAWholeReviewRoundStillFits() public {
        (bytes32 id, uint64 hard) = _decidedLate(6 * DAY); // one day after the decision deadline
        T.CaseClock memory k = reg.getClock(id);
        assertEq(k.reviewOpenUntil, hard - DECISION, "the review window gives way to a whole review round");
        assertState(id, T.ProcedureState.Provisional);
        vm.warp(hard - DECISION + 1);
        vm.prank(provider);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowClosed.selector, "review"));
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        reg.finalize(id);
        assertState(id, T.ProcedureState.Final);
        assertReason(reg.getRuling(id).closure, T.Reason.REVIEW_LAPSED);
    }

    function test_roundDecidedTooLateForAReviewRound_closesAtOnce() public {
        (bytes32 id,) = _decidedLate(DECISION - 1);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.NONE);
    }

    /// A formal question whose verifier answers UNDETERMINED, reviewed at the last instant of the review window:
    /// the review round ends exactly at the hard deadline with its whole evidence window, and the verifier's
    /// answer, pending until that window closes, is recorded in the interval that follows.
    function test_reviewAtTheLastInstant_givesAVerifierItsWholeWindows() public {
        UndeterminedVerifier undetermined = new UndeterminedVerifier();
        T.PolicySpec memory p = servicePolicy(keccak256("interval: verifier"), 1, bytes32(0), false);
        p.methods[0].method = address(undetermined);
        policyId = pol.registerPolicy(p);
        bindingId = escrow.bindTo(bindingInput(policyId, T.AcceptanceMode.PRE_COMMIT));
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.startPrank(provider);
        escrow.deliver(callId, V2);
        escrow.settle(callId);
        escrow.settle(callId);
        vm.stopPrank();
        bytes32 id = fileAs(client, duplicateClaim());
        T.CaseClock memory k = reg.getClock(id);
        uint64 hard = k.hardDeadline;

        vm.warp(k.evidenceCloseAt + 1);
        reg.resolveFormal(id, 0, dupInputs(callId, 2));
        assertReason(reg.getFinding(id, 0).reason, T.Reason.METHOD_UNDETERMINED);
        vm.warp(hard - 6 * DAY); // decided a day late: the review window runs to hard - DECISION
        reg.decide(id);
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.NotSustained));
        assertEq(reg.getClock(id).reviewOpenUntil, hard - DECISION);
        vm.warp(hard - DECISION);
        vm.prank(client);
        reg.requestReview(id, T.REVIEW_FACT, new uint32[](1));
        k = reg.getClock(id);
        assertEq(k.decisionDeadline, hard, "the review round ends at the hard deadline, not after it");
        assertEq(k.evidenceCloseAt, hard - INTERVAL, "the whole evidence window and the whole interval");

        vm.warp(k.evidenceCloseAt);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowOpen.selector, "evidence"));
        reg.resolveFormal(id, 0, dupInputs(callId, 2));
        vm.warp(k.evidenceCloseAt + 1);
        reg.resolveFormal(id, 0, dupInputs(callId, 2));
        T.Finding memory f = reg.getFinding(id, 0);
        assertReason(f.reason, T.Reason.METHOD_UNDETERMINED);
        assertEq(f.round, 2);
        assertEq(f.acceptedBy, address(undetermined));
        reg.decide(id);
        T.RoundRecord memory r2 = reg.getRound(id, 2);
        assertEq(uint8(r2.result), uint8(T.SubstantiveResult.NotSustained));
        assertReason(r2.reason, T.Reason.BURDEN_NOT_MET);
        assertState(id, T.ProcedureState.Final);
    }

    /// A review requested early gets its full windows, as it always did.
    function test_reviewRoundAwayFromTheHardDeadline_keepsItsFullEvidenceWindow() public {
        bytes32 id = fileAs(client, performanceClaim());
        _attest(id, 0, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        reg.decide(id);
        uint64 requestedAt = reg.getClock(id).reviewOpenUntil - DAY;
        vm.warp(requestedAt);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        T.CaseClock memory k = reg.getClock(id);
        assertEq(k.evidenceCloseAt, requestedAt + 3 * DAY);
        assertEq(k.decisionDeadline, requestedAt + 5 * DAY);
    }
}
