# Test record (v0.9)

Toolchain: Foundry 1.5.1-stable and 1.7.1 (forge, anvil, cast), solc 0.8.30, via-IR, optimizer runs 200, EVM cancun; the suite below is the 1.5.1 run, and the same 147 tests pass under 1.7.1 with no command-line flag; the two tests of `test/ADRFPanelScaleIsolated.t.sol`, contributed on the thread, skip in a default run, and `forge test --isolate` runs all 149, passing under both versions. The vendored ERC-8436 reference registry (`test/vendor/acdf`) is a test fixture compiled with the same settings; it exceeds EIP-170 by 438 bytes under these settings (its own repository compiles it with optimizer runs 1). The test contracts embed the creation code of every contract they deploy (about 150 KB each) and Foundry 1.7 holds test and script contracts to the local code size limit and the initcode limit derived from it, so `foundry.toml` sets that limit to 262,144 bytes (revision 5; before it, `forge test` under 1.7 failed in every `setUp` with "create initcode size limit" unless `--code-size-limit` was passed, as the contributor of the amended-terms tests reported). Nothing deployed to a network depends on it. Every ADRF contract is under 10,000 bytes of runtime code (`forge build --sizes`; the largest are the worked-example escrow at 9,163, the decision module at 9,118 and the filing module at 9,033), which keeps each deployable unit within the 16,777,216-gas per-transaction cap of Sepolia's current schedule: the revision-7 run measured between 1,567 and 1,777 gas per deployed byte (the decision module, then 9,838 bytes, cost 15,419,955 gas, 92% of the cap, and the filing module 14,176,976), which puts the revision-9 decision module at about 14.29 million; the pre-flight of the run reads the live figure before anything is sent. Revision 9 changes the bytecode of one deployable unit — `ADRFDecisionModule` (every closure after the hard deadline records `TIMEOUT`, `enforceDeadline` decides an `Admitted` round as `expireDecision` does, the expiry of an unanswered optimistic round applies the silence rule, and a round that closes the case logs `reviewOpenUntil` 0; 672 bytes smaller, its expiry and its hard deadline now sharing one path) — and leaves the other twelve identical to revision 8. Revision 8 changed the bytecode of two deployable units — `ADRFDecisionModule` (the review window closes while a whole review round still fits before the hard deadline) and `ADRFResolutionModule` (a review round has the policy's whole evidence window and decision window) — and left the other eleven identical to revision 7. Revision 7 changed the bytecode of four deployable units — `ADRFPolicyRegistry` (the 300-second floor on the resolution interval), `ADRFDecisionModule` (the review window closes while a review round still fits its interval), `ADRFResolutionModule` (a review round cut by the hard deadline keeps its interval) and `AttestorQuorumRule` (running counts and a membership map) — and left the other nine identical to revision 6. Revision 6 changed the bytecode of three deployable units — `ADRFPolicyRegistry` (an evidence window must be shorter than the decision window), `ADRFResolutionModule` (the check after a call to an evidence rule) and `ADRFDecisionModule` (the expiry read) — and left the other ten identical to revision 5. Revision 5 had changed five — `ADRFBindingModule` (the revocation instant), `ADRFFilingModule` (the binding in force at the event), `ADRFResolutionModule` (the pending rule), `AttestorQuorumRule` (registry-bound, strict majority, per-round tallies inside the window, rounds closed at quorum) and `ADRFServiceEscrow` (enactment under any of its bindings) — and left the other eight identical to revision 4.

## Sizes

| contract | runtime bytes |
|---|---|
| ADRFDisputeRegistry (router over the six modules) | 2,043 |
| ADRFBindingModule | 5,943 |
| ADRFFilingModule | 9,033 |
| ADRFResolutionModule | 7,251 |
| ADRFDecisionModule | 9,118 |
| ADRFRecordModule | 3,895 |
| ADRFOutcomeModule | 5,830 |
| ADRFPolicyRegistry | 8,636 |
| ADRFACDFBridge | 4,782 |
| ADRFServiceEscrow | 9,163 |
| AttestorQuorumRule | 4,080 |
| DuplicateSettlementVerifier | 903 |
| DeclaredVersionVerifier | 900 |

## Suite (147 tests passing, 2 skipped outside --isolate)

Ran 9 tests for test/ADRFOptimisticAndPolicy.t.sol:ADRFOptimisticAndPolicyTest
[PASS] test_interfaceIds() (gas: 20498)
[PASS] test_nonOptimisticCase_hasNoAnswerWindow() (gas: 855252)
[PASS] test_optimistic_answerContinuesTheOrdinaryProcedure() (gas: 1068041)
[PASS] test_optimistic_meritsBeforeSilence() (gas: 1038683)
[PASS] test_optimistic_silenceAdoptsTheSilenceRule() (gas: 1297147)
[PASS] test_policy_familiesAndVersions() (gas: 892909)
[PASS] test_policy_idIsTheHashOfTheSpec() (gas: 64838)
[PASS] test_policy_lookups() (gas: 115132)
[PASS] test_policy_validation() (gas: 1418978)
Suite result: ok. 9 passed; 0 failed; 0 skipped; finished in 12.94ms (4.81ms CPU time)

