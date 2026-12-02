// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFBase, T, E} from "./ADRFBase.t.sol";

/// Revision 8: the party that requests a review chooses when the review round starts, never how long its windows
/// are. In revision 7 a round decided late left a review window that reached into the time a review round needed,
/// and a review requested at its end got what was left of the evidence window — nothing, once the decision was an
/// evidence window late — so the round recorded UNDETERMINED at once and, under a NOT_SUSTAINED burden and
/// PRESERVE_UNLESS_OVERTURNED, overturned a Sustained round 1 (under REQUIRE_FRESH_DECISION a NO_DECISION burden
/// ended NoDecision). Now the review window closes while a whole review round still fits before the hard deadline,
/// and lateness comes out of the review window only. Report: https://ethereum-magicians.org/t/30121/28
contract ADRFReviewWindowTest is ADRFBase {
    uint64 constant EVIDENCE = 3 * DAY; // the fixture track: a 3-day evidence window inside a 5-day decision window,
    uint64 constant DECISION = 5 * DAY; // a 2-day review window, one review and the shortest maxTotalDuration that
    uint64 constant INTERVAL = 2 * DAY; // registerPolicy accepts for it (12 days)
    uint64 constant REVIEW = 2 * DAY;

    function _attest(bytes32 id, uint32 sq, T.Value v, uint256 n) private {
        for (uint256 i = 0; i < n; i++) {
            vm.prank(attestors[i]);
            rule.attest(panelId, id, sq, v);
        }
    }

    function _policy(bytes32 family, T.OnUndetermined burden, T.ReviewMode mode) private view returns (T.PolicySpec memory p) {
        p = servicePolicy(family, 1, bytes32(0), false);
        p.methods[2].onUndetermined = burden;
        p.track.reviewMode = mode;
    }

    /// A performance claim under `p` whose round 1 is resolved by a quorum (the service was not performed, so the
    /// claim holds) and not yet decided: whoever decides it chooses when.
    function _resolvedCase(T.PolicySpec memory p) private returns (bytes32 id) {
        policyId = pol.registerPolicy(p);
        bindingId = escrow.bindTo(bindingInput(policyId, T.AcceptanceMode.PRE_COMMIT));
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.startPrank(provider);
        escrow.deliver(callId, V2);
        escrow.settle(callId);
        vm.stopPrank();
        id = fileAs(client, performanceClaim());
        _attest(id, 0, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
    }

    /// Post 28 with x = one day: the respondent decides round 1 a day late and requests the review at the last
    /// instant of the window. The day comes out of the review window; the review round keeps its whole evidence
    /// window and interval, nothing can be recorded UNDETERMINED while that window is open, and the panel's answer
    /// in round 2 keeps the claim Sustained.
    function test_lateDecisionAndLastInstantReview_cannotFlipRound1() public {
        bytes32 id = _resolvedCase(_policy(keccak256("review window: burden"), T.OnUndetermined.NOT_SUSTAINED, T.ReviewMode.PRESERVE_UNLESS_OVERTURNED));
        T.CaseClock memory k = reg.getClock(id);
        uint64 hard = k.hardDeadline;
        vm.warp(k.decisionDeadline + DAY);
        vm.prank(provider);
        reg.decide(id);
        assertEq(uint8(reg.getRound(id, 1).result), uint8(T.SubstantiveResult.Sustained));
        uint64 t = reg.getClock(id).reviewOpenUntil;
        assertEq(t, hard - DECISION, "the late day came out of the review window");

        vm.warp(t);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        k = reg.getClock(id);
        assertEq(k.evidenceCloseAt - t, EVIDENCE, "the whole evidence window");
        assertEq(k.decisionDeadline - k.evidenceCloseAt, INTERVAL, "the whole interval");
        assertEq(k.decisionDeadline, hard, "and the round fits before the hard deadline");

        vm.warp(t + 1);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowOpen.selector, "evidence"));
        reg.resolveEvidenced(id, 0, ""); // revision 7 recorded UNDETERMINED here and the burden flipped round 1

        vm.warp(t + DAY);
        _attest(id, 0, T.Value.FALSE, 2); // the panel answers again in round 2
        reg.resolveEvidenced(id, 0, "");
        reg.decide(id);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertEq(u.sourceRound, 2);
    }

    /// Post 28's own case, x = the whole evidence window: a round decided that late leaves no review round that
    /// fits, so the case is Final at once and there is nothing to squeeze; the party that waited loses its review.
    function test_decidedAsLateAsTheEvidenceWindow_leavesNoReviewToSqueeze() public {
        bytes32 id = _resolvedCase(_policy(keccak256("review window: x"), T.OnUndetermined.NOT_SUSTAINED, T.ReviewMode.PRESERVE_UNLESS_OVERTURNED));
        vm.warp(reg.getClock(id).decisionDeadline + EVIDENCE);
        vm.prank(provider);
        reg.decide(id);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.NONE);
        assertEq(u.sourceRound, 1);
        vm.prank(provider);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WrongState.selector, id, uint8(T.ProcedureState.Final)));
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
    }

    /// Whatever the lateness of the decision and wherever in the window the review is requested, the review round
    /// has the whole evidence window and the whole decision window, and ends by the hard deadline; a decision
    /// late by the review window or more leaves no review.
    function test_noTimingChoiceShortensAReviewRound() public {
        bytes32 id = _resolvedCase(_policy(keccak256("review window: sweep"), T.OnUndetermined.NOT_SUSTAINED, T.ReviewMode.PRESERVE_UNLESS_OVERTURNED));
        T.CaseClock memory k0 = reg.getClock(id);
        uint64[7] memory late = [uint64(0), 1, 1 hours, DAY, REVIEW - 1, REVIEW, EVIDENCE];
        uint256 reviews;
        for (uint256 i = 0; i < late.length; i++) {
            uint256 snap = vm.snapshotState();
            vm.warp(k0.decisionDeadline + late[i]);
            reg.decide(id);
            T.CaseClock memory k = reg.getClock(id);
            if (late[i] < REVIEW) {
                assertState(id, T.ProcedureState.Provisional);
                assertEq(k.reviewOpenUntil, k0.hardDeadline - DECISION);
                for (uint256 j = 0; j < 2; j++) {
                    uint256 inner = vm.snapshotState();
                    uint64 t = j == 0 ? uint64(block.timestamp) : k.reviewOpenUntil; // first or last instant
                    vm.warp(t);
                    vm.prank(provider);
                    reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
                    T.CaseClock memory r = reg.getClock(id);
                    assertEq(r.evidenceCloseAt - t, EVIDENCE, "evidence window");
                    assertEq(r.decisionDeadline - t, DECISION, "decision window");
                    assertLe(r.decisionDeadline, k0.hardDeadline, "within the hard deadline");
                    reviews++;
                    vm.revertToState(inner);
                }
            } else {
                assertState(id, T.ProcedureState.Final);
            }
            vm.revertToState(snap);
        }
        assertEq(reviews, 10);
    }

    /// Post 28's second case: REQUIRE_FRESH_DECISION with a NO_DECISION burden. The review requested at the last
    /// instant gets its whole windows, and a quorum formed at the last instant of its evidence window decides it.
    function test_requireFreshDecision_lastInstantReview_keepsTheWholeWindows() public {
        bytes32 id = _resolvedCase(_policy(keccak256("review window: fresh"), T.OnUndetermined.NO_DECISION, T.ReviewMode.REQUIRE_FRESH_DECISION));
        vm.warp(reg.getClock(id).decisionDeadline + DAY);
        vm.prank(provider);
        reg.decide(id);
        uint64 t = reg.getClock(id).reviewOpenUntil;
        vm.warp(t);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        T.CaseClock memory k = reg.getClock(id);
        assertEq(k.evidenceCloseAt, t + EVIDENCE);
        vm.warp(t + 1);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowOpen.selector, "evidence"));
        reg.resolveEvidenced(id, 0, "");
        vm.warp(k.evidenceCloseAt);
        _attest(id, 0, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        reg.decide(id);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertEq(u.sourceRound, 2);
        assertFalse(u.adoptedFromEarlierRound);
    }

    /// Two reviews under the shortest maxTotalDuration registerPolicy accepts for them (5 + 2 x (2 + 5) days): each
    /// review round has its whole windows, and the last one ends exactly at the hard deadline.
    function test_twoReviews_eachReviewRoundFitsWhole() public {
        T.PolicySpec memory p = _policy(keccak256("review window: two reviews"), T.OnUndetermined.NOT_SUSTAINED, T.ReviewMode.PRESERVE_UNLESS_OVERTURNED);
        p.track.maxReviews = 2;
        p.track.maxTotalDuration = DECISION + 2 * (REVIEW + DECISION);
        bytes32 id = _resolvedCase(p);
        T.CaseClock memory k = reg.getClock(id);
        uint64 hard = k.hardDeadline;

        vm.warp(k.decisionDeadline + DAY); // round 1 a day late: the hard deadline is far, the window is whole
        reg.decide(id);
        uint64 t1 = reg.getClock(id).reviewOpenUntil;
        assertEq(t1, k.decisionDeadline + DAY + REVIEW);
        vm.warp(t1);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        k = reg.getClock(id);
        assertEq(k.evidenceCloseAt, t1 + EVIDENCE);
        assertEq(k.decisionDeadline, t1 + DECISION);

        _attest(id, 0, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        vm.warp(k.decisionDeadline); // round 2 decided at its deadline
        reg.decide(id);
        uint64 t2 = reg.getClock(id).reviewOpenUntil;
        assertEq(t2, hard - DECISION, "the second review window gives way to a whole round");
        vm.warp(t2);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        k = reg.getClock(id);
        assertEq(k.evidenceCloseAt, t2 + EVIDENCE);
        assertEq(k.decisionDeadline, hard, "the third round ends exactly at the hard deadline");

        _attest(id, 0, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        reg.decide(id);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertEq(u.sourceRound, 3);
    }
}
