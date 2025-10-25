// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title ISupraOracle
 * @dev Interface for Supra Oracle Price Feeds
 */
interface ISupraOracle {
    struct PriceData {
        uint256 round;
        uint256 decimals;
        uint256 time;
        uint256 price;
    }

    function getSvalue(uint256 _pairIndex) external view returns (bytes32, bool);
    
    function getSvalues(uint256[] memory _pairIndexes) external view returns (bytes32[] memory, bool[] memory);
    
    function getDerivedSvalue(uint256[] memory _pairIndexes, uint256[] memory _operations) external view returns (bytes32, bool);
}