Ran 22 tests for test/ADRFAdmission.t.sol:ADRFAdmissionTest
[PASS] test_advisory_fullProcedureNoDisposal() (gas: 1822659)
[PASS] test_advisory_stillNeedsIdentifiableElements() (gas: 116798)
[PASS] test_binding_doesNotReachBack_andValidUntilEndsItsPeriod() (gas: 3645299)
[PASS] test_binding_requiresSourceInterfaceAndDeclaredEffects() (gas: 369966)
[PASS] test_binding_revocationEndsItForLaterEventsOnly() (gas: 1705184)
[PASS] test_binding_scopeKeyRestrictsTheObject() (gas: 1047941)
[PASS] test_clock_downgradeToAdvisoryWhenPreAllowed() (gas: 1742088)
[PASS] test_clock_incompatibleWindowIsRefused() (gas: 127661)
[PASS] test_criteria_accountableRespondent() (gas: 929214)
[PASS] test_criteria_decidable() (gas: 522437)
[PASS] test_criteria_filingWindow() (gas: 101739)
[PASS] test_criteria_identifiableEvent() (gas: 151199)
[PASS] test_criteria_normMustBeRecognisedAndPreDeclared() (gas: 295617)
[PASS] test_effects_mustBeAuthorizedAndSubstantive() (gas: 183733)
[PASS] test_exclusivity_oneActiveBindingCasePerContestedPoint() (gas: 3901418)
[PASS] test_postDispute_acceptanceAdmits() (gas: 1819088)
[PASS] test_postDispute_bindingNeedsAnAcceptanceWindow() (gas: 770336)
[PASS] test_postDispute_withdrawAndLapse() (gas: 2471363)
[PASS] test_shape_rules() (gas: 1132115)
[PASS] test_standing_openChallengeRequiresPolicyStanding() (gas: 60547)
[PASS] test_standing_openChallengeWhenPolicyAllows() (gas: 2434626)
[PASS] test_standing_partiesAndBeneficiaries() (gas: 931971)
Suite result: ok. 22 passed; 0 failed; 0 skipped; finished in 15.93ms (8.06ms CPU time)

Ran 4 tests for test/ADRFPanelScale.t.sol:ADRFPanelScaleTest
[PASS] test_countsAreKeptPerSubQuestionAndRound() (gas: 1394109)
[PASS] test_evaluationCostDoesNotGrowWithThePanel() (gas: 9958857)
[PASS] test_largePanel_expiryRecordsTheSameAnswerColdOrWarm() (gas: 9550377)
[PASS] test_panelRules_holdForTheMembershipMap() (gas: 962424)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 35.68ms (18.86ms CPU time)

Ran 2 tests for test/ADRFPanelScaleIsolated.t.sol:ADRFPanelScaleIsolatedTest
[SKIP] test_isolated_coldExpiryRecordsThePanelAnswer() (gas: 0)
[SKIP] test_isolated_warmedExpiryRecordsThePanelAnswer() (gas: 0)
Suite result: ok. 0 passed; 0 failed; 2 skipped; finished in 46.65ms (30.25ms CPU time)

Ran 7 tests for test/ADRFPendingEvidence.t.sol:ADRFPendingEvidenceTest
[PASS] test_evidenceCloseIsInclusiveAndUndeterminedResolvesAfterIt() (gas: 2536081)
[PASS] test_evidenceWindowMustLeaveTheResolutionInterval() (gas: 2628294)
[PASS] test_pendingCannotFinalizeNoDecisionBeforeQuorum() (gas: 2651443)
[PASS] test_pendingCannotFinalizeNotSustainedBeforeQuorum() (gas: 2611973)
[PASS] test_quorumAtExactEvidenceCloseCanStillResolve() (gas: 2339808)
[PASS] test_reviewUsesItsFreshEvidenceWindowBeforeAdoptingEarlierRound() (gas: 1706533)
[PASS] test_zeroEvidenceWindowStillClosesAfterAdmissionTimestamp() (gas: 2347717)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 10.08ms (7.72ms CPU time)

Ran 4 tests for test/ADRFProcedureInForce.t.sol:ADRFProcedureInForceTest
[PASS] test_amendedFilingWindow_doesNotExtendAnEarlierDelivery() (gas: 144194)
[PASS] test_earlierDelivery_runsUnderTheProcedureInForceAtIt() (gas: 936246)
[PASS] test_laterDelivery_runsUnderTheAmendedProcedureAndTerms() (gas: 1178786)
[PASS] test_revokedBinding_stillGovernsAndEnactsTheEarlierCharge() (gas: 1326617)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 4.03ms (1.45ms CPU time)

