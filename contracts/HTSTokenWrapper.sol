// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./interfaces/IHederaTokenService.sol";

/**
 * @title HTSTokenWrapper
 * @dev Wraps Hedera Token Service (HTS) native tokens for EVM compatibility
 * @notice Enables seamless integration of HTS tokens with DeFi protocols
 */
contract HTSTokenWrapper {
    IHederaTokenService public constant HTS = IHederaTokenService(0x0000000000000000000000000000000000000167);

    struct TokenConfig {
        address htsTokenAddress;
        string name;
        string symbol;
        uint8 decimals;
        bool isActive;
        uint256 totalWrapped;
        uint256 totalUnwrapped;
    }

    address public owner;
    mapping(address => TokenConfig) public tokenConfigs;
    mapping(address => mapping(address => uint256)) public wrappedBalances;
    mapping(address => bool) public authorizedTokens;
    
    uint256 public totalTokensWrapped;

    event TokenWrapped(address indexed user, address indexed token, uint256 amount);
    event TokenUnwrapped(address indexed user, address indexed token, uint256 amount);
    event TokenRegistered(address indexed token, string name, string symbol);
    event TokenAssociated(address indexed user, address indexed token);
    event HTSTransferCompleted(address indexed from, address indexed to, address indexed token, uint256 amount);

    error Unauthorized();
    error TokenNotAuthorized();
    error InsufficientBalance();
    error HTSOperationFailed(int256 responseCode);
    error InvalidAmount();
    error AssociationFailed();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /**
     * @dev Register an HTS token for wrapping
     */
    function registerToken(
        address _htsTokenAddress,
        string memory _name,
        string memory _symbol,
        uint8 _decimals
    ) external onlyOwner {
        tokenConfigs[_htsTokenAddress] = TokenConfig({
            htsTokenAddress: _htsTokenAddress,
            name: _name,
            symbol: _symbol,
            decimals: _decimals,
            isActive: true,
            totalWrapped: 0,
            totalUnwrapped: 0
        });

        authorizedTokens[_htsTokenAddress] = true;
        
        // Associate this contract with the HTS token
        int256 response = HTS.associateToken(address(this), _htsTokenAddress);
        if (response != 22 && response != 24) { // SUCCESS or TOKEN_ALREADY_ASSOCIATED_TO_ACCOUNT
            revert HTSOperationFailed(response);
        }

        emit TokenRegistered(_htsTokenAddress, _name, _symbol);
    }

    /**
     * @dev Wrap HTS tokens (deposit native HTS, get wrapped balance)
     */
    function wrapToken(address _htsToken, uint256 _amount) external returns (uint256) {
        if (!authorizedTokens[_htsToken]) revert TokenNotAuthorized();
        if (_amount == 0) revert InvalidAmount();

        TokenConfig storage config = tokenConfigs[_htsToken];
        if (!config.isActive) revert TokenNotAuthorized();

        // Ensure user is associated with the token
        _ensureAssociation(msg.sender, _htsToken);

        // Transfer HTS tokens from user to this contract
        int256 response = HTS.transferToken(
            _htsToken,
            msg.sender,
            address(this),
            int64(uint64(_amount))
        );

        if (response != 22) revert HTSOperationFailed(response);

        // Update wrapped balances
        wrappedBalances[msg.sender][_htsToken] += _amount;
        config.totalWrapped += _amount;
        totalTokensWrapped += _amount;

        emit TokenWrapped(msg.sender, _htsToken, _amount);
        return _amount;
    }

    /**
     * @dev Unwrap tokens (burn wrapped balance, get back native HTS)
     */
    function unwrapToken(address _htsToken, uint256 _amount) external returns (uint256) {
        if (!authorizedTokens[_htsToken]) revert TokenNotAuthorized();
        if (_amount == 0) revert InvalidAmount();
        if (wrappedBalances[msg.sender][_htsToken] < _amount) revert InsufficientBalance();

        TokenConfig storage config = tokenConfigs[_htsToken];

        // Update wrapped balances
        wrappedBalances[msg.sender][_htsToken] -= _amount;
        config.totalUnwrapped += _amount;
        totalTokensWrapped -= _amount;

        // Ensure user is associated with the token
        _ensureAssociation(msg.sender, _htsToken);

        // Transfer HTS tokens from this contract back to user
        int256 response = HTS.transferToken(
            _htsToken,
            address(this),
            msg.sender,
            int64(uint64(_amount))
        );

        if (response != 22) revert HTSOperationFailed(response);

        emit TokenUnwrapped(msg.sender, _htsToken, _amount);
        return _amount;
    }

    /**
     * @dev Transfer wrapped tokens between users
     */
    function transferWrapped(
        address _htsToken,
        address _to,
        uint256 _amount
    ) external returns (bool) {
        if (!authorizedTokens[_htsToken]) revert TokenNotAuthorized();
        if (_amount == 0) revert InvalidAmount();
        if (wrappedBalances[msg.sender][_htsToken] < _amount) revert InsufficientBalance();

        wrappedBalances[msg.sender][_htsToken] -= _amount;
        wrappedBalances[_to][_htsToken] += _amount;

        return true;
    }

    /**
     * @dev Batch wrap multiple HTS tokens
     */
    function batchWrapTokens(
        address[] calldata _htsTokens,
        uint256[] calldata _amounts
    ) external returns (uint256[] memory) {
        require(_htsTokens.length == _amounts.length, "Array length mismatch");
        
        uint256[] memory wrappedAmounts = new uint256[](_htsTokens.length);
        
        for (uint256 i = 0; i < _htsTokens.length; i++) {
            if (_amounts[i] > 0) {
                wrappedAmounts[i] = this.wrapToken(_htsTokens[i], _amounts[i]);
            }
        }
        
        return wrappedAmounts;
    }

    /**
     * @dev Batch unwrap multiple HTS tokens
     */
    function batchUnwrapTokens(
        address[] calldata _htsTokens,
        uint256[] calldata _amounts
    ) external returns (uint256[] memory) {
        require(_htsTokens.length == _amounts.length, "Array length mismatch");
        
        uint256[] memory unwrappedAmounts = new uint256[](_htsTokens.length);
        
        for (uint256 i = 0; i < _htsTokens.length; i++) {
            if (_amounts[i] > 0) {
                unwrappedAmounts[i] = this.unwrapToken(_htsTokens[i], _amounts[i]);
            }
        }
        
        return unwrappedAmounts;
    }

    /**
     * @dev Ensure user is associated with HTS token
     */
    function _ensureAssociation(address _user, address _htsToken) internal {
        // Try to associate - if already associated, it will return TOKEN_ALREADY_ASSOCIATED
        int256 response = HTS.associateToken(_user, _htsToken);
        
        // 22 = SUCCESS, 24 = TOKEN_ALREADY_ASSOCIATED_TO_ACCOUNT
        if (response != 22 && response != 24) {
            revert AssociationFailed();
        }
        
        emit TokenAssociated(_user, _htsToken);
    }

    /**
     * @dev Associate user with HTS token (must be called before wrap)
     */
    function associateToken(address _htsToken) external {
        if (!authorizedTokens[_htsToken]) revert TokenNotAuthorized();
        _ensureAssociation(msg.sender, _htsToken);
    }

    /**
     * @dev Batch associate multiple tokens
     */
    function batchAssociateTokens(address[] calldata _htsTokens) external {
        for (uint256 i = 0; i < _htsTokens.length; i++) {
            if (authorizedTokens[_htsTokens[i]]) {
                _ensureAssociation(msg.sender, _htsTokens[i]);
            }
        }
    }

    /**
     * @dev Get wrapped balance for a user
     */
    function balanceOf(address _user, address _htsToken) external view returns (uint256) {
        return wrappedBalances[_user][_htsToken];
    }

    /**
     * @dev Get token info from HTS
     */
    function getTokenInfo(address _htsToken) external returns (IHederaTokenService.TokenInfo memory) {
        (int256 responseCode, IHederaTokenService.TokenInfo memory tokenInfo) = HTS.getTokenInfo(_htsToken);
        
        if (responseCode != 22) revert HTSOperationFailed(responseCode);
        
        return tokenInfo;
    }

    /**
     * @dev Get token configuration
     */
    function getTokenConfig(address _htsToken) external view returns (
        string memory name,
        string memory symbol,
        uint8 decimals,
        bool isActive,
        uint256 totalWrapped,
        uint256 totalUnwrapped
    ) {
        TokenConfig memory config = tokenConfigs[_htsToken];
        return (
            config.name,
            config.symbol,
            config.decimals,
            config.isActive,
            config.totalWrapped,
            config.totalUnwrapped
        );
    }

    /**
     * @dev Check allowance for HTS token
     */
    function getAllowance(
        address _htsToken,
        address _owner,
        address _spender
    ) external returns (uint256) {
        (int256 responseCode, uint256 amount) = HTS.allowance(_htsToken, _owner, _spender);
        
        if (responseCode != 22) revert HTSOperationFailed(responseCode);
        
        return amount;
    }

    /**
     * @dev Approve spender for HTS token
     */
    function approveHTS(
        address _htsToken,
        address _spender,
        uint256 _amount
    ) external returns (bool) {
        int256 response = HTS.approve(_htsToken, _spender, _amount);
        
        if (response != 22) revert HTSOperationFailed(response);
        
        return true;
    }

    /**
     * @dev Toggle token active status
     */
    function setTokenStatus(address _htsToken, bool _isActive) external onlyOwner {
        tokenConfigs[_htsToken].isActive = _isActive;
    }

    /**
     * @dev Get wrapper statistics
     */
    function getWrapperStats() external view returns (
        uint256 _totalTokensWrapped,
        uint256 _uniqueTokens
    ) {
        _totalTokensWrapped = totalTokensWrapped;
        // In production, maintain a counter for unique tokens
        _uniqueTokens = 0;
        return (_totalTokensWrapped, _uniqueTokens);
    }

    /**
     * @dev Emergency unwrap for user (owner only)
     */
    function emergencyUnwrap(
        address _user,
        address _htsToken,
        uint256 _amount
    ) external onlyOwner {
        if (wrappedBalances[_user][_htsToken] < _amount) revert InsufficientBalance();

        wrappedBalances[_user][_htsToken] -= _amount;
        tokenConfigs[_htsToken].totalUnwrapped += _amount;
        totalTokensWrapped -= _amount;

        int256 response = HTS.transferToken(
            _htsToken,
            address(this),
            _user,
            int64(uint64(_amount))
        );

        if (response != 22) revert HTSOperationFailed(response);

        emit TokenUnwrapped(_user, _htsToken, _amount);
    }

    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert Unauthorized();
        owner = newOwner;
    }
}

