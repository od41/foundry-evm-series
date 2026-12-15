// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

/// @notice Deliberately vulnerable vault. Classic checks-effects-interactions
/// violation: ETH is sent before the share balance is decremented, so a
/// re-entering receiver can withdraw the same shares twice.
contract Vault {
    mapping(address => uint256) public shares;
    uint256 public totalDeposits;

    function deposit() external payable {
        shares[msg.sender] += msg.value;
        totalDeposits += msg.value;
    }

    function withdraw(uint256 amount) external {
        require(amount <= shares[msg.sender], "insufficient shares");

        // INTERACTION before EFFECT: the receiver can call back in here.
        payable(msg.sender).transfer(amount);
        shares[msg.sender] -= amount;
        totalDeposits -= amount;
    }

    receive() external payable {}
}