Ran 9 tests for test/ADRFRecognition.t.sol:ADRFRecognitionTest
[PASS] test_deliveryClaim_refundsTheHeldCharge() (gas: 1456245)
[PASS] test_eachSettlementBeyondTheFirst_isItsOwnCase() (gas: 3345879)
[PASS] test_exclusivity_isOnTheDecisiveProposition_notTheWording() (gas: 1515958)
[PASS] test_invertedDirection_isRefused() (gas: 98644)
[PASS] test_lateExecutor_reportsFailed() (gas: 1331082)
[PASS] test_recognitionIsTheSourcesStatement() (gas: 1826523)
[PASS] test_settlementsAreHeld_untilTheAttestedDeadline() (gas: 1385568)
[PASS] test_triviallyTrueDecisiveQuestion_isRefused() (gas: 912261)
[PASS] test_unrecognisedProposition_andWrongKind_areRefused() (gas: 1157282)
Suite result: ok. 9 passed; 0 failed; 0 skipped; finished in 6.96ms (4.32ms CPU time)

Ran 4 tests for test/ADRFResolutionInterval.t.sol:ADRFResolutionIntervalTest
[PASS] test_reviewAtTheLastInstant_givesAVerifierItsWholeWindows() (gas: 2484980)
[PASS] test_reviewRoundAwayFromTheHardDeadline_keepsItsFullEvidenceWindow() (gas: 1093887)
[PASS] test_reviewWindowClosesWhileAWholeReviewRoundStillFits() (gas: 1359950)
[PASS] test_roundDecidedTooLateForAReviewRound_closesAtOnce() (gas: 1327653)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 4.58ms (2.33ms CPU time)

Ran 10 tests for test/ADRFReview.t.sol:ADRFReviewTest
[PASS] test_dependencyTable_gatesResolutionAndPropagatesPremises() (gas: 1462973)
[PASS] test_dependencyTable_provenanceIsAUnionThatConfersNothing() (gas: 1864117)
[PASS] test_evidenced_quorumAndAttestorGuards() (gas: 1127212)
[PASS] test_reviewWindowLapse_adoptsProvisionalDecision_closureReviewLapsed() (gas: 1344600)
[PASS] test_review_decisionWindowLapses_adoptsEarlierDecision() (gas: 1436415)
[PASS] test_review_guards() (gas: 1213510)
[PASS] test_review_hardDeadline_adoptsEarlierDecision_withTimeoutClosure() (gas: 1438237)
[PASS] test_review_requireFreshDecision_vacatesTheEarlierDecision() (gas: 4322011)
[PASS] test_review_targetMustReachTheDecisive() (gas: 1292505)
[PASS] test_review_undeterminedRound_preservesTheEarlierDecision() (gas: 1608912)
Suite result: ok. 10 passed; 0 failed; 0 skipped; finished in 8.54ms (6.26ms CPU time)

Ran 9 tests for test/ADRFClosure.t.sol:ADRFClosureTest
[PASS] test_answeredRound_expiryIsTheOrdinaryOne() (gas: 2136780)
[PASS] test_closureAtTheHardDeadlineItself_isNotATimeout() (gas: 3920515)
[PASS] test_everyCallOpenAfterTheHardDeadline_writesOneRecord() (gas: 117905260)
[PASS] test_lapsedReviewWindowClosedAfterTheHardDeadline_oneRecord() (gas: 5931375)
[PASS] test_recordedFindingDecidedAfterTheHardDeadline_oneRecord() (gas: 7302483)
[PASS] test_reviewRoundEndingAtTheHardDeadline_oneRecordWhicheverCallCloses() (gas: 6872894)
[PASS] test_roundThatClosesTheCase_logsNoReviewWindow() (gas: 2732213)
[PASS] test_unansweredRoundAfterTheDecisionDeadline_silenceWhicheverCallDecides() (gas: 2573767)
[PASS] test_unansweredRoundAfterTheHardDeadline_silenceWhicheverCallCloses() (gas: 3325075)
Suite result: ok. 9 passed; 0 failed; 0 skipped; finished in 121.09ms (118.48ms CPU time)

Ran 5 tests for test/ADRFReviewWindow.t.sol:ADRFReviewWindowTest
[PASS] test_decidedAsLateAsTheEvidenceWindow_leavesNoReviewToSqueeze() (gas: 2377843)
[PASS] test_lateDecisionAndLastInstantReview_cannotFlipRound1() (gas: 2602496)
[PASS] test_noTimingChoiceShortensAReviewRound() (gas: 2610349)
[PASS] test_requireFreshDecision_lastInstantReview_keepsTheWholeWindows() (gas: 2621797)
[PASS] test_twoReviews_eachReviewRoundFitsWhole() (gas: 2779340)
Suite result: ok. 5 passed; 0 failed; 0 skipped; finished in 9.12ms (6.89ms CPU time)

Ran 7 tests for test/ADRFEvidenceFinality.t.sol:ADRFEvidenceFinalityTest
[PASS] test_attestationsOnlyForBoundSubQuestionsOfAdmittedCases() (gas: 4873059)
[PASS] test_attestorsMayReviseUntilAQuorumForms() (gas: 1176152)
[PASS] test_panelMustBeAStrictMajorityOfDistinctAttestors() (gas: 321970)
[PASS] test_quorumInsideTheWindow_isFinal_whoeverResolvesWhenever() (gas: 1210301)
[PASS] test_reviewRound_hasItsOwnTallyAndWindow() (gas: 1327651)
[PASS] test_verifierUndetermined_isPendingUntilTheWindowCloses() (gas: 1217127)
[PASS] test_windowClosedWithoutQuorum_isUndetermined_andFinal() (gas: 1214002)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 6.08ms (3.73ms CPU time)

