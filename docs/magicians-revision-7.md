# Revision 7 note (reply for the Magicians thread)

*Reply to post 20 of topic 30121 (Zealynx: with a large panel the expiry read of revision 6 records `TIMEOUT` on cold storage and the panel's answer once a caller has warmed it, and a round can leave a verifier one second, or in a review round cut by the hard deadline no time at all, to record an `UNDETERMINED`). Plain text for the forum; the links are the update pull request and the companion repository. After the fourth Sepolia run, which carries revision 7, its evidence note is added to the end of this post.*

---

**Revision 7: an expiry read that warm state cannot change, and a resolution interval every round keeps (post 20).**

@Zealynx Both points reproduce, and both are fixed. With 301 attestors the revision-6 `AttestorQuorumRule` spent 1,508,918 gas on a cold evaluation, past the 1,000,000 allowance, so a cold expiry recorded `UNDETERMINED(TIMEOUT)` while the same expiry after a `tallyOf` recorded the panel's `FALSE`: the allowance fixed how much gas the rule gets, not how warm its storage is. `test/ADRFPanelScale.t.sol` now reproduces the case with `vm.cool` on every account the expiry touches; your scratch file would be welcome as a regression next to it.

1. **Panel size.** The rule keeps yes and no counts per panel, case, sub-question and round, updated in `attest`, and membership in a map, so `evaluate` reads a constant number of slots: about 32,000 gas cold, for 301 attestors as for 3, and no panel cap is needed. Section 8.3 now says the 1,000,000 SHOULD holds with every account and storage slot cold and that the cost should not grow with what a rule counts; Security Considerations gives the reason: a caller can warm state in the same transaction but never cool it, so a rule that fits only when warm hands the caller the choice.
2. **The interval.** `registerPolicy` requires `decisionWindow - evidenceWindow >= 300` seconds, and every round keeps the policy's whole interval: the review window closes once a review round would no longer fit its interval before the hard deadline, and a review round cut by the hard deadline shortens its evidence window instead (Sections 3.2, 9.1 and 9.3). A verifier's `UNDETERMINED` therefore always has the interval to be recorded in, and Section 15's `TIMEOUT` for a formal question now reads: nobody presented the pinned inputs in the interval. The price is a shorter review window, or none, close to the hard deadline.

Function signatures and ERC-165 identifiers do not change; four deployable units do (the policy registry, the decision and resolution modules, the attestor rule). The suite grows from 125 to 133 tests: the 301-attestor case cold and warm, the evaluation cost at both panel sizes, counts per sub-question and round, the panel rules, the review window near the hard deadline, a round decided too late for a review, a verifier's `UNDETERMINED` recorded in a truncated review round, and a review away from the hard deadline keeping its windows. Each of the four changes was reverted in turn, and each reversal fails the new tests.

Revision 7 goes in as an update pull request: https://github.com/ethereum/ERCs/pull/NNNN. The fourth Sepolia run carries revision 7, with both expiry cases of revision 6 on chain; its evidence note will be added to this post.

Repository: https://github.com/garyyang-finchip/ai-dispute-resolution
