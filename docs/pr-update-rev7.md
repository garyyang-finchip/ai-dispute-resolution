# Pull request: Update ERC-8471 (revision 7)

*Text for the ethereum/ERCs update pull request of revision 7, opened as [ethereum/ERCs#2245](https://github.com/ethereum/ERCs/pull/2245) and merged by the review bot on 2026-11-29. Branch `update-erc-8471-rev7` of the author's fork, cut from `ethereum/ERCs` master after revision 6 was merged (ethereum/ERCs#2221); it changes `ERCS/erc-8471.md` and five files under `assets/erc-8471/contracts/` (the files of `ercs-pr-package/` that differ from master), and nothing else.*

---

**Title:** Update ERC-8471: resolution interval in every round, cold-state expiry read

**Description:**

Revision 7 of ERC-8471 (Draft), after the fifth round of review on the discussion thread, in reply to [post 20](https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121/20): the expiry read of revision 6 fixed the gas an evidence rule receives but not whether its storage is warm, so with a large enough panel the caller could choose between the panel's answer and `TIMEOUT`; and a round could leave a verifier one second, or in a review round cut by the hard deadline no time at all, to record an `UNDETERMINED`.

Specification:

- Section 3.2: a policy's resolution interval, `decisionWindow - evidenceWindow`, must be at least 300 seconds (revision 6 required only `evidenceWindow < decisionWindow`).
- Sections 9.1 and 9.3: every round keeps the policy's whole interval. The review window closes at `hardDeadline - (decisionWindow - evidenceWindow)` at the latest, and a review round cut by the hard deadline sets `evidenceCloseAt = min(now + evidenceWindow, decisionDeadline - (decisionWindow - evidenceWindow))`, shortening its evidence window instead of the interval.
- Section 8.3: the 1,000,000 gas within which a rule should answer the expiry read holds with every account and storage slot cold, and the cost should not grow with the number of statements counted, since a caller can warm state before the read but never cool it.
- Section 8.1, Section 15 (the `TIMEOUT` of a formal question: the pinned inputs were not presented in the interval), a Rationale paragraph, a Security Considerations sentence, Test Cases (items 1 and 17 adjusted, item 18 added) and the Reference Implementation entry of the attestor rule.

Reference implementation: `ADRFPolicyRegistry` (the floor, as `MIN_RESOLUTION_INTERVAL`), `ADRFDecisionModule` (the review window), `ADRFResolutionModule` (the clocks of a review round), `AttestorQuorumRule` (running counts per panel, case, sub-question and round, and a membership map: a cold evaluation reads a constant number of slots, about 32,000 gas for 301 attestors as for 3), and the comment of `IADRFEvidenceRule`.

No function signature, ERC-165 identifier, vector, schema or worked example changes; the preamble is unchanged. The companion repository's suite grows from 125 to 133 Foundry tests (Foundry 1.5.1 and 1.7.1), and eipw reports no errors.

Discussion: https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121 · Companion repository: https://github.com/garyyang-finchip/ai-dispute-resolution