Ran 4 tests for test/ADRFVectors.t.sol:ADRFVectorsTest
[PASS] test_identifiers() (gas: 30540)
[PASS] test_interfaceIds() (gas: 52869)
[PASS] test_keys() (gas: 42898)
[PASS] test_policyIdFollowsTheAbiEncoding() (gas: 100902)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 5.28ms (2.77ms CPU time)

Ran 7 tests for test/ADRFFormalFlow.t.sol:ADRFFormalFlowTest
[PASS] test_duplicateCharge_endToEnd() (gas: 1469680)
[PASS] test_enactmentLog_authorityAndEffects() (gas: 1387609)
[PASS] test_evidenceWindow() (gas: 861365)
[PASS] test_formal_burdenRuleOnTimeout() (gas: 1009613)
[PASS] test_formal_inputsMustMatchPinnedHash() (gas: 855209)
[PASS] test_formal_notSustainedWhenVerifierSaysFalse() (gas: 2300564)
[PASS] test_leadReportOpensNothing() (gas: 46633)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 4.82ms (2.48ms CPU time)

Ran 6 tests for test/ADRFGeneralization.t.sol:ADRFGeneralizationTest
[PASS] test_actualVersion_isAFactEstablishedByEvidence_notAFilingPrerequisite() (gas: 1841051)
[PASS] test_actualVersion_noQuorum_isNoDecision_notLiability() (gas: 1791419)
[PASS] test_declaredVersionDiffersFromCommitted_isFormal() (gas: 1574745)
[PASS] test_plainServiceAccounts_noAgentIdentityRequired() (gas: 1349531)
[PASS] test_rulingScopeIsTheObject_notTheProvider() (gas: 2853241)
[PASS] test_versionVerifier_undeterminedBeforeDelivery_andForOtherPropositions() (gas: 171746)
Suite result: ok. 6 passed; 0 failed; 0 skipped; finished in 5.26ms (2.94ms CPU time)

Ran 7 tests for test/ADRFJudgedFlow.t.sol:ADRFJudgedFlowTest
[PASS] test_bridge_guards() (gas: 2024895)
[PASS] test_judgment_expiredWhenNeverOpened() (gas: 1193185)
[PASS] test_judgment_mustFitDecisionWindow() (gas: 71377)
[PASS] test_quality_approvedByPanel_claimNotSustained() (gas: 2232774)
[PASS] test_quality_blockedByPanel_claimSustained() (gas: 2454777)
[PASS] test_quality_finalityByAdoption_isImportedAsSuch() (gas: 2323136)
[PASS] test_quality_noDecision_keepsItsMeaning() (gas: 2229077)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 6.28ms (4.02ms CPU time)

Ran 6 tests for test/ADRFModules.t.sol:ADRFModulesTest
[PASS] test_constructorChecksModules() (gas: 3591371)
[PASS] test_everyInterfaceFunctionIsServed() (gas: 238407)
[PASS] test_modulesRefuseDirectCalls() (gas: 96393)
[PASS] test_noEtherAccepted() (gas: 28295)
[PASS] test_routedCallsLogUnderTheRegistryAndPassRevertsThrough() (gas: 931100)
[PASS] test_unknownSelectorReverts() (gas: 17125)
Suite result: ok. 6 passed; 0 failed; 0 skipped; finished in 3.49ms (1.28ms CPU time)

Ran 7 tests for test/ADRFNormRevisions.t.sol:ADRFNormRevisionsTest
[PASS] test_amendmentCannotRefreshOldFilingWindow() (gas: 112765)
[PASS] test_amendmentDoesNotChangeAnAdmittedCaseOrItsDecision() (gas: 1319722)
[PASS] test_amendmentDoesNotCreateAnotherSlotForSameEvent() (gas: 1467185)
[PASS] test_latestNormCannotBeSubstitutedForOldEvent() (gas: 889832)
[PASS] test_newEventUsesNewNormAndCannotBorrowOldNorm() (gas: 1733632)
[PASS] test_objectVersionCannotBeReplacedWhileRetainingOldEvent() (gas: 98526)
[PASS] test_oldEventStillAdmittedUnderOriginalNormAfterAmendment() (gas: 859088)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 4.50ms (2.14ms CPU time)

