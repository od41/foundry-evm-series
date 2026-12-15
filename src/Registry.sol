// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

contract Registry {
    mapping(address => uint256) public score;
    uint256 public total;

    event Scored(address indexed who, uint256 amount, uint256 newTotal);

    function score_(address who, uint256 amount) external {
        score[who] += amount;
        total += amount;
        emit Scored(who, amount, total);
    }
}
