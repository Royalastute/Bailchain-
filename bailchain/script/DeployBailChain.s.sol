// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import "forge-std/Script.sol";
import "../src/BailChain.sol";

contract DeployBailChain is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        BailChain bailChain = new BailChain();

        vm.stopBroadcast(); 
        console.log("========================================");
        console.log("BailChain deployed successfully!");
        console.log("Contract address:", address(bailChain));
        console.log("Deployer:", vm.addr(deployerPrivateKey));
        console.log("Network: Sepolia Testnet");
        console.log("========================================");
    }
}