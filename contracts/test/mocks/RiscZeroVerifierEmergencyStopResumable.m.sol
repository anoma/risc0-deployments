// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {IRiscZeroVerifier} from "risc0-risc0-ethereum-3.1.0/contracts/src/IRiscZeroVerifier.sol";
import {
    RiscZeroVerifierEmergencyStop
} from "risc0-risc0-ethereum-3.1.0/contracts/src/RiscZeroVerifierEmergencyStop.sol";

/// @notice An emergency stop that anyone can resume after a stop.
contract RiscZeroVerifierEmergencyStopResumableMock is RiscZeroVerifierEmergencyStop {
    constructor(IRiscZeroVerifier verifier, address guardian) RiscZeroVerifierEmergencyStop(verifier, guardian) {}

    /// @notice Lifts the stop.
    function resume() external {
        _unpause();
    }
}
