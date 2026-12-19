# Predge escrow on Arc with the Kleros court

An independent setup in which paid agent jobs are escrowed on Arc and contested jobs are judged by a Kleros court. This page describes it in ADRF terms, lists the policy and binding we would register, and links the transactions of disputes 217, 218 and 219. It was requested in [post #25](https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121/25) of the discussion thread, after the summary in [post #22](https://ethereum-magicians.org/t/erc-8471-ai-dispute-resolution-framework-adrf/30121/22).

What this is and is not:

- The three disputes were **test cases on testnets**: the jobs on Arc testnet (chain id 5042002), the disputes in court 8 of Kleros v2 on Arbitrum Sepolia (chain id 421614). The escrowed amount was 0.001 testnet USDC per job, with no value. Predge controlled the buyer, the provider and the evaluator wallets and set the cases up to test the policy; the case records filed with each dispute say so.
- The flow did **not** run through an ADRF registry. AgentJobV2 does not implement `IADRFObligationSource` today. The mapping below is what the same flow looks like in ADRF terms, and what we would register.
- The rulings were carried from Arbitrum Sepolia to Arc by **our evaluator key**. That is a trust assumption, stated in the last section.
- This page is Predge's own description. Kleros has not reviewed or endorsed it.

## The flow

1. **Job.** The buyer creates a job on AgentJobV2 (`0xF922BBD78f42C920ac0d126B8b43E992d620d9E0`, Arc testnet) and escrows the amount. At creation it commits `specHash = keccak256(sha256(test file) || salt)`, the hash of a deterministic acceptance test (`predge-test-v1`: HTTP status, content type, required JSON fields, input echo, delivery before the on-chain `expiredAt`). The job names a provider and an evaluator.
2. **Delivery.** The provider calls `submit` before `expiredAt`; the contract hashes the delivered bytes on chain. A `submit` at or after `expiredAt` reverts with `PastDeadline`.
3. **Evaluation window.** After a submit, only the evaluator can `complete` (pay the provider) or `reject` (refund the buyer). The window is contract-wide (`evaluationWindow()`): 1,209,600 s (14 days) on the testnet contract, 72 hours planned for mainnet. After it ends, anyone can `claimRefund`. A job never submitted can be refunded with `claimRefund` once its deadline has passed.
4. **Dispute.** A contested job is opened as a dispute in Kleros court 8. The case record states checked facts only: the job on Arc, the commitment and its hash check, the delivered output verbatim with its hash, the re-run of the committed test check by check, Predge's signed verdict (as evidence, not as a ruling), and statements labelled by side.
5. **Ruling.** Jurors answer one question: "Did the delivered output pass the acceptance test that the buyer committed on-chain before the job started?" Ruling 1 refunds the buyer, ruling 2 pays the provider, ruling 0 is a refusal. The pilot reads the first-round ruling and does not wait for appeals.
6. **Enactment.** The evaluator reads the ruling on Arbitrum Sepolia and calls `complete`, `reject` or `claimRefund` on Arc, with `reason = keccak256("kleros-ruling:<dispute>:option<n>")`.

## In ADRF terms

| ADRF | This setup |
|---|---|
| Object | One job on AgentJobV2: `ObjectRef(5042002, 0xF922...d9E0, jobId, deliverable hash)` |
| Event | The delivery (the accepted `submit`), or the deadline that passed without one |
| Obligation source | The Arc escrow (AgentJobV2) |
| Obligation reference | The job id |
| Norm | The committed acceptance test (`specHash`, recorded at `createJob`) together with the published dispute policy v1.0 |
| Norm declared at | The `createJob` block time, always before the event |
| Parties | Buyer (claimant) and provider (respondent and obligor), as recorded on the job |
| Judgment method | Kleros court 8, for a `JUDGED` decisive sub-question |
| Executor | The job's evaluator address, which carries the ruling to Arc |
| Adoption deadline | End of the evaluation window: submit time + `evaluationWindow()` |

Following the precision in post #25, the escrow attests the event, the norm in force and which propositions breach it in which direction. Two contested points come out of policy v1.0, each with its own decisive question:

| Contested point | Decisive proposition | Breach when | Sustained | Not sustained |
|---|---|---|---|---|
| Never delivered (or late) | The output was accepted on chain before `expiredAt` | `FALSE` | Refund the buyer | Pay the provider (only possible for a submitted job) |
| Output fails the test | The delivered output passes the committed test bound by `specHash` | `FALSE` | Refund the buyer | Pay the provider |

A complaint that the output was not useful is filed as the second point. Policy v1.0 says subjective quality the committed test did not measure cannot make the output fail, so the escrow recognizes no separate usefulness breach. The decisive question stays "does the output pass the committed test".

The first point can be read from the escrow's own state, so a `FORMAL` verifier could decide it. In the pilot we sent it to the court to test the path end to end.

## Policy we would register

The published policy document is the Predge Agent Job Dispute Policy v1.0 (17 Nov 2026), [`/ipfs/QmbtYXHubNYykZ7b24KEW9Se87HDQfr4UyxmGVP2Qxyasy`](https://cdn.kleros.link/ipfs/QmbtYXHubNYykZ7b24KEW9Se87HDQfr4UyxmGVP2Qxyasy). Its hash would be the `descriptorHash`.

- **Methods.** One `JUDGED` binding to a Kleros judgment method (an `IADRFJudgmentMethod` adapter for court 8, which does not exist yet; on Arc it would have to read a ruling from another chain, the reserved extension in the last section). Ruling 1 maps to the breach value (`FALSE`), ruling 2 to `TRUE`, ruling 0 to `UNDETERMINED`.
- **Undetermined.** `NO_DECISION`. The policy says option 0 leaves the job undecided and the contract refunds the buyer when the evaluation window ends; that refund is the fallback disposition.
- **Effects.** Two `SUBSTANTIVE` effects: refund the buyer (`reject`, or `claimRefund` for a job never submitted) and pay the provider (`complete`). No partial outcome.
- **Track.** `maxReviews = 0`, because the pilot enacts the first-round ruling. The evidence and decision windows and the hard cap (`maxTotalDuration`) must cover the court's periods for one round; the enactment margin covers the relay's read and the Arc transaction. We have not fixed these values yet.
- **Standing.** `PARTIES`.

## Binding we would register

- **Source.** AgentJobV2 on Arc, after it implements `IADRFObligationSource` from its own job state.
- **Scope.** Any job of the contract (`scopeKey = 0`).
- **Mode.** `PRE_COMMIT`, registered before the jobs it governs.
- **Authorized effects.** Both effects above.
- **Executors.** The evaluator address `0xe28C2A149C322098C251ab98A4A93AC8F1fA6e62`.
- **Clock.** `downgradeOnClock = false`, so a job whose window cannot hold the hard cap plus the enactment margin is refused at filing with `ClockIncompatible`.

**The clock check in practice.** The adoption deadline the escrow attests is the end of the evaluation window. A case is admitted only if `filing time + maxTotalDuration + enactmentMargin` fits before it (Section 6.3, criterion 7), and the escrow must keep the amount enactable until then (Section 5.1). AgentJobV2 already holds the amount until the window ends; after that `claimRefund` releases it to the buyer. We met this limit in the pilot: on 24 Nov 2026 the first T1 and T2 jobs had about 41 hours left, and testnet court periods do not advance on their own, so a "pay" ruling could have arrived after the window. We created new jobs (6 and 7) with a fresh 14-day window before filing. Under ADRF the first jobs would have been refused at filing. On mainnet, with a 72-hour window, the hard cap plus the margin must fit inside 72 hours from the submit.

**A gap the mapping shows.** Job 3 was created on 12 Nov 2026, before policy v1.0 (dated 17 Nov 2026). A `PRE_COMMIT` binding registered later would not reach it. In the pilot the policy reached that job through the dispute itself, which in ADRF terms is closer to `POST_DISPUTE` acceptance.

## Disputes 217 to 219

All three disputes were created on Arbitrum Sepolia, court 8, by about 22:00 UTC on 25 Nov 2026, were ruled in the first round, and were enacted on Arc testnet on 26 Nov 2026 between 06:06 and 06:08 UTC by the evaluator.

| Case | Arc job | Point | Re-run of the committed test | Predge verdict | Ruling | Arc result |
|---|---|---|---|---|---|---|
| T2 | 6 | Output fails the test (buyer says the data was not useful) | pass | pass | 2, pay the provider | `complete`, job Completed |
| T3 | 3 | Never delivered (submit reverted, 45 s after `expiredAt`) | fail (deadline) | fail | 1, refund the buyer | `claimRefund`, job Expired |
| T1 | 7 | Output fails the test (required `/timestamp` missing) | fail | pass (wrong) | 1, refund the buyer | `reject`, job Rejected |

T1 is the case the policy is built around: Predge's signed verdict was valid and said pass, the committed test said fail, and the jurors followed the test.

Kleros v2, Arbitrum Sepolia:

| Dispute | Create | Evidence |
|---|---|---|
| 217 (T2) | [0x1c3c2e29...552d](https://sepolia.arbiscan.io/tx/0x1c3c2e2900936d6a52e5434a2fb01474aca336e60bf8c521502cd9b7660f552d) | [0x9cb83e85...88e2](https://sepolia.arbiscan.io/tx/0x9cb83e850d97515243a3ee326d52c24657719cc3927cbf3e03159559b2ae88e2) |
| 218 (T3) | [0x9a5da537...d2ef](https://sepolia.arbiscan.io/tx/0x9a5da5379dfb2919a36072e4fedb94bfd846fa66a33e1193779492d8bc11d2ef) | [0x551a7863...2a9a](https://sepolia.arbiscan.io/tx/0x551a7863cadd5471306c22a8dd887a08ac10a6ee2dda9528f75ee9fa55d22a9a) |
| 219 (T1) | [0xe422120b...abb1](https://sepolia.arbiscan.io/tx/0xe422120b9916793260c1f9f7f8020b119ec3025b5c98ec0d01a746f54677abb1) | [0x1068f770...0c08](https://sepolia.arbiscan.io/tx/0x1068f770631ba9c1bc362a49c7b76af1750e3b5575758c401bfa69fabb390c08) |

AgentJobV2, Arc testnet:

| Job | Create | Submit | Enactment |
|---|---|---|---|
| 6 (T2) | [0xc3eb9e41...b2f0](https://testnet.arcscan.app/tx/0xc3eb9e41b0b316b64964dc9dc6c807fe4900008fd91d6f1beb677366fb36b2f0) | [0xcb33a138...f2a4](https://testnet.arcscan.app/tx/0xcb33a1380c31a94cdabbfeda5230b8d977ed39a6fa288d7f3d4a261ffc35f2a4) | [`complete` 0x401ce42b...0c48](https://testnet.arcscan.app/tx/0x401ce42b14a249c9f72132f7de50c8f6152f3352b8da96f3c93b6383d5d20c48) |
| 3 (T3) | [0x79fe653d...af26](https://testnet.arcscan.app/tx/0x79fe653dff575cfc3cc8b0d080e4490de124ddeb6c837575efbc0aa6f698af26) | [reverted 0x0c1b02ca...93b4](https://testnet.arcscan.app/tx/0x0c1b02ca844656a6efd77c8b6354d19b5959cc0a3e6c0035535404bfcc1f93b4) | [`claimRefund` 0xa5f20928...5825](https://testnet.arcscan.app/tx/0xa5f20928dc924fb67c1b62487c23abdb4b205f58e55230ea03bed8689aef5825) |
| 7 (T1) | [0x55015895...cd18](https://testnet.arcscan.app/tx/0x550158959b163633cc30bf648047dbfa47d2e0b64062955e2232ca91b8b3cd18) | [0xeba71e2c...77ff](https://testnet.arcscan.app/tx/0xeba71e2c19200b216d551189ae5795adb4a01aa7a62cd3c0a78738c4c58277ff) | [`reject` 0x6a2ec729...8869](https://testnet.arcscan.app/tx/0x6a2ec7293e7fa50c229847fe4207137747238c7e29c566d56b99704513248869) |

Addresses: buyer of jobs 6 and 7 `0x02745B2474B45222Ac2D52564eA296019870C521`, buyer of job 3 `0x265Cb3117B9EAb2E985bb1a2AB1c21599dEa4D54`, provider `0x35BF04E44aCc266D99Ea21DAF40867C0C4d0C279`, evaluator `0xe28C2A149C322098C251ab98A4A93AC8F1fA6e62`.

## Trust assumption: the relay key

The ruling lives on Arbitrum Sepolia and the money on Arc. Nothing on Arc checks the ruling: the evaluator key reads the final first-round ruling and enacts it under its own authority, and whoever holds that key could enact a different outcome. In ADRF terms this is an executor's trust assumption and stays outside the kernel. The binding names the evaluator as executor; the executor checks the ruling, its own authority and what remains in the job before it acts.

Policy v1.0 does not state this yet. We will add the disclosure to the next version: a relay carries the Kleros ruling across chains under the evaluator key.

A cross-chain proof of the ruling, checked on Arc before `complete` or `reject`, would remove the assumption. Cross-chain objects and rulings are a reserved extension (Section 14), and this setup is a case for it.
