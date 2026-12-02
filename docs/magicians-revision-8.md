# Revision 8 note (reply for the Magicians thread)

*Reply to post 28 of topic 30121 (Zealynx: the interval of revision 7 holds, but the squeeze moved to a review round's evidence window — a round decided late and a review requested at the end of the review window leave the new round as much evidence time as the requester allows, none once the lateness reaches the evidence window, and the empty round's `UNDETERMINED` can overturn round 1). Plain text for the forum; the links are the update pull request and the companion repository. Posted as post 29 on 2026-12-02.*

---

**Revision 8: a review round always has its whole windows (post 28).**

@Zealynx It reproduces as described, and the counts in 9ccd416 are as you read them. On the fixture track (a 3-day evidence window inside a 5-day decision window, a 2-day review window, one review and a `maxTotalDuration` of 12 days, the shortest `registerPolicy` accepts for it), round 1 resolved by a quorum and decided three days after its deadline still left a two-day review window; a review requested at its last second got `evidenceCloseAt` equal to its own timestamp, an attestation one second later was refused, the resolution recorded `UNDETERMINED`, and under a `NOT_SUSTAINED` burden `PRESERVE_UNLESS_OVERTURNED` adopted round 2's `NotSustained` (`BURDEN_NOT_MET`) over a `Sustained` round 1. Under `REQUIRE_FRESH_DECISION` a `NO_DECISION` burden ended `NoDecision`.

Revision 8 takes your first remedy, with the floor at the whole round: `reviewOpenUntil = min(now + reviewWindow, hardDeadline - decisionWindow)`, so a review is accepted only while a whole review round still fits before the hard deadline, and a review round always gets `evidenceCloseAt = now + evidenceWindow` and `decisionDeadline = now + decisionWindow`. The party requesting a review chooses when the round starts, never how long its windows are; lateness comes out of the review window only. On the same track, a round decided a day late leaves a review window a day shorter, and a review at its last second still has three days of evidence and a two-day interval; a round decided an evidence window late, your x, is Final at once. Whoever delays the decision spends its own review time, and the party that wants a review keeps the whole window by deciding in time, as anyone may.

The fallback for a cut round would have left the window's length with the requester: a few seconds of evidence still decide who can attest in time, namely those who know when the request comes, and the burden rule would need a mode-dependent exception. With no cut rounds there is nothing to fall back from, and a review round that gathers nothing in its whole window follows the policy's burden rule like any other round.

Sections 3.2, 8.1, 9.1 and 9.3, the Rationale and Security Considerations change, with test cases 9, 17 and 18 adjusted and 19 added. Function signatures and ERC-165 identifiers do not change; two deployable units do (the decision and resolution modules, both a little smaller). The suite grows from 133 to 138 tests: `test/ADRFReviewWindow.t.sol` has your case with x of one day and of the whole evidence window, a sweep of lateness and request instants (ten review rounds, each with its whole windows and ending by the hard deadline), the `REQUIRE_FRESH_DECISION` case and two reviews under the shortest `maxTotalDuration`; the tests that relied on cut rounds now assert the whole windows. The revision-7 clamp, no clamp, and the revision-7 modules each fail eight or nine of them.

A pull request with the scratch file is welcome next to `ADRFPanelScale.t.sol`: warming through a contract under `--isolate` checks what `vm.cool` only emulates.

Revision 8 goes in as an update pull request: https://github.com/ethereum/ERCs/pull/2264.

Repository: https://github.com/garyyang-finchip/ai-dispute-resolution
