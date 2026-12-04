# Pull request: Update ERC-8471 (revision 9)

*Text for the ethereum/ERCs update pull request of revision 9, opened as [ethereum/ERCs#2302](https://github.com/ethereum/ERCs/pull/2302) and merged by the review bot on 2026-12-04. Branch `update-erc-8471-rev9` of the author's fork, cut from `ethereum/ERCs` master after revision 8 was merged (ethereum/ERCs#2264); it changes `ERCS/erc-8471.md` and one file under `assets/erc-8471/contracts/modules/` (the files of `ercs-pr-package/` that differ from master), and nothing else.*

---

**Title:** Update ERC-8471: one record whichever call closes

**Description:**

Revision 9 of ERC-8471 (Draft), after the seventh round of review on the discussion thread, in reply to [post 30](https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121/30): once the hard deadline had passed, several calls open to anyone could close the same case, and revision 8 let them write different records. A review round that ended at the hard deadline with no quorum closed `Final` with closure `NONE` through `expireDecision` and, under `REQUIRE_FRESH_DECISION` and a `NO_DECISION` burden, `Expired` with `TIMEOUT` through `enforceDeadline`; `decide` and `finalize` differed from `enforceDeadline` in the same way; and after the decision deadline `applySilence` and `expireDecision` decided an unanswered optimistic round with different results.

Specification:

- Section 9.4: every closure after `hardDeadline` records closure `TIMEOUT`, whichever call makes it, and a case that closes after its hard deadline with the adopted result `NoDecision` is `Expired`; `enforceDeadline` decides an `Admitted` round exactly as `expireDecision` does, with the same records and log.
- Sections 8.6 and 9.1: the expiry of an unanswered optimistic round without a decisive finding applies the silence rule, as `applySilence` does, recording no finding and reading no rule; `RoundDecided` carries 0 when the round closes the case.
- Section 7 (the state table), a Rationale paragraph, Security Considerations, and Test Cases (items 11 and 17 adjusted, item 20 added).

Reference implementation: `ADRFDecisionModule`.

No function signature, event, ERC-165 identifier, vector, schema or worked example changes; the preamble is unchanged. The companion repository's suite grows from 138 to 147 Foundry tests (Foundry 1.5.1 and 1.7.1), and eipw reports no errors.

Discussion: https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121 · Companion repository: https://github.com/garyyang-finchip/ai-dispute-resolution