Ran 20 tests for test/ADRFExpiry.t.sol:ADRFExpiryTest
[PASS] test_callerCannotStarveTheRuleIntoTimeout() (gas: 61443030)
[PASS] test_enforceDeadline_readsTheRuleForAMissingFinding() (gas: 1329435)
[PASS] test_expiryOfAnUnansweredRound_appliesSilenceAndReadsNoRule() (gas: 2078347)
[PASS] test_expiryThatCannotForwardTheAllowance_isRefused() (gas: 1360233)
[PASS] test_formalAndJudgedQuestions_expiryRecordsTimeout() (gas: 1910319)
[PASS] test_largeAnswerAtExpiry_onlyTheFirstThreeWordsAreRead() (gas: 3493345)
[PASS] test_noQuorum_expiryRecordsMethodUndetermined_asALateResolutionWould() (gas: 1248848)
[PASS] test_noQuorum_underTheBurdenRule_isNotSustained() (gas: 2161402)
[PASS] test_premiseWithAnotherValue_expiryRecordsPremiseNotEstablished() (gas: 1446053)
[PASS] test_quorumNobodyResolved_expiryRecordsThePanelsAnswer() (gas: 1498155)
[PASS] test_recordedFinding_isNotReadAgainAtExpiry() (gas: 1134792)
[PASS] test_reviewRoundAtTheLastInstant_expiryReadsTheRule() (gas: 1912322)
[PASS] test_ruleAnswerAtExpiry_isReadOnceAndRecordedAsTheRulesFinding() (gas: 2165812)
[PASS] test_ruleExhaustsItsAllowanceAtExpiry_givesTimeout() (gas: 3121881)
[PASS] test_ruleReturnsOutOfRangeValueAtExpiry_givesTimeout() (gas: 2145260)
[PASS] test_ruleReturnsShortDataAtExpiry_givesTimeout() (gas: 2145340)
[PASS] test_ruleRevertsAtExpiry_givesTimeout() (gas: 2145044)
[PASS] test_ruleThatAppliesSilenceDuringAResolution_isRefused() (gas: 2100110)
[PASS] test_ruleThatRecordsItsOwnFindingDuringAResolution_isRefused() (gas: 2256205)
[PASS] test_unresolvedPremise_expiryRecordsTimeout() (gas: 1363805)
Suite result: ok. 20 passed; 0 failed; 0 skipped; finished in 98.92ms (106.96ms CPU time)

Ran 19 test suites in 247.43ms (410.20ms CPU time): 147 tests passed, 0 failed, 2 skipped (149 total tests)

## Tools

`npm run check` rebuilds the thirteen worked examples, regenerates the vectors (interface ids from the compiled artifacts, identifiers, the policy id and its ABI encoding, keys) and validates every example against the six schemas with the manifest hashes re-checked; revisions 9, 8, 7, 6 and 5 change no interface identifier, vector or worked example; revision 4 changed the interface identifier of `IADRFObligationSource` (`0xa52f2870`, `recognizesBreach` added), the keys vector (the proposition is now the decisive sub-question's: the duplicate-settlement statement for settlement 2 of call 17) and the worked examples (the binding lists the breaches the escrow recognizes, the duplicate-charge case names settlement 2 as its event and the verifier's proposition for it). `test/ADRFVectors.t.sol` reads the same vectors and checks each value against the Solidity side. `npm run lint:erc` runs eipw (the validator of the ethereum/ERCs repository) over the ERC text in a scratch layout with stubs for the linked proposals: 0 errors.

## Anvil rehearsal of the evidence script

`anvil --code-size-limit 32768`, then `PHASE=deploy | formal-file | formal-finalize | judged-file | judged-vote | judged-finalize | judged-close` with `forge script script/SepoliaEvidence.s.sol --broadcast --code-size-limit 32768`, warping the clock by eleven minutes between the phases that wait for a window. All seven phases broadcast successfully, rehearsed again after revision 3 with the modular registry (the deploy phase now creates the policy registry, the six modules and the dispute registry over them) and once more with the same flags as the Sepolia run (`--skip-simulation --gas-estimate-multiplier 150 --slow --code-size-limit 65536`), under Foundry 1.5.1 and 1.7.1, after the script was changed to deploy from artifacts (`vm.deployCode`), which keeps the script contract's own creation code at 34 KB: the formal case ended `Sustained` with the refund `Enacted`; the judged case opened an ERC-8436 issue, two of three jurors blocked the proposition, the Final result was imported as `FALSE` (source round 1 of 1), the claim ended `Sustained` and the refund was `Enacted`. Rehearsed once more after revision 4 with the same Sepolia flags (48 transactions on Anvil, where the vendored ERC-8436 registry and its policy registry are deployed as well): the formal claim now names settlement 2 as its event and the verifier's proposition for that ordinal, and both refunds were `Enacted` from the held settlements; rehearsed once more with the deploy phase run twice against one ERC-8436 registry, the second time reusing the fast-track policy the first had registered (the live registry refuses a second registration of the same specification), through all seven phases.

