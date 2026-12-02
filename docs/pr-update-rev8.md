# Pull request: Update ERC-8471 (revision 8)

*Text for the ethereum/ERCs update pull request of revision 8, opened as [ethereum/ERCs#2264](https://github.com/ethereum/ERCs/pull/2264) and merged by the review bot on 2026-12-02. Branch `update-erc-8471-rev8` of the author's fork, cut from `ethereum/ERCs` master after revision 7 was merged (ethereum/ERCs#2245); it changes `ERCS/erc-8471.md` and two files under `assets/erc-8471/contracts/modules/` (the files of `ercs-pr-package/` that differ from master), and nothing else.*

---

**Title:** Update ERC-8471: whole windows for every review round

**Description:**

Revision 8 of ERC-8471 (Draft), after the sixth round of review on the discussion thread, in reply to [post 28](https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121/28): revision 7 kept a cut review round's resolution interval by shortening its evidence window, which left the length of that window to the party requesting the review. `decide` and `expireDecision` are open to anyone, so a round 1 decided late and a review requested at the end of the review window left the review round no evidence window; it recorded `UNDETERMINED` at once and, under a `NOT_SUSTAINED` burden and `PRESERVE_UNLESS_OVERTURNED`, overturned a sustained round 1 (under `REQUIRE_FRESH_DECISION` a `NO_DECISION` burden ended `NoDecision`).

Specification:

- Section 9.1: `reviewOpenUntil = min(now + reviewWindow, hardDeadline - decisionWindow)`. A review can be requested only while a whole review round still fits before the hard deadline, so a round decided late shortens the review window, never a review round.
- Section 9.3: a review round sets `evidenceCloseAt = now + evidenceWindow` and `decisionDeadline = now + decisionWindow`, which the review window keeps within the hard deadline; the party requesting a review chooses when the round starts, never how long its evidence window or its interval is.
- Sections 3.2 and 8.1 (every round has the policy's whole evidence window as well as its whole resolution interval), a Rationale paragraph, a Security Considerations sentence, and Test Cases (items 9, 17 and 18 adjusted, item 19 added).

Reference implementation: `ADRFDecisionModule` (the review window) and `ADRFResolutionModule` (the clocks of a review round).

No function signature, ERC-165 identifier, vector, schema or worked example changes; the preamble is unchanged. The companion repository's suite grows from 133 to 138 Foundry tests (Foundry 1.5.1 and 1.7.1), and eipw reports no errors.

Discussion: https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121 · Companion repository: https://github.com/garyyang-finchip/ai-dispute-resolution
