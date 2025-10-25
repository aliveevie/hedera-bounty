// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./interfaces/IChainlinkOracle.sol";
import "./interfaces/IPythOracle.sol";
import "./interfaces/ISupraOracle.sol";

/**
 * @title MultiOracleAggregator
 * @dev Aggregates price data from multiple oracle sources (Chainlink, Pyth, Supra)
 * @notice Provides redundancy and accuracy by combining multiple oracle feeds
 */
contract MultiOracleAggregator {
    struct OracleConfig {
        address chainlinkFeed;
        bytes32 pythPriceId;
        uint256 supraPairIndex;
        uint8 decimals;
        bool isActive;
    }

    struct PriceData {
        uint256 price;
        uint256 timestamp;
        uint256 confidence;
        string source;
    }

    address public owner;
    address public pythOracle;
    address public supraOracle;
    
    mapping(string => OracleConfig) public oracleConfigs;
    mapping(string => uint256) public lastUpdated;
    
    uint256 public constant MAX_PRICE_DEVIATION = 500; // 5% in basis points
    uint256 public constant STALENESS_THRESHOLD = 3600; // 1 hour
    uint256 public constant MIN_ORACLES_REQUIRED = 2;

    event OracleConfigured(string indexed asset, address chainlink, bytes32 pyth, uint256 supra);
    event PriceAggregated(string indexed asset, uint256 price, uint256 timestamp);
    event OracleStatusChanged(string indexed asset, bool isActive);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error Unauthorized();
    error InvalidPrice();
    error StalePrice();
    error InsufficientOracles();
    error PriceDeviationTooHigh();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(address _pythOracle, address _supraOracle) {
        owner = msg.sender;
        pythOracle = _pythOracle;
        supraOracle = _supraOracle;
    }

    /**
     * @dev Configure oracle feeds for an asset
     */
    function configureOracle(
        string memory _asset,
        address _chainlinkFeed,
        bytes32 _pythPriceId,
        uint256 _supraPairIndex,
        uint8 _decimals
    ) external onlyOwner {
        oracleConfigs[_asset] = OracleConfig({
            chainlinkFeed: _chainlinkFeed,
            pythPriceId: _pythPriceId,
            supraPairIndex: _supraPairIndex,
            decimals: _decimals,
            isActive: true
        });

        emit OracleConfigured(_asset, _chainlinkFeed, _pythPriceId, _supraPairIndex);
    }

    /**
     * @dev Get aggregated price from multiple oracles with median calculation
     */
    function getPrice(string memory _asset) public view returns (uint256 price, uint256 confidence) {
        OracleConfig memory config = oracleConfigs[_asset];
        if (!config.isActive) revert InvalidPrice();

        uint256[] memory prices = new uint256[](3);
        uint256[] memory timestamps = new uint256[](3);
        uint256 validPrices = 0;

        // Get Chainlink price
        if (config.chainlinkFeed != address(0)) {
            try IChainlinkOracle(config.chainlinkFeed).latestRoundData() returns (
                uint80,
                int256 answer,
                uint256,
                uint256 updatedAt,
                uint80
            ) {
                if (answer > 0 && block.timestamp - updatedAt < STALENESS_THRESHOLD) {
                    prices[validPrices] = uint256(answer);
                    timestamps[validPrices] = updatedAt;
                    validPrices++;
                }
            } catch {}
        }

        // Get Pyth price
        if (pythOracle != address(0) && config.pythPriceId != bytes32(0)) {
            try IPythOracle(pythOracle).getPriceNoOlderThan(config.pythPriceId, STALENESS_THRESHOLD) returns (
                IPythOracle.Price memory pythPrice
            ) {
                if (pythPrice.price > 0) {
                    // Convert Pyth price to standard decimals
                    uint256 convertedPrice = uint256(uint64(pythPrice.price));
                    if (pythPrice.expo < 0) {
                        convertedPrice = convertedPrice * (10 ** uint32(-pythPrice.expo));
                    }
                    prices[validPrices] = convertedPrice;
                    timestamps[validPrices] = pythPrice.publishTime;
                    validPrices++;
                }
            } catch {}
        }

        // Get Supra price
        if (supraOracle != address(0) && config.supraPairIndex > 0) {
            try ISupraOracle(supraOracle).getSvalue(config.supraPairIndex) returns (
                bytes32 priceData,
                bool isValid
            ) {
                if (isValid) {
                    uint256 supraPrice = uint256(priceData);
                    if (supraPrice > 0) {
                        prices[validPrices] = supraPrice;
                        timestamps[validPrices] = block.timestamp;
                        validPrices++;
                    }
                }
            } catch {}
        }

        if (validPrices < MIN_ORACLES_REQUIRED) revert InsufficientOracles();

        // Calculate median price
        price = _calculateMedian(prices, validPrices);
        
        // Calculate confidence based on price variance
        confidence = _calculateConfidence(prices, validPrices, price);

        // Check for excessive deviation
        if (confidence < 9500) revert PriceDeviationTooHigh(); // Less than 95% confidence

        return (price, confidence);
    }

    /**
     * @dev Get prices from all individual oracles
     */
    function getAllOraclePrices(string memory _asset) external view returns (PriceData[] memory) {
        OracleConfig memory config = oracleConfigs[_asset];
        PriceData[] memory oraclePrices = new PriceData[](3);
        uint256 index = 0;

        // Chainlink
        if (config.chainlinkFeed != address(0)) {
            try IChainlinkOracle(config.chainlinkFeed).latestRoundData() returns (
                uint80,
                int256 answer,
                uint256,
                uint256 updatedAt,
                uint80
            ) {
                oraclePrices[index++] = PriceData({
                    price: uint256(answer),
                    timestamp: updatedAt,
                    confidence: 10000,
                    source: "Chainlink"
                });
            } catch {}
        }

        // Pyth
        if (pythOracle != address(0) && config.pythPriceId != bytes32(0)) {
            try IPythOracle(pythOracle).getPrice(config.pythPriceId) returns (
                IPythOracle.Price memory pythPrice
            ) {
                uint256 convertedPrice = uint256(uint64(pythPrice.price));
                if (pythPrice.expo < 0) {
                    convertedPrice = convertedPrice * (10 ** uint32(-pythPrice.expo));
                }
                oraclePrices[index++] = PriceData({
                    price: convertedPrice,
                    timestamp: pythPrice.publishTime,
                    confidence: 10000 - (uint256(pythPrice.conf) * 100 / convertedPrice),
                    source: "Pyth"
                });
            } catch {}
        }

        // Supra
        if (supraOracle != address(0) && config.supraPairIndex > 0) {
            try ISupraOracle(supraOracle).getSvalue(config.supraPairIndex) returns (
                bytes32 priceData,
                bool isValid
            ) {
                if (isValid) {
                    oraclePrices[index++] = PriceData({
                        price: uint256(priceData),
                        timestamp: block.timestamp,
                        confidence: 10000,
                        source: "Supra"
                    });
                }
            } catch {}
        }

        return oraclePrices;
    }

    /**
     * @dev Calculate median of an array of prices
     */
    function _calculateMedian(uint256[] memory _prices, uint256 _count) internal pure returns (uint256) {
        if (_count == 0) return 0;
        if (_count == 1) return _prices[0];

        // Sort prices
        for (uint256 i = 0; i < _count - 1; i++) {
            for (uint256 j = 0; j < _count - i - 1; j++) {
                if (_prices[j] > _prices[j + 1]) {
                    uint256 temp = _prices[j];
                    _prices[j] = _prices[j + 1];
                    _prices[j + 1] = temp;
                }
            }
        }

        // Return median
        if (_count % 2 == 0) {
            return (_prices[_count / 2 - 1] + _prices[_count / 2]) / 2;
        } else {
            return _prices[_count / 2];
        }
    }

    /**
     * @dev Calculate confidence score based on price variance (in basis points)
     */
    function _calculateConfidence(
        uint256[] memory _prices,
        uint256 _count,
        uint256 _median
    ) internal pure returns (uint256) {
        if (_count <= 1) return 10000;

        uint256 maxDeviation = 0;
        for (uint256 i = 0; i < _count; i++) {
            uint256 deviation = _prices[i] > _median
                ? ((_prices[i] - _median) * 10000) / _median
                : ((_median - _prices[i]) * 10000) / _median;
            
            if (deviation > maxDeviation) {
                maxDeviation = deviation;
            }
        }

        // Confidence decreases with deviation
        return maxDeviation >= 10000 ? 0 : 10000 - maxDeviation;
    }

    /**
     * @dev Toggle oracle active status
     */
    function setOracleStatus(string memory _asset, bool _isActive) external onlyOwner {
        oracleConfigs[_asset].isActive = _isActive;
        emit OracleStatusChanged(_asset, _isActive);
    }

    /**
     * @dev Update oracle addresses
     */
    function updateOracleAddresses(address _pythOracle, address _supraOracle) external onlyOwner {
        pythOracle = _pythOracle;
        supraOracle = _supraOracle;
    }

    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert Unauthorized();
        address oldOwner = owner;
        owner = newOwner;
        emit OwnershipTransferred(oldOwner, newOwner);
    }
}