Revision 5 extends the judged phases with the amended-terms scenario and the pending-evidence scenario (see `docs/sepolia-runbook.md`) and was rehearsed on Anvil under Foundry 1.7.1 with the runner's flags (`--skip-simulation --gas-estimate-multiplier 150 --slow`, plus `--code-size-limit 262144` on Anvil for the vendored ERC-8436 fixture, which the Sepolia run does not deploy) and one block per second (`anvil --block-time 1`), as on a chain with distinct block times: all seven phases succeeded, 71 transactions; the formal and judged cases as before; the earlier evidenced case filed under the revoked binding, decided on a quorum inside the window, finalized and refunded by the escrow under its amended binding; the later case pending on one attestation and recorded `UNDETERMINED` after its 10-minute window, ending `NoDecision`. The seven local checks held (earlier delivery under the amended binding and later delivery under the revoked binding refused with `ADRF_BindingNotInForce`, borrowed terms with `ADRF_NormNotApplicable`, both early resolutions with `ADRF_WindowOpen("evidence")`, an attestation after the quorum with `Rule_QuorumReached`, one after the window with `Rule_WindowClosed`), and `scripts/sepolia-readback.sh` re-checked the four that stay checkable after the run by `eth_call` against the chain with the same outcomes.

## Revision 6: the expiry read

`test/ADRFExpiry.t.sol` (20 tests, with the test-only rule `test/mocks/ExpiryProbeRule.sol`, whose answer at evaluation the test sets) covers what the registry records when nobody resolved a decisive question by the deadline: a quorum formed inside the window is recorded as the panel's value, the same finding a resolution in the last second would have recorded (compared field by field from one snapshot), and the case proceeds to its review window and finality; no quorum is `METHOD_UNDETERMINED`, the same finding a resolution after the window would have recorded, and the burden rule decides; the rule is read once, with an empty bundle and exactly 1,000,000 gas (`expectCall` with the gas), and a `judged` support kind it claims is masked; a rule that reverts, returns 32 bytes, returns a value outside `Value` or exhausts its allowance gives `TIMEOUT`; a 300,000-byte answer is read from its first three words and costs the registry no more than a 96-byte one plus the rule's own memory; an expiry or an `enforceDeadline` sent with 1,000,000 gas reverts with `ADRF_InsufficientGas(1035873)` and records nothing, and a sweep of 61 gas limits against a rule that needs 900,000 gas for its answer gives either a revert that records nothing or the rule's answer, never `TIMEOUT`; a rule that applies the silence rule from inside the expiry read or a resolution, or resolves its own sub-question from inside a resolution, has the outer call refused with `ADRF_ReentrantChange`, nothing it did surviving; a failed premise gives `PREMISE_NOT_ESTABLISHED` and an unresolved premise `TIMEOUT`, without reading the rule; formal and judged questions stay `TIMEOUT`; a recorded finding is not read again; `enforceDeadline` reads the rule in the same way; and a review round cut by the hard deadline, whose evidence window closes at its decision deadline, is decided by the quorum formed in it, or without one records `METHOD_UNDETERMINED` and adopts the earlier decision. Four existing tests changed with the revision: the equal-window case of `ADRFPendingEvidence` (contributed on the thread) now shows the equal-window policy refused and, one second shorter, the expiry recording `METHOD_UNDETERMINED`; the policy-validation test refuses equal windows; and two review tests whose second round gathered no quorum now read `METHOD_UNDETERMINED` where they read `TIMEOUT`.

The new tests were run against four mutants of the reference registry, and each was caught: the decision module without the gas check, forwarding all available gas (the refusal test and the allowance `expectCall` fail); copying the whole return data (the large-answer test fails: 583,757 gas against a bound of 403,479); the revision-5 expiry, which records `TIMEOUT` without reading anything (fourteen tests fail, eleven of them new); and both modules without the check after the call to the rule (the three call-back tests fail).

