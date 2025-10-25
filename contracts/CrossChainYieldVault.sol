// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./MultiOracleAggregator.sol";
import "./interfaces/IHederaTokenService.sol";

/**
 * @title CrossChainYieldVault
 * @dev Main vault contract for cross-chain yield aggregation
 * @notice Users deposit assets, vault optimizes yield across chains
 */
contract CrossChainYieldVault {
    struct UserDeposit {
        uint256 amount;
        uint256 shares;
        uint256 depositTime;
        uint256 lastClaimTime;
        bool isHTS;
    }

    struct VaultStrategy {
        address strategyAddress;
        uint256 allocation;
        uint256 tvl;
        uint256 apy;
        bool isActive;
        string chainName;
    }

    address public owner;
    address public oracleAggregator;
    address public bridgeManager;
    IHederaTokenService public htsService;

    uint256 public totalShares;
    uint256 public totalAssets;
    uint256 public performanceFee = 1000; // 10% in basis points
    uint256 public managementFee = 100;   // 1% annual in basis points
    uint256 public constant FEE_DENOMINATOR = 10000;
    uint256 public constant MIN_DEPOSIT = 1e18; // 1 token minimum
    uint256 public lastRebalance;
    uint256 public rebalanceInterval = 1 days;

    mapping(address => mapping(address => UserDeposit)) public deposits;
    mapping(address => bool) public supportedTokens;
    mapping(address => bool) public isHTSToken;
    mapping(uint256 => VaultStrategy) public strategies;
    mapping(address => uint256) public pendingRewards;
    
    uint256 public strategyCount;
    bool public paused;

    event Deposited(address indexed user, address indexed token, uint256 amount, uint256 shares);
    event Withdrawn(address indexed user, address indexed token, uint256 amount, uint256 shares);
    event Rebalanced(uint256 timestamp, uint256 totalValue);
    event StrategyAdded(uint256 indexed strategyId, address strategy, string chain);
    event StrategyAllocated(uint256 indexed strategyId, uint256 amount);
    event RewardsClaimed(address indexed user, uint256 amount);
    event EmergencyWithdraw(address indexed user, uint256 amount);
    event FeesCollected(uint256 performanceFee, uint256 managementFee);

    error Unauthorized();
    error InsufficientBalance();
    error InvalidAmount();
    error TokenNotSupported();
    error VaultPaused();
    error HTSOperationFailed();
    error RebalanceNotReady();
    error StrategyInactive();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert VaultPaused();
        _;
    }

    constructor(
        address _oracleAggregator,
        address _bridgeManager,
        address _htsService
    ) {
        owner = msg.sender;
        oracleAggregator = _oracleAggregator;
        bridgeManager = _bridgeManager;
        htsService = IHederaTokenService(_htsService);
        lastRebalance = block.timestamp;
    }

    /**
     * @dev Deposit tokens into the vault
     */
    function deposit(address _token, uint256 _amount) external whenNotPaused returns (uint256 shares) {
        if (!supportedTokens[_token]) revert TokenNotSupported();
        if (_amount < MIN_DEPOSIT) revert InvalidAmount();

        UserDeposit storage userDeposit = deposits[msg.sender][_token];

        // Handle HTS token association if needed
        if (isHTSToken[_token]) {
            int256 response = htsService.associateToken(address(this), _token);
            if (response != 22) { // SUCCESS code
                // Try to transfer anyway, association might already exist
            }
        }

        // Calculate shares to mint
        shares = totalShares == 0 ? _amount : (_amount * totalShares) / totalAssets;

        // Transfer tokens from user
        (bool success, ) = _token.call(
            abi.encodeWithSignature("transferFrom(address,address,uint256)", msg.sender, address(this), _amount)
        );
        require(success, "Transfer failed");

        // Update state
        userDeposit.amount += _amount;
        userDeposit.shares += shares;
        userDeposit.depositTime = block.timestamp;
        userDeposit.lastClaimTime = block.timestamp;
        userDeposit.isHTS = isHTSToken[_token];

        totalShares += shares;
        totalAssets += _amount;

        emit Deposited(msg.sender, _token, _amount, shares);
        return shares;
    }

    /**
     * @dev Withdraw tokens from the vault
     */
    function withdraw(address _token, uint256 _shares) external whenNotPaused returns (uint256 amount) {
        UserDeposit storage userDeposit = deposits[msg.sender][_token];
        if (userDeposit.shares < _shares) revert InsufficientBalance();

        // Calculate withdrawal amount
        amount = (_shares * totalAssets) / totalShares;

        // Update state
        userDeposit.amount -= amount;
        userDeposit.shares -= _shares;
        totalShares -= _shares;
        totalAssets -= amount;

        // Transfer tokens to user
        if (isHTSToken[_token]) {
            int256 response = htsService.transferToken(_token, address(this), msg.sender, int64(uint64(amount)));
            if (response != 22) revert HTSOperationFailed();
        } else {
            (bool success, ) = _token.call(
                abi.encodeWithSignature("transfer(address,uint256)", msg.sender, amount)
            );
            require(success, "Transfer failed");
        }

        emit Withdrawn(msg.sender, _token, amount, _shares);
        return amount;
    }

    /**
     * @dev Add a new yield strategy
     */
    function addStrategy(
        address _strategyAddress,
        uint256 _allocation,
        uint256 _apy,
        string memory _chainName
    ) external onlyOwner returns (uint256 strategyId) {
        strategyId = strategyCount++;
        
        strategies[strategyId] = VaultStrategy({
            strategyAddress: _strategyAddress,
            allocation: _allocation,
            tvl: 0,
            apy: _apy,
            isActive: true,
            chainName: _chainName
        });

        emit StrategyAdded(strategyId, _strategyAddress, _chainName);
        return strategyId;
    }

    /**
     * @dev Rebalance assets across strategies based on APY
     */
    function rebalance() external onlyOwner {
        if (block.timestamp < lastRebalance + rebalanceInterval) revert RebalanceNotReady();

        uint256 totalValue = totalAssets;
        uint256[] memory optimalAllocations = _calculateOptimalAllocations();

        for (uint256 i = 0; i < strategyCount; i++) {
            VaultStrategy storage strategy = strategies[i];
            if (!strategy.isActive) continue;

            uint256 targetAllocation = (totalValue * optimalAllocations[i]) / FEE_DENOMINATOR;
            uint256 currentAllocation = strategy.tvl;

            if (targetAllocation > currentAllocation) {
                // Allocate more funds
                uint256 toAllocate = targetAllocation - currentAllocation;
                _allocateToStrategy(i, toAllocate);
            } else if (targetAllocation < currentAllocation) {
                // Deallocate funds
                uint256 toDeallocate = currentAllocation - targetAllocation;
                _deallocateFromStrategy(i, toDeallocate);
            }
        }

        lastRebalance = block.timestamp;
        emit Rebalanced(block.timestamp, totalValue);
    }

    /**
     * @dev Calculate optimal allocations based on APY and risk
     */
    function _calculateOptimalAllocations() internal view returns (uint256[] memory allocations) {
        allocations = new uint256[](strategyCount);
        uint256 totalWeight = 0;

        // Calculate weights based on APY
        for (uint256 i = 0; i < strategyCount; i++) {
            if (strategies[i].isActive) {
                totalWeight += strategies[i].apy;
            }
        }

        // Allocate proportionally to APY
        for (uint256 i = 0; i < strategyCount; i++) {
            if (strategies[i].isActive && totalWeight > 0) {
                allocations[i] = (strategies[i].apy * FEE_DENOMINATOR) / totalWeight;
            }
        }

        return allocations;
    }

    /**
     * @dev Allocate funds to a strategy
     */
    function _allocateToStrategy(uint256 _strategyId, uint256 _amount) internal {
        VaultStrategy storage strategy = strategies[_strategyId];
        if (!strategy.isActive) revert StrategyInactive();

        strategy.tvl += _amount;
        emit StrategyAllocated(_strategyId, _amount);
    }

    /**
     * @dev Deallocate funds from a strategy
     */
    function _deallocateFromStrategy(uint256 _strategyId, uint256 _amount) internal {
        VaultStrategy storage strategy = strategies[_strategyId];
        strategy.tvl -= _amount;
    }

    /**
     * @dev Calculate pending rewards for a user
     */
    function calculateRewards(address _user, address _token) public view returns (uint256 rewards) {
        UserDeposit memory userDeposit = deposits[_user][_token];
        if (userDeposit.shares == 0) return 0;

        uint256 timeElapsed = block.timestamp - userDeposit.lastClaimTime;
        uint256 userValue = (userDeposit.shares * totalAssets) / totalShares;
        
        // Calculate rewards based on average APY across strategies
        uint256 avgAPY = _calculateAverageAPY();
        rewards = (userValue * avgAPY * timeElapsed) / (365 days * FEE_DENOMINATOR);

        // Apply performance fee
        uint256 fee = (rewards * performanceFee) / FEE_DENOMINATOR;
        rewards -= fee;

        return rewards;
    }

    /**
     * @dev Claim accumulated rewards
     */
    function claimRewards(address _token) external whenNotPaused returns (uint256 rewards) {
        rewards = calculateRewards(msg.sender, _token);
        if (rewards == 0) revert InvalidAmount();

        UserDeposit storage userDeposit = deposits[msg.sender][_token];
        userDeposit.lastClaimTime = block.timestamp;

        pendingRewards[msg.sender] += rewards;
        
        emit RewardsClaimed(msg.sender, rewards);
        return rewards;
    }

    /**
     * @dev Calculate average APY across all active strategies
     */
    function _calculateAverageAPY() internal view returns (uint256 avgAPY) {
        uint256 totalAPY = 0;
        uint256 activeStrategies = 0;

        for (uint256 i = 0; i < strategyCount; i++) {
            if (strategies[i].isActive) {
                totalAPY += strategies[i].apy;
                activeStrategies++;
            }
        }

        return activeStrategies > 0 ? totalAPY / activeStrategies : 0;
    }

    /**
     * @dev Emergency withdraw function
     */
    function emergencyWithdraw(address _token) external {
        UserDeposit storage userDeposit = deposits[msg.sender][_token];
        uint256 amount = userDeposit.amount;
        
        if (amount == 0) revert InsufficientBalance();

        // Reset user deposit
        userDeposit.amount = 0;
        totalShares -= userDeposit.shares;
        userDeposit.shares = 0;
        totalAssets -= amount;

        // Transfer tokens
        (bool success, ) = _token.call(
            abi.encodeWithSignature("transfer(address,uint256)", msg.sender, amount)
        );
        require(success, "Transfer failed");

        emit EmergencyWithdraw(msg.sender, amount);
    }

    /**
     * @dev Add supported token
     */
    function addSupportedToken(address _token, bool _isHTS) external onlyOwner {
        supportedTokens[_token] = true;
        isHTSToken[_token] = _isHTS;
    }

    /**
     * @dev Update strategy APY
     */
    function updateStrategyAPY(uint256 _strategyId, uint256 _newAPY) external onlyOwner {
        strategies[_strategyId].apy = _newAPY;
    }

    /**
     * @dev Toggle strategy active status
     */
    function setStrategyStatus(uint256 _strategyId, bool _isActive) external onlyOwner {
        strategies[_strategyId].isActive = _isActive;
    }

    /**
     * @dev Update fees
     */
    function updateFees(uint256 _performanceFee, uint256 _managementFee) external onlyOwner {
        require(_performanceFee <= 2000, "Fee too high"); // Max 20%
        require(_managementFee <= 500, "Fee too high");   // Max 5%
        performanceFee = _performanceFee;
        managementFee = _managementFee;
    }

    /**
     * @dev Pause/unpause vault
     */
    function setPaused(bool _paused) external onlyOwner {
        paused = _paused;
    }

    /**
     * @dev Get user's total value
     */
    function getUserTotalValue(address _user, address _token) external view returns (uint256) {
        UserDeposit memory userDeposit = deposits[_user][_token];
        if (userDeposit.shares == 0) return 0;
        return (userDeposit.shares * totalAssets) / totalShares;
    }

    /**
     * @dev Get vault statistics
     */
    function getVaultStats() external view returns (
        uint256 _totalAssets,
        uint256 _totalShares,
        uint256 _avgAPY,
        uint256 _activeStrategies
    ) {
        _totalAssets = totalAssets;
        _totalShares = totalShares;
        _avgAPY = _calculateAverageAPY();
        
        for (uint256 i = 0; i < strategyCount; i++) {
            if (strategies[i].isActive) {
                _activeStrategies++;
            }
        }
    }

    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert Unauthorized();
        owner = newOwner;
    }
}

