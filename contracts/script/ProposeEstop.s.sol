// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Script} from "forge-std-1.17.0/src/Script.sol";
import {IRiscZeroSelectable} from "risc0-risc0-ethereum-3.1.0/contracts/src/IRiscZeroSelectable.sol";
import {
    RiscZeroVerifierEmergencyStop
} from "risc0-risc0-ethereum-3.1.0/contracts/src/RiscZeroVerifierEmergencyStop.sol";
import {IOwnerManager} from "safe-smart-account-1.5.0/contracts/interfaces/IOwnerManager.sol";
import {Safe} from "safe-utils-0.0.24/src/Safe.sol";

import {SupportedNetworks} from "../src/SupportedNetworks.sol";
import {Parameters} from "./Parameters.sol";

/// @notice Checks the emergency stop that the router of the current chain uses for a selector and proposes to the PA
/// Safe the `estop()` call that stops it. The signers of the PA Safe confirm and execute the call in the Safe app.
contract ProposeEstop is Script, SupportedNetworks {
    using Safe for *;

    /// @notice The client of the Safe Transaction Service for the PA Safe.
    Safe.Client internal _safe;

    /// @notice Thrown if Anoma did not deploy the router of the current chain.
    /// @param chainId The chain ID of the current chain.
    error RouterNotAnomaDeployed(uint256 chainId);

    /// @notice Thrown if the PA Safe is not the guardian of the emergency stop.
    /// @param guardian The guardian of the emergency stop.
    error GuardianNotPaSafe(address guardian);

    /// @notice Thrown if the verifier behind the emergency stop does not have the selector of its route.
    /// @param expected The selector of the route.
    /// @param actual The selector of the verifier.
    error VerifierSelectorMismatch(bytes4 expected, bytes4 actual);

    /// @notice Thrown if the emergency stop has already stopped its verifier.
    /// @param emergencyStop The emergency stop.
    error EmergencyStopPaused(address emergencyStop);

    /// @notice Thrown if the simulated execution of the call by the PA Safe fails.
    error TransactionSimulationFailed();

    /// @notice Checks the emergency stop of the selector and proposes its `estop()` call from the deployment wallet to
    /// the PA Safe through the Safe Transaction Service, at the current nonce of the PA Safe.
    /// @param selector The selector whose verifier to stop.
    /// @dev Without `--broadcast`, the script simulates the execution of the call by the PA Safe instead.
    function run(bytes4 selector) public {
        RiscZeroVerifierEmergencyStop emergencyStop = check({selector: selector});

        // `estop` is overloaded, so `abi.encodeCall` cannot name it.
        bytes memory callData = abi.encodeWithSignature("estop()");

        _safe.initialize(Parameters.PA_MULTISIG);

        if (Safe.isBroadcastMode()) {
            _safe.proposeTransaction(address(emergencyStop), callData, Parameters.DEPLOYMENT_WALLET);
        } else {
            require(
                _safe.simulateTransactionMultiSigNoSign(
                    address(emergencyStop), callData, IOwnerManager(Parameters.PA_MULTISIG).getOwners()
                ),
                TransactionSimulationFailed()
            );
        }
    }

    /// @notice Reverts unless Anoma deployed the router of the current chain, the router has a route for the selector,
    /// the PA Safe guards the emergency stop of this route, the verifier behind it has the selector, and the emergency
    /// stop is not paused.
    /// @param selector The selector whose verifier to stop.
    /// @return emergencyStop The emergency stop that the router uses for the selector.
    function check(bytes4 selector) public view returns (RiscZeroVerifierEmergencyStop emergencyStop) {
        Data memory routerData = getRouterData();
        require(routerData.isAnomaDeployed, RouterNotAnomaDeployed({chainId: block.chainid}));

        emergencyStop = RiscZeroVerifierEmergencyStop(address(routerData.router.getVerifier(selector)));

        address guardian = emergencyStop.owner();
        require(guardian == Parameters.PA_MULTISIG, GuardianNotPaSafe(guardian));

        bytes4 actual = IRiscZeroSelectable(address(emergencyStop.verifier())).SELECTOR();
        require(actual == selector, VerifierSelectorMismatch({expected: selector, actual: actual}));

        require(!emergencyStop.paused(), EmergencyStopPaused(address(emergencyStop)));
    }
}
