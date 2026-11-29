# Sepolia evidence note, revision 7 (reply for the Magicians thread)

*Added to post 23 of topic 30121 (the revision-7 note) after the run of 2026-11-29, rather than posted as a separate reply: the post's closing paragraph, which announced the run, now reports the merge of the update pull request and is followed by this note.*

---

Revision 7 went in as an update pull request and was merged on 29 November: https://github.com/ethereum/ERCs/pull/2245.

**Sepolia evidence, revision 7: the expiry read and the resolution interval on chain, 81 transactions.**

The revision-7 reference implementation has its own evidence run on Sepolia: 81 transactions on 2026-11-29, blocks 12235615 to 12235858, all successful, 173.9 million gas, 0.0082 ETH in fees. Dispute registry `0x8ea90E23F201c0CdB492DF8aeF49eC2BC87D1783` (one address for the whole `IADRFDisputeRegistry`, over six modules), policy registry `0x8eD97d1B5602aa40e725B97124B82dca1c83fa96`, decision module `0x172e64178B352faF402d9EBf19a09815802B6e65`, attestor rule `0xfA6b31c24954Aa0467b4ff381Fe19a637A5CAb67`, escrow `0xc1aBDDC6BDa63B73D5531CE12B49cAac7e00C250`, bridge `0xCc3aC0b06bDD3B691520a5486fc8D58cF34dAFAC` over the same live ERC-8436 registry as before (`0x3bE57E74…`). It is a fourth deployment, not a replacement; revision 6 had no run of its own, so this is also the first run of the expiry read.

The flows of the earlier runs ran unchanged — the double charge (case `0x0f4fdb6d…`) verified and refunded from the held settlement, the delivery-quality claim (case `0x4a050779…`) judged through ERC-8436 issue `0x4cf6182f…` and refunded, the amended-terms and pending-evidence scenarios of revision 5 with their seven refusals — and two things are new:

- **The interval.** The expiry policy puts a 5-minute evidence window inside a 10-minute decision window: a resolution interval of 300 seconds, the smallest `registerPolicy` now accepts. The same policy with 299 seconds is refused with `ADRF_InvalidPolicy("resolution interval too short")`, checked during the run and again afterwards by `eth_call` against the deployed registry, with the calldata the run recorded.
- **The expiry read.** Two evidenced cases under that policy, which nobody resolved: on the first (`0xe5421337…`) two attestors of the 2-of-3 panel formed the quorum inside the evidence window; on the second (`0x2d3ddcfe…`) a single attestation stayed below it. Past the decision deadlines `expireDecision` read the rule once for each. The first recorded the panel's `FALSE` (support `signed | evidenced`, reason `NONE`), Sustained and Final at once since the policy has no review, and the escrow refunded the call; the second recorded `UNDETERMINED` with `METHOD_UNDETERMINED`, Final as `NoDecision`, the settlement still held. The revision-5 decision module would have recorded `TIMEOUT` for both. An expiry of the first case sent with 1,000,000 gas was refused with `ADRF_InsufficientGas(1035873)`, the allowance plus 1/63 of it plus 20,000 (local check). Each expiry cost 1.47 million gas, for reading the rule, deciding and finalizing in one transaction.

Four units are new bytecode since the revision-5 deployment (the policy registry, the decision and resolution modules, the attestor rule) and nine compile to the same bytecode. The decision module, the largest unit at 9,838 bytes, cost 15.42 million gas to create, 92% of the 16,777,216-gas cap and 0.4% above the pre-flight estimate. The rule's running counts move cost to the attestations: the first attestation on a case in a round costs about 98,000 gas more (it creates the count), later ones cost what they did, a resolution about 14,000 less, and registering a panel 0.33 million more for its membership map.

The record — addresses, identifiers, every transaction with block, gas and status, the state read back from the chain, the hashes, references and exclusivity keys recomputed and matched, the nine local checks and the five re-checked by `eth_call` — is `docs/sepolia-evidence-rev7.md` in the repository, with `deployments/sepolia-rev7.json` and `deployments/sepolia-rev7.transactions.json`. All thirteen contracts are verified on Sourcify (runtime and creation bytecode `match`).

Repository: https://github.com/garyyang-finchip/ai-dispute-resolution
