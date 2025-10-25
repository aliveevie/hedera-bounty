// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IPythOracle
 * @dev Interface for Pyth Network Price Feeds
 */
interface IPythOracle {
    struct Price {
        int64 price;
        uint64 conf;
        int32 expo;
        uint256 publishTime;
    }

    struct PriceFeed {
        bytes32 id;
        Price price;
        Price emaPrice;
    }

    function getPrice(bytes32 id) external view returns (Price memory price);
    
    function getPriceUnsafe(bytes32 id) external view returns (Price memory price);
    
    function getPriceNoOlderThan(bytes32 id, uint256 age) external view returns (Price memory price);
    
    function getEmaPrice(bytes32 id) external view returns (Price memory price);
    
    function updatePriceFeeds(bytes[] calldata updateData) external payable;
    
    function getUpdateFee(bytes[] calldata updateData) external view returns (uint256 feeAmount);
}

