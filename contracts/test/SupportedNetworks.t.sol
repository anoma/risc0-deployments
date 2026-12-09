// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std-1.17.0/src/Test.sol";
import {Ownable} from "openzeppelin/contracts/access/Ownable.sol";
import {
    RiscZeroVerifierEmergencyStop
} from "risc0-risc0-ethereum-3.1.0/contracts/src/RiscZeroVerifierEmergencyStop.sol";
import {RiscZeroVerifierRouter} from "risc0-risc0-ethereum-3.1.0/contracts/src/RiscZeroVerifierRouter.sol";
import {TestReceipt} from "risc0-risc0-ethereum-3.1.0/contracts/test/TestReceiptV3_1.sol";

import {Parameters} from "../script/Parameters.sol";
import {ProposeAddVerifier} from "../script/ProposeAddVerifier.s.sol";
import {RiscZeroVerifierSelectors} from "../src/RiscZeroVerifierSelectors.sol";
import {SupportedNetworks} from "../src/SupportedNetworks.sol";

// The node of each network runs the calls, because forge cannot fork Monad and the other networks in one run.
contract SupportedNetworksTest is SupportedNetworks, Test {
    constructor() SupportedNetworks() {}

    function tableRiscZeroNetworksTest_SupportedNetworks_the_router_verifies_the_groth16_test_receipt(string memory riscZeroNetwork)
        public
    {
        assertFalse(_riscZeroVerifierRouters[riscZeroNetwork].isAnomaDeployed, "RISC Zero deployed the router");
        _verifyTheTestReceipt({network: riscZeroNetwork});
    }

    function tableAnomaNetworksTest_SupportedNetworks_the_router_verifies_the_groth16_test_receipt(string memory anomaNetwork)
        public
    {
        assertTrue(_riscZeroVerifierRouters[anomaNetwork].isAnomaDeployed, "Anoma deployed the router");
        _verifyTheTestReceipt({network: anomaNetwork});
    }

    function tableAnomaNetworksTest_SupportedNetworks_the_pa_safe_guards_the_emergency_stop_of_the_groth16_verifier(string memory anomaNetwork)
        public
    {
        address emergencyStop = _emergencyStop({network: anomaNetwork});
        address guardian = abi.decode(
            _call({network: anomaNetwork, target: emergencyStop, data: abi.encodeCall(Ownable.owner, ())}), (address)
        );
        assertEq(guardian, Parameters.PA_MULTISIG, "The PA Safe guards the emergency stop");
    }

    function tableAnomaNetworksTest_SupportedNetworks_the_emergency_stop_of_the_groth16_verifier_has_the_code_of_the_pinned_sources(string memory anomaNetwork)
        public
    {
        RiscZeroVerifierEmergencyStop emergencyStop =
            RiscZeroVerifierEmergencyStop(_emergencyStop({network: anomaNetwork}));
        vm.etch(address(emergencyStop), _code({network: anomaNetwork, account: address(emergencyStop)}));

        address verifier = address(emergencyStop.verifier());
        vm.etch(verifier, _code({network: anomaNetwork, account: verifier}));

        new ProposeAddVerifier().checkCode({emergencyStop: emergencyStop});
    }

    function fixtureRiscZeroNetwork() public pure returns (string[] memory riscZeroNetwork) {
        riscZeroNetwork = new string[](8);
        riscZeroNetwork[0] = "sepolia";
        riscZeroNetwork[1] = "mainnet";
        riscZeroNetwork[2] = "arbitrum-sepolia";
        riscZeroNetwork[3] = "arbitrum";
        riscZeroNetwork[4] = "base-sepolia";
        riscZeroNetwork[5] = "base";
        riscZeroNetwork[6] = "optimism-sepolia";
        riscZeroNetwork[7] = "optimism";
    }

    function fixtureAnomaNetwork() public pure returns (string[] memory anomaNetwork) {
        anomaNetwork = new string[](7);
        anomaNetwork[0] = "bsc";
        anomaNetwork[1] = "tempo-moderato";
        anomaNetwork[2] = "tempo";
        anomaNetwork[3] = "monad-testnet";
        anomaNetwork[4] = "monad";
        anomaNetwork[5] = "stable-mainnet";
        anomaNetwork[6] = "megaeth";
    }

    function _verifyTheTestReceipt(string memory network) internal {
        assertEq(
            bytes4(TestReceipt.SEAL),
            RiscZeroVerifierSelectors._GROTH16_VERIFIER_SELECTOR,
            "The test receipt has the Groth16 selector"
        );
        _call({
            network: network,
            target: _router({network: network}),
            data: abi.encodeCall(
                RiscZeroVerifierRouter.verify, (TestReceipt.SEAL, TestReceipt.IMAGE_ID, sha256(TestReceipt.JOURNAL))
            )
        });
    }

    function _router(string memory network) internal returns (address router) {
        uint256 chainId = vm.parseUint(vm.toString(vm.rpc({urlOrAlias: network, method: "eth_chainId", params: "[]"})));
        assertEq(_supportedNetworks[chainId], network, "The RPC endpoint serves the chain of the network");
        router = address(_riscZeroVerifierRouters[network].router);
    }

    function _emergencyStop(string memory network) internal returns (address emergencyStop) {
        emergencyStop = abi.decode(
            _call({
                network: network,
                target: _router({network: network}),
                // `getVerifier` has two overloads, so `abi.encodeCall` cannot name it.
                data: abi.encodeWithSignature(
                    "getVerifier(bytes4)", RiscZeroVerifierSelectors._GROTH16_VERIFIER_SELECTOR
                )
            }),
            (address)
        );
    }

    function _code(string memory network, address account) internal returns (bytes memory code) {
        code = vm.rpc({
            urlOrAlias: network,
            method: "eth_getCode",
            params: string.concat("[\"", vm.toString(account), "\",\"latest\"]")
        });
    }

    function _call(string memory network, address target, bytes memory data) internal returns (bytes memory result) {
        vm.serializeAddress({objectKey: "transaction", valueKey: "to", value: target});
        string memory transaction = vm.serializeBytes({objectKey: "transaction", valueKey: "data", value: data});
        result =
            vm.rpc({urlOrAlias: network, method: "eth_call", params: string.concat("[", transaction, ",\"latest\"]")});
    }
}