Revision 6 extends the evidence script with the expiry scenario (`docs/sepolia-runbook.md`) and was rehearsed on Anvil under Foundry 1.7.1 with the runner's flags and one block per second: all seven phases succeeded, 88 transactions; the cases of revision 5 as before; on the expiry policy (a 5-minute evidence window inside a 10-minute decision window, no review), the case with a quorum that nobody resolved was recorded at expiry as the panel's `FALSE` (`signed | evidenced`, the rule as acceptor), `Sustained`, Final and refunded, and the case with one attestation was recorded `UNDETERMINED` with `METHOD_UNDETERMINED` and ended `NoDecision`. The nine local checks held, the two new ones being the equal-window policy refused with `ADRF_InvalidPolicy("evidence window not shorter than decision window")` and an expiry sent with 1,000,000 gas refused with `ADRF_InsufficientGas(1035873)`; `scripts/sepolia-readback.sh` re-checked five by `eth_call` against the chain (the four of revision 5 and the equal-window policy, with the run's own calldata) with the same outcomes.

## Revision 7: panel size and the resolution interval

`test/ADRFPanelScale.t.sol` (4 tests) reproduces the report of post 20 with a panel of 301 attestors (quorum 151): a FALSE quorum that nobody resolved is recorded at expiry as the panel's `FALSE` both on cold state (`vm.cool` on the rule, the registry, the policy registry and the six modules, as in a fresh transaction) and after `tallyOf` warmed what an evaluation reads, with the same finding on both paths; the cold cost of an evaluation is about 32,000 gas for 301 attestors and for 3; the counts are kept per sub-question and per round, an attestor's revision moves its vote and a review round starts from zero; registration still refuses a duplicate or a zero attestor. Against the revision-6 rule, which recounted the panel on every evaluation, the cold evaluation of the 301-attestor panel cost 1,508,918 gas, above the 1,000,000 allowance, and the cold expiry recorded `UNDETERMINED(TIMEOUT)` where the warm one recorded `FALSE`.

`test/ADRFResolutionInterval.t.sol` (4 tests, with the test-only `test/mocks/UndeterminedVerifier.sol`) covers the interval every round keeps: a round decided late leaves its review window open only until a review round would no longer fit the 2-day interval of the fixture track before the hard deadline, and a review after that instant reverts with `ADRF_WindowClosed("review")`; a round decided later still closes at once (`Final`, closure `NONE`); in a review round cut by the hard deadline the evidence window shrinks to twelve hours and the interval stays two days, so a verifier's `UNDETERMINED` is pending at the shortened window's close and recorded in the second after it; a review requested away from the hard deadline keeps its full windows. Three existing tests changed: the policy-validation test refuses a 299-second interval and accepts 300; the equal-window case of `ADRFPendingEvidence` (contributed on the thread) now uses a 300-second interval and shows a resolution inside it as well as the expiry after it; and the truncated review round of `ADRFExpiry` asserts the kept interval where it asserted coinciding deadlines.

The new tests were run against four mutants, and each was caught: the revision-6 attestor rule (the cold-or-warm test and the evaluation-cost test fail: 1,508,918 gas against 32,446), the revision-6 review round clocks (the two truncated-round tests fail), the revision-6 review window capped at the hard deadline (the two review-window tests fail) and the revision-6 policy check (the policy-validation test and the pending-evidence case fail).

The evidence script was rehearsed again on Anvil with the revision-7 contracts under Foundry 1.7.1, with the runner's flags and one block per second: all seven phases succeeded, 88 transactions; the expiry policy now sits exactly at the 300-second floor, its variant with a 299-second interval was refused with `ADRF_InvalidPolicy("resolution interval too short")`, the expiry cases ended as in revision 6 (`FALSE`, `Sustained`, refunded; `METHOD_UNDETERMINED`, `NoDecision`), the nine local checks held and `scripts/sepolia-readback.sh` re-checked five by `eth_call` with the same outcomes.

## Revision 8: review timing

`test/ADRFReviewWindow.t.sol` (5 tests) covers the report of post 28 on the fixture track, whose `maxTotalDuration` of 12 days is the shortest `registerPolicy` accepts for one review. Against the revision-7 modules the report reproduces: with round 1 resolved by a quorum and decided three days — the whole evidence window — after its decision deadline, the review window still ran two days; a review requested at its last instant had an evidence window of zero seconds and an interval of two days, an attestation a second later was refused with `Rule_WindowClosed`, the resolution recorded `UNDETERMINED`, and the case ended `NotSustained` with `BURDEN_NOT_MET`, adopted from round 2, under a `NOT_SUSTAINED` burden and `PRESERVE_UNLESS_OVERTURNED` (round 1 had been `Sustained`), or `NoDecision` under a `NO_DECISION` burden and `REQUIRE_FRESH_DECISION`; decided one day late, the review round kept two of its three evidence days. With revision 8, a round decided a day late leaves a review window of one day, ending one decision window before the hard deadline, and a review requested at its last instant has the whole 3-day evidence window and 2-day interval and ends exactly at the hard deadline; a resolution a second into that window is pending (`WindowOpen("evidence")`) and the panel's quorum in round 2 keeps the claim `Sustained`. A round decided the whole evidence window late is `Final` at once (closure `NONE`) and a review request reverts with `WrongState`. A sweep over seven lateness values (0, one second, one hour, one day, two days less a second, two days, three days), with the review requested at the first and at the last instant of the window, gives ten review rounds, each with the whole evidence window and decision window and ending by the hard deadline, and no review for a decision two days late or more. The same holds under `REQUIRE_FRESH_DECISION` with a `NO_DECISION` burden, where a quorum completed at the last instant of the review round's evidence window decides it, and for two reviews under the shortest `maxTotalDuration` for them (19 days): both review rounds have their whole windows and the third round ends exactly at the hard deadline.

Four existing tests changed, since no review round is cut by the hard deadline any more: in `test/ADRFResolutionInterval.t.sol` the review-window test asserts that the window closes one decision window before the hard deadline, the late-decision test decides one second after that instant, and the truncated-round test became a review requested at the last instant of the window, in which a verifier's `UNDETERMINED` is pending until the whole evidence window closes and is recorded in the interval that follows; in `test/ADRFExpiry.t.sol` the cut review round became one requested at the last instant, ending at the hard deadline with its whole windows, still decided by the quorum formed in it or adopting the earlier decision without one.

The new and changed tests were run against three mutants, and each was caught: the review window clamped to the hard deadline less the interval, as in revision 7 (eight tests fail); the review window not clamped at all (the same eight); and the decision and resolution modules of revision 7 (nine tests fail, the `REQUIRE_FRESH_DECISION` case among them).

## Revision 9: closure after a deadline

`test/ADRFClosure.t.sol` (9 tests) covers the report of post 30: once a deadline has passed nothing more can be added to a round, so every call open on a case must write the same record. Each test makes every open call alone from one snapshot and compares what it leaves — the case, its clock, the ruling, every round record and finding, and the call's own log (emitter, topics and data) — and then checks that, after any one of them, every other call reverts and leaves that record unchanged. Against the revision-8 module the report reproduces on the fixture track: round 1 resolved by a quorum and decided at its decision deadline leaves a review window ending one decision window before the hard deadline, and the review requested at its last instant opens a round that ends exactly at the hard deadline; with no quorum in that round, one second after the hard deadline `expireDecision` closed the case `Final` with closure `NONE` and `enforceDeadline` closed it `Expired` with `TIMEOUT`, under `REQUIRE_FRESH_DECISION` and a `NO_DECISION` burden (under `PRESERVE_UNLESS_OVERTURNED` both adopted round 1, `Sustained`, with closures `NONE` and `TIMEOUT`); with the round's finding recorded and not decided, `decide` and `enforceDeadline` differed in the same way; a `Provisional` case left past the hard deadline closed with `REVIEW_LAPSED` through `finalize`, `Final` even with nothing to adopt, and with `TIMEOUT` through `enforceDeadline`, `Expired` when there was nothing to adopt; and an unanswered optimistic double-charge claim with no decisive finding was `Sustained` by silence through `applySilence` but `NotSustained` with `BURDEN_NOT_MET` through `expireDecision` once its decision deadline had passed, and through `enforceDeadline` as well after the hard deadline. `enforceDeadline` also closed an `Admitted` case without logging its round, and a round decided too late for a review logged a `reviewOpenUntil` already past.

With revision 9 every one of these calls writes one record: closure `TIMEOUT` after the hard deadline, `Expired` exactly when the adopted result is `NoDecision`; the silence rule for the unanswered optimistic round whichever call decides it, with no finding recorded and no rule read; `RoundDecided` with `reviewOpenUntil` 0 when the round closes the case, through `enforceDeadline` too, and the end of the review window otherwise. The hard deadline is inclusive: a round decided at the hard deadline itself closes with `NONE`, `Final` with nothing to adopt, while `enforceDeadline` and `expireDecision` still revert with `ADRF_WindowOpen`; one second later the same case closes with `TIMEOUT`, `Expired`, through `decide`, `expireDecision` or `enforceDeadline`. An answered optimistic round is unchanged: `applySilence` reverts with `ADRF_AlreadyAnswered`, and the expiry records the formal question `TIMEOUT` and lets the burden rule decide. A sweep over both review modes and both burden rules, with the review round ending at the hard deadline in five states (no quorum; a quorum either way that nobody resolved; a finding recorded without a quorum; a quorum recorded and not decided) and a `Provisional` case whose round 1 was `Sustained`, `NotSustained` or undetermined, gives one record for every open call in each of the 32 cases, closure `TIMEOUT` in each, and `Expired` in exactly the four with nothing to adopt.

One existing test changed: in `test/ADRFExpiry.t.sol` the rule that applied the silence rule from inside the expiry read became the expiry of an unanswered optimistic round, which applies the silence rule itself and reads no rule (`expectCall` with a count of zero), so the call back has nothing to enter; the call back from inside a resolution is still refused with `ADRF_ReentrantChange`. Three existing tests now hold through the forced `TIMEOUT`, since `enforceDeadline` closes an `Admitted` case through the ordinary round decision: `enforceDeadline` reading the rule for a missing finding, the judged case whose judgment was never opened, and the review round still undecided at the hard deadline.

The new and changed tests were run against eight mutants of the decision module, and each was caught: closures after the hard deadline not forced to `TIMEOUT` (ten tests fail, the three existing ones above among them); the revision-8 `enforceDeadline` (six); `expireDecision` without the silence rule (three), and no silence rule at any expiry (the same three); `RoundDecided` logging an instant already past (the log test); `TIMEOUT` from the hard deadline itself (the boundary test); `enforceDeadline` closing without logging the round (six); and the revision-8 module (nine: every new test but the answered round, which holds in revision 8 as well, and the changed expiry test).

After the revision, `test/ADRFPanelScaleIsolated.t.sol` (2 tests) was contributed on the thread (ai-dispute-resolution#3), as the revision-8 reply had invited. It repeats the panel-scale expiry of `ADRFPanelScale.t.sol` — a quorum of 151 in a panel of 301 that nobody resolved — with real transaction boundaries instead of `vm.cool`: under `forge test --isolate` every top-level call of the test is its own transaction, a probe confirms that the rule's tally starts cold, and the expiry, sent alone with 10,000,000 gas or from a contract that first warms the tally through `tallyOf` in the same transaction, records the panel's `FALSE` with the rule as acceptor, and round 1 is `Sustained`, either way. Without isolation the whole test is one transaction, the tally is already warm, and both tests skip rather than pass unchecked. `forge test --isolate` runs the whole suite, 149 tests, all passing under Foundry 1.5.1 and 1.7.1; a default run passes 147 and skips these two.
