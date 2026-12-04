// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {ADRFBase, T, E} from "./ADRFBase.t.sol";

/// Revision 9: once a deadline has passed nothing more can be added to a round, and the call that decides or closes
/// the case does not choose its record. In revision 8, from one second after the hard deadline, `expireDecision` and
/// `enforceDeadline` were both open on a review round that ended at the hard deadline and closed it differently —
/// Final with closure NONE through the first, Expired with TIMEOUT through the second under REQUIRE_FRESH_DECISION
/// and a NO_DECISION burden — and `decide` and `finalize` differed from `enforceDeadline` in the same way; after the
/// decision deadline `applySilence` and `expireDecision` decided an unanswered optimistic round with different
/// results. Every closure after the hard deadline now records TIMEOUT, `enforceDeadline` decides an Admitted round
/// exactly as `expireDecision` does, and the expiry of an unanswered optimistic round applies the silence rule.
/// Report: https://ethereum-magicians.org/t/30121/30
contract ADRFClosureTest is ADRFBase {
    uint64 constant EVIDENCE = 3 * DAY; // the fixture track: a 3-day evidence window inside a 5-day decision window,
    uint64 constant DECISION = 5 * DAY; // a 2-day review window, one review and a maxTotalDuration of 12 days

    T.ReviewMode constant PRESERVE = T.ReviewMode.PRESERVE_UNLESS_OVERTURNED;
    T.ReviewMode constant FRESH = T.ReviewMode.REQUIRE_FRESH_DECISION;
    T.OnUndetermined constant BURDEN = T.OnUndetermined.NOT_SUSTAINED;
    T.OnUndetermined constant NO_DECISION = T.OnUndetermined.NO_DECISION;

    event RoundDecided(bytes32 indexed caseId, uint32 indexed round, T.SubstantiveResult result, T.Reason reason, bool bySilence, uint64 reviewOpenUntil);

    function setUp() public override {
        super.setUp();
        vm.deal(client, 1_000 ether);
        vm.prank(client);
        escrow.deposit{value: 100 ether}(); // one settlement per case below, and dozens of cases in the sweep
    }

    // ------------------------------------------------------------------ fixtures

    function _attest(bytes32 id, T.Value v, uint256 n) private {
        for (uint256 i = 0; i < n; i++) {
            vm.prank(attestors[i]);
            rule.attest(panelId, id, 0, v);
        }
    }

    /// Binds a fresh policy: the fixture track with the given burden rule (on the formal and the evidenced binding)
    /// and review mode, optimistic or not.
    function _policy(uint256 salt, T.OnUndetermined burden, T.ReviewMode mode, bool optimistic) private {
        T.PolicySpec memory p = servicePolicy(keccak256(abi.encode("adrf.test.closure", salt, burden, mode, optimistic)), 1, bytes32(0), optimistic);
        p.methods[0].onUndetermined = burden;
        p.methods[2].onUndetermined = burden;
        p.track.reviewMode = mode;
        policyId = pol.registerPolicy(p);
        bindingId = escrow.bindTo(bindingInput(policyId, T.AcceptanceMode.PRE_COMMIT));
    }

    /// A claim that the service was not performed (evidenced; Sustained when the panel finds FALSE), on a new call.
    function _performanceCase() private returns (bytes32 id) {
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.startPrank(provider);
        escrow.deliver(callId, V2);
        escrow.settle(callId);
        vm.stopPrank();
        id = fileAs(client, performanceClaim());
    }

    /// A claim that a new call was charged twice (formal; nobody runs the verifier in these tests).
    function _duplicateCase() private returns (bytes32 id) {
        vm.prank(client);
        callId = escrow.openCall(provider, 1 ether, TERMS, V2, 30 * DAY);
        vm.startPrank(provider);
        escrow.deliver(callId, V2);
        escrow.settle(callId);
        escrow.settle(callId);
        vm.stopPrank();
        id = fileAs(client, duplicateClaim());
    }

    /// Post 30's setting: round 1 of a performance claim is resolved by a quorum (the claim holds) and decided at
    /// its deadline, which leaves a review window ending one decision window before the hard deadline; the review
    /// requested at its last instant opens a round that ends exactly at the hard deadline, with its whole windows.
    function _reviewRoundEndingAtTheHardDeadline(uint256 salt, T.OnUndetermined burden, T.ReviewMode mode)
        private returns (bytes32 id, uint64 hard)
    {
        _policy(salt, burden, mode, false);
        id = _performanceCase();
        _attest(id, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        T.CaseClock memory k = reg.getClock(id);
        hard = k.hardDeadline;
        vm.warp(k.decisionDeadline);
        reg.decide(id);
        uint64 until = reg.getClock(id).reviewOpenUntil;
        assertEq(until, hard - DECISION);
        vm.warp(until);
        vm.prank(provider);
        reg.requestReview(id, T.REVIEW_EVIDENCE, new uint32[](1));
        assertEq(reg.getClock(id).decisionDeadline, hard, "the review round ends at the hard deadline");
    }

    // ------------------------------------------------------------------ one record

    /// Everything the registry holds about the case.
    function _state(bytes32 id) private view returns (bytes32 h) {
        T.CaseHeader memory c = reg.getCase(id);
        T.CaseClock memory k = reg.getClock(id);
        h = keccak256(abi.encode(c, k, reg.getRuling(id)));
        for (uint32 r = 1; r <= k.roundCount; r++) h = keccak256(abi.encode(h, reg.getRound(id, r)));
        for (uint32 sq = 0; sq < c.subQuestionCount; sq++) h = keccak256(abi.encode(h, reg.getFinding(id, sq)));
    }

    function _log(Vm.Log[] memory logs) private pure returns (bytes32 h) {
        for (uint256 i = 0; i < logs.length; i++) h = keccak256(abi.encode(h, logs[i].emitter, logs[i].topics, logs[i].data));
    }

    /// Each call alone, from the same state, is accepted and leaves the same record — state, clock, ruling, rounds,
    /// findings and the log it emits; after any one of them every other call is refused and changes nothing, so no
    /// order of the calls gives another record. Then the first call is made for good and the ruling returned.
    function _close(bytes32 id, bytes[] memory calls) private returns (T.Ruling memory) {
        uint256 snap = vm.snapshotState();
        bytes32 record;
        for (uint256 i = 0; i < calls.length; i++) {
            vm.recordLogs();
            vm.prank(rando);
            (bool ok,) = address(reg).call(calls[i]);
            assertTrue(ok, "each call alone is accepted");
            bytes32 d = keccak256(abi.encode(_state(id), _log(vm.getRecordedLogs())));
            if (i == 0) record = d;
            else assertEq(d, record, "the same record whichever call makes it");
            bytes32 kept = _state(id);
            for (uint256 j = 0; j < calls.length; j++) {
                if (j == i) continue;
                vm.prank(rando);
                (bool again,) = address(reg).call(calls[j]);
                assertFalse(again, "every other call is refused after it");
            }
            assertEq(_state(id), kept, "and changes nothing");
            vm.revertToState(snap);
        }
        vm.prank(rando);
        (bool done,) = address(reg).call(calls[0]);
        assertTrue(done);
        return reg.getRuling(id);
    }

    function _calls(bytes32 id, bool decide, bool silence, bool expire, bool finalize, bool enforce)
        private view returns (bytes[] memory calls)
    {
        bytes[5] memory all = [
            abi.encodeCall(reg.decide, (id)), abi.encodeCall(reg.applySilence, (id)), abi.encodeCall(reg.expireDecision, (id)),
            abi.encodeCall(reg.finalize, (id)), abi.encodeCall(reg.enforceDeadline, (id))
        ];
        bool[5] memory pick = [decide, silence, expire, finalize, enforce];
        uint256 n;
        for (uint256 i = 0; i < 5; i++) if (pick[i]) n++;
        calls = new bytes[](n);
        n = 0;
        for (uint256 i = 0; i < 5; i++) if (pick[i]) calls[n++] = all[i];
    }

    /// After the hard deadline: closure TIMEOUT, and Expired exactly when there is nothing to adopt.
    function _assertTimedOut(bytes32 id, T.Ruling memory u) private view {
        assertReason(u.closure, T.Reason.TIMEOUT);
        assertState(id, u.result == T.SubstantiveResult.NoDecision ? T.ProcedureState.Expired : T.ProcedureState.Final);
    }

    // ------------------------------------------------------------------ the pairs of post 30

    /// expireDecision against enforceDeadline: the review round ends exactly at the hard deadline and gathers no
    /// quorum, so from one second after it both calls are open. Revision 8 closed the case Final (closure NONE)
    /// through expireDecision and Expired (TIMEOUT) through enforceDeadline; both now write one record.
    function test_reviewRoundEndingAtTheHardDeadline_oneRecordWhicheverCallCloses() public {
        (bytes32 id, uint64 hard) = _reviewRoundEndingAtTheHardDeadline(1, NO_DECISION, FRESH);
        vm.warp(hard + 1);
        T.Ruling memory u = _close(id, _calls(id, false, false, true, false, true));
        assertState(id, T.ProcedureState.Expired);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.NoDecision));
        assertReason(u.reason, T.Reason.METHOD_UNDETERMINED); // the rule read at expiry: no quorum in round 2
        assertReason(u.closure, T.Reason.TIMEOUT);
        assertEq(u.sourceRound, 2);
        assertEq(u.fallbackRef, STATUS_QUO);

        (id, hard) = _reviewRoundEndingAtTheHardDeadline(2, NO_DECISION, PRESERVE);
        vm.warp(hard + 1);
        u = _close(id, _calls(id, false, false, true, false, true));
        assertState(id, T.ProcedureState.Final);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.TIMEOUT);
        assertEq(u.sourceRound, 1);
        assertTrue(u.adoptedFromEarlierRound);
    }

    /// decide against enforceDeadline (and expireDecision): the review round's finding was recorded — no quorum,
    /// after its evidence window — and nobody decided the round by the hard deadline.
    function test_recordedFindingDecidedAfterTheHardDeadline_oneRecord() public {
        (bytes32 id, uint64 hard) = _reviewRoundEndingAtTheHardDeadline(3, NO_DECISION, FRESH);
        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
        reg.resolveEvidenced(id, 0, "");
        vm.warp(hard + 1);
        T.Ruling memory u = _close(id, _calls(id, true, false, true, false, true));
        assertState(id, T.ProcedureState.Expired);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.NoDecision));
        assertReason(u.closure, T.Reason.TIMEOUT);

        (id, hard) = _reviewRoundEndingAtTheHardDeadline(4, NO_DECISION, PRESERVE);
        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
        reg.resolveEvidenced(id, 0, "");
        vm.warp(hard + 1);
        u = _close(id, _calls(id, true, false, true, false, true));
        assertState(id, T.ProcedureState.Final);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.TIMEOUT);
        assertTrue(u.adoptedFromEarlierRound);
    }

    /// finalize against enforceDeadline: a Provisional case whose review window lapsed and that nobody finalized
    /// by the hard deadline. Revision 8 recorded REVIEW_LAPSED through finalize — Final even with nothing to adopt
    /// — and TIMEOUT through enforceDeadline.
    function test_lapsedReviewWindowClosedAfterTheHardDeadline_oneRecord() public {
        _policy(5, NO_DECISION, PRESERVE, false);
        bytes32 id = _performanceCase();
        _attest(id, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        reg.decide(id);
        assertState(id, T.ProcedureState.Provisional);
        vm.warp(reg.getClock(id).hardDeadline + 1);
        T.Ruling memory u = _close(id, _calls(id, false, false, false, true, true));
        assertState(id, T.ProcedureState.Final);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.closure, T.Reason.TIMEOUT);

        _policy(6, NO_DECISION, FRESH, false);
        id = _performanceCase();
        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
        reg.resolveEvidenced(id, 0, ""); // no quorum: NoDecision, and a review is still possible
        reg.decide(id);
        assertState(id, T.ProcedureState.Provisional);
        vm.warp(reg.getClock(id).hardDeadline + 1);
        u = _close(id, _calls(id, false, false, false, true, true));
        assertState(id, T.ProcedureState.Expired);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.NoDecision));
        assertReason(u.closure, T.Reason.TIMEOUT);
    }

    // ------------------------------------------------------------------ silence

    /// applySilence against expireDecision: an unanswered optimistic round 1 with no decisive finding, after its
    /// decision deadline. Revision 8 adopted the silence rule through applySilence (Sustained, SILENCE) and recorded
    /// the formal question TIMEOUT through expireDecision, whose NOT_SUSTAINED burden then decided NotSustained.
    function test_unansweredRoundAfterTheDecisionDeadline_silenceWhicheverCallDecides() public {
        _policy(7, BURDEN, PRESERVE, true);
        bytes32 id = _duplicateCase();
        T.CaseClock memory k = reg.getClock(id);
        vm.warp(k.decisionDeadline + 1);
        _close(id, _calls(id, false, true, true, false, false));
        assertState(id, T.ProcedureState.Provisional);
        T.RoundRecord memory r = reg.getRound(id, 1);
        assertEq(uint8(r.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(r.reason, T.Reason.SILENCE);
        assertTrue(r.bySilence);
        assertEq(r.supportKinds, 0, "silence proves nothing");
        assertFalse(reg.getFinding(id, 0).resolved, "and records no finding");
        assertEq(reg.getClock(id).reviewOpenUntil, k.hardDeadline - DECISION);
    }

    /// The same round after the hard deadline: applySilence, expireDecision and enforceDeadline all adopt the
    /// silence rule and close the case with TIMEOUT.
    function test_unansweredRoundAfterTheHardDeadline_silenceWhicheverCallCloses() public {
        _policy(8, BURDEN, PRESERVE, true);
        bytes32 id = _duplicateCase();
        vm.warp(reg.getClock(id).hardDeadline + 1);
        T.Ruling memory u = _close(id, _calls(id, false, true, true, false, true));
        assertState(id, T.ProcedureState.Final);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.Sustained));
        assertReason(u.reason, T.Reason.SILENCE);
        assertTrue(u.bySilence);
        assertReason(u.closure, T.Reason.TIMEOUT);
        assertEq(u.allowedEffect, REFUND);
    }

    /// An answered round is the ordinary procedure: silence is refused, and the expiry records the formal question
    /// TIMEOUT and lets the burden rule decide.
    function test_answeredRound_expiryIsTheOrdinaryOne() public {
        _policy(9, BURDEN, PRESERVE, true);
        bytes32 id = _duplicateCase();
        vm.prank(provider);
        reg.answer(id);
        vm.warp(reg.getClock(id).decisionDeadline + 1);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_AlreadyAnswered.selector, id));
        reg.applySilence(id);
        reg.expireDecision(id);
        T.RoundRecord memory r = reg.getRound(id, 1);
        assertEq(uint8(r.result), uint8(T.SubstantiveResult.NotSustained));
        assertReason(r.reason, T.Reason.BURDEN_NOT_MET);
        assertFalse(r.bySilence);
        assertReason(reg.getFinding(id, 0).reason, T.Reason.TIMEOUT);
    }

    // ------------------------------------------------------------------ the boundary and the log

    /// The hard deadline is inclusive, like every window: a round decided at the hard deadline itself closes with
    /// closure NONE — Final, even with nothing to adopt — and enforceDeadline is not open yet; one second later the
    /// same case closes with TIMEOUT, and Expired, whichever call closes it.
    function test_closureAtTheHardDeadlineItself_isNotATimeout() public {
        (bytes32 id, uint64 hard) = _reviewRoundEndingAtTheHardDeadline(10, NO_DECISION, FRESH);
        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
        reg.resolveEvidenced(id, 0, "");
        vm.warp(hard);
        uint256 snap = vm.snapshotState();
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowOpen.selector, "hard deadline"));
        reg.enforceDeadline(id);
        vm.expectRevert(abi.encodeWithSelector(E.ADRF_WindowOpen.selector, "decision"));
        reg.expireDecision(id);
        reg.decide(id);
        assertState(id, T.ProcedureState.Final);
        T.Ruling memory u = reg.getRuling(id);
        assertEq(uint8(u.result), uint8(T.SubstantiveResult.NoDecision));
        assertReason(u.closure, T.Reason.NONE);

        vm.revertToState(snap);
        vm.warp(hard + 1);
        u = _close(id, _calls(id, true, false, true, false, true));
        assertState(id, T.ProcedureState.Expired);
        assertReason(u.closure, T.Reason.TIMEOUT);
    }

    /// RoundDecided carries the end of the review window, or 0 when no review is possible and the round closes the
    /// case: also when the review window gave way to the hard deadline, where revision 8 logged an instant already
    /// past, and through enforceDeadline, which revision 8 closed without logging the round.
    function test_roundThatClosesTheCase_logsNoReviewWindow() public {
        _policy(11, NO_DECISION, PRESERVE, false);
        bytes32 id = _performanceCase();
        _attest(id, T.Value.FALSE, 2);
        reg.resolveEvidenced(id, 0, "");
        T.CaseClock memory k = reg.getClock(id);
        uint256 snap = vm.snapshotState();

        vm.warp(k.decisionDeadline);
        vm.expectEmit(true, true, false, true, address(reg));
        emit RoundDecided(id, 1, T.SubstantiveResult.Sustained, T.Reason.NONE, false, k.hardDeadline - DECISION);
        reg.decide(id);
        assertState(id, T.ProcedureState.Provisional);
        vm.revertToState(snap);

        vm.warp(k.decisionDeadline + EVIDENCE); // no review round fits any more
        vm.expectEmit(true, true, false, true, address(reg));
        emit RoundDecided(id, 1, T.SubstantiveResult.Sustained, T.Reason.NONE, false, 0);
        reg.decide(id);
        assertState(id, T.ProcedureState.Final);
        assertReason(reg.getRuling(id).closure, T.Reason.NONE);
        vm.revertToState(snap);

        vm.warp(k.hardDeadline + 1);
        vm.expectEmit(true, true, false, true, address(reg));
        emit RoundDecided(id, 1, T.SubstantiveResult.Sustained, T.Reason.NONE, false, 0);
        reg.enforceDeadline(id);
        assertReason(reg.getRuling(id).closure, T.Reason.TIMEOUT);
    }

    // ------------------------------------------------------------------ the sweep

    /// Both review modes and both burden rules, with a review round ending at the hard deadline that has no
    /// quorum, a quorum either way that nobody resolved, a finding recorded without a quorum or with one that nobody
    /// decided; and a Provisional case whose round 1 was sustained, not sustained or undetermined. One second after
    /// the hard deadline every open call — decide when the finding exists, expireDecision and enforceDeadline on an
    /// Admitted round, finalize and enforceDeadline on a Provisional case — writes the same record, always with
    /// closure TIMEOUT, Expired exactly when there is nothing to adopt.
    function test_everyCallOpenAfterTheHardDeadline_writesOneRecord() public {
        T.ReviewMode[2] memory modes = [PRESERVE, FRESH];
        T.OnUndetermined[2] memory burdens = [BURDEN, NO_DECISION];
        uint256 n;
        uint256 expired;
        for (uint256 m = 0; m < 2; m++) {
            for (uint256 b = 0; b < 2; b++) {
                for (uint256 s = 0; s < 5; s++) {
                    (bytes32 id, uint64 hard) = _reviewRoundEndingAtTheHardDeadline(100 + n, burdens[b], modes[m]);
                    bool recorded = s >= 3;
                    if (s == 1) _attest(id, T.Value.TRUE, 2);
                    if (s == 2 || s == 4) _attest(id, T.Value.FALSE, 2);
                    if (recorded) {
                        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
                        reg.resolveEvidenced(id, 0, "");
                    }
                    vm.warp(hard + 1);
                    T.Ruling memory u = _close(id, _calls(id, recorded, false, true, false, true));
                    _assertTimedOut(id, u);
                    if (u.result == T.SubstantiveResult.NoDecision) expired++;
                    n++;
                }
                for (uint256 s = 0; s < 3; s++) {
                    _policy(100 + n, burdens[b], modes[m], false);
                    bytes32 id = _performanceCase();
                    if (s < 2) {
                        _attest(id, s == 0 ? T.Value.FALSE : T.Value.TRUE, 2);
                    } else {
                        vm.warp(reg.getClock(id).evidenceCloseAt + 1);
                    }
                    reg.resolveEvidenced(id, 0, "");
                    reg.decide(id);
                    assertState(id, T.ProcedureState.Provisional);
                    vm.warp(reg.getClock(id).hardDeadline + 1);
                    T.Ruling memory u = _close(id, _calls(id, false, false, false, true, true));
                    _assertTimedOut(id, u);
                    if (u.result == T.SubstantiveResult.NoDecision) expired++;
                    n++;
                }
            }
        }
        assertEq(n, 32);
        // No quorum in round 2 under NO_DECISION: Expired under REQUIRE_FRESH_DECISION (two cases), round 1
        // adopted under PRESERVE_UNLESS_OVERTURNED; an undetermined round 1 under NO_DECISION: Expired in both modes.
        assertEq(expired, 4);
    }
}
