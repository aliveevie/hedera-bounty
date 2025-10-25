// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IHederaTokenService
 * @dev Interface for Hedera Token Service (HTS) System Contract
 * @notice This allows interaction with native Hedera tokens in EVM
 */
interface IHederaTokenService {
    struct TokenKey {
        uint256 keyType;
        bytes key;
    }

    struct Expiry {
        uint256 second;
        address autoRenewAccount;
        uint256 autoRenewPeriod;
    }

    struct HederaToken {
        string name;
        string symbol;
        address treasury;
        string memo;
        bool tokenSupplyType;
        int64 maxSupply;
        bool freezeDefault;
        TokenKey[] tokenKeys;
        Expiry expiry;
    }

    struct TokenInfo {
        HederaToken token;
        uint256 totalSupply;
        bool deleted;
        bool defaultKycStatus;
        bool pauseStatus;
        uint256[] fixedFees;
        uint256[] fractionalFees;
        uint256[] royaltyFees;
        string ledgerId;
    }

    function associateToken(address account, address token) external returns (int256 responseCode);
    
    function associateTokens(address account, address[] memory tokens) external returns (int256 responseCode);
    
    function transferToken(address token, address sender, address receiver, int64 amount) external returns (int256 responseCode);
    
    function transferTokens(address token, address[] memory accountIds, int64[] memory amounts) external returns (int256 responseCode);
    
    function getTokenInfo(address token) external returns (int256 responseCode, TokenInfo memory tokenInfo);
    
    function allowance(address token, address owner, address spender) external returns (int256 responseCode, uint256 amount);
    
    function approve(address token, address spender, uint256 amount) external returns (int256 responseCode);
}

