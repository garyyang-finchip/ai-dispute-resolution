// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFBase, T, E} from "./ADRFBase.t.sol";
import {UndeterminedVerifier} from "./mocks/UndeterminedVerifier.sol";

/// Revision 7: every round keeps the policy's whole resolution interval — the time between the close of its
/// evidence window and its decision deadline, at least 300 seconds — so that a method's UNDETERMINED can always be
/// resolved. A review can be requested only while a review round still fits that interval before the hard
/// deadline, and a review round cut by the hard deadline shortens its evidence window instead of the interval.
/// Report: https://ethereum-magicians.org/t/30121/20
contract ADRFResolutionIntervalTest is ADRFBase {
    uint64 constant INTERVAL = 2 * DAY; // the fixture track: a 3-day evidence window inside a 5-day decision window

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

    function test_reviewWindowClosesWhileAReviewRoundStillFitsItsInterval() public {
        (bytes32 id, uint64 hard) = _decidedLate(3 * DAY);
        T.CaseClock memory k = reg.getClock(id);
        assertEq(k.reviewOpenUntil, hard - INTERVAL, "the review window gives way to the interval");
        assertState(id, T.ProcedureState.Provisional);
        vm.warp(hard - INTERVAL + 1);
        vm.prank(provider);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowClosed.selector, "review"));
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        reg.finalize(id);
        assertState(id, T.ProcedureState.Final);
        assertReason(reg.getRuling(id).closure, T.Reason.REVIEW_LAPSED);
    }

    function test_roundDecidedTooLateForAReviewRound_closesAtOnce() public {
        (bytes32 id,) = _decidedLate(INTERVAL);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.NONE);
    }

    /// A formal question whose verifier answers UNDETERMINED: in a review round cut by the hard deadline its answer
    /// is pending until the shortened evidence window closes and is recorded inside the interval that follows,
    /// where revision 6 left no instant for it (the round's evidence window closed at its decision deadline).
    function test_truncatedReviewRound_givesAVerifierItsInterval() public {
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
        vm.warp(hard - 4 * DAY); // decided late: the review window runs to hard - INTERVAL
        reg.decide(id);
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.NotSustained));
        vm.warp(hard - INTERVAL - 12 hours);
        vm.prank(client);
        reg.requestReview(id, T.REVIEW_FACT, new uint32[](1));
        k = reg.getClock(id);
        assertEq(k.decisionDeadline, hard);
        assertEq(k.evidenceCloseAt, hard - INTERVAL, "the evidence window is shortened, the interval kept");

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

    /// Untruncated rounds are unchanged: a review requested early gets its full evidence window.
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
