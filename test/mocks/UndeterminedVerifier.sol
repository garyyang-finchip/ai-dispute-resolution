// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

import {ADRFTypes as T} from "adrf/ADRFTypes.sol";
import {IADRFVerifier} from "adrf/interfaces/IADRFVerifier.sol";

/// Test-only verifier that cannot decide anything: every proposition is UNDETERMINED, so its answer is pending
/// until the round's evidence window closes and is recorded only inside the resolution interval that follows.
contract UndeterminedVerifier is IADRFVerifier {
    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == type(IADRFVerifier).interfaceId || interfaceId == 0x01ffc9a7;
    }

    function verify(bytes32, bytes32, bytes calldata) external pure returns (T.Value, bytes32) {
        return (T.Value.UNDETERMINED, keccak256("no answer"));
    }
}
