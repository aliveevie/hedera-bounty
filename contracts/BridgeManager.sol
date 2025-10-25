// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title BridgeManager
 * @dev Manages cross-chain transfers via Chainlink CCIP and LayerZero
 * @notice Enables seamless asset movement across multiple chains
 */
contract BridgeManager {
    struct BridgeConfig {
        address bridgeAddress;
        uint64 chainSelector;  // For CCIP
        uint16 layerZeroChainId;
        bool isActive;
        uint256 minAmount;
        uint256 maxAmount;
        uint256 bridgeFee;
    }

    struct BridgeRequest {
        address user;
        address token;
        uint256 amount;
        uint256 destinationChain;
        uint256 timestamp;
        bool completed;
        bytes32 txHash;
    }

    address public owner;
    address public vault;
    address public ccipRouter;
    address public layerZeroEndpoint;

    mapping(uint256 => BridgeConfig) public bridgeConfigs;
    mapping(bytes32 => BridgeRequest) public bridgeRequests;
    mapping(address => bool) public authorizedBridges;
    mapping(address => uint256) public bridgeVolume;
    
    uint256 public totalBridgeVolume;
    uint256 public requestCount;

    event BridgeConfigured(uint256 indexed chainId, address bridge, uint64 ccipSelector, uint16 lzChainId);
    event BridgeRequested(bytes32 indexed requestId, address indexed user, uint256 amount, uint256 destinationChain);
    event BridgeCompleted(bytes32 indexed requestId, bytes32 txHash);
    event BridgeFailed(bytes32 indexed requestId, string reason);
    event BridgeStatusChanged(uint256 indexed chainId, bool isActive);

    error Unauthorized();
    error BridgeInactive();
    error InvalidAmount();
    error InsufficientFee();
    error BridgeNotSupported();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    modifier onlyVault() {
        if (msg.sender != vault && msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(address _ccipRouter, address _layerZeroEndpoint) {
        owner = msg.sender;
        ccipRouter = _ccipRouter;
        layerZeroEndpoint = _layerZeroEndpoint;
    }

    /**
     * @dev Configure bridge for a specific chain
     */
    function configureBridge(
        uint256 _chainId,
        address _bridgeAddress,
        uint64 _ccipSelector,
        uint16 _lzChainId,
        uint256 _minAmount,
        uint256 _maxAmount,
        uint256 _bridgeFee
    ) external onlyOwner {
        bridgeConfigs[_chainId] = BridgeConfig({
            bridgeAddress: _bridgeAddress,
            chainSelector: _ccipSelector,
            layerZeroChainId: _lzChainId,
            isActive: true,
            minAmount: _minAmount,
            maxAmount: _maxAmount,
            bridgeFee: _bridgeFee
        });

        authorizedBridges[_bridgeAddress] = true;
        emit BridgeConfigured(_chainId, _bridgeAddress, _ccipSelector, _lzChainId);
    }

    /**
     * @dev Initiate cross-chain transfer via CCIP
     */
    function bridgeViaCCIP(
        address _token,
        uint256 _amount,
        uint256 _destinationChain,
        address _receiver
    ) external payable onlyVault returns (bytes32 requestId) {
        BridgeConfig memory config = bridgeConfigs[_destinationChain];
        if (!config.isActive) revert BridgeInactive();
        if (_amount < config.minAmount || _amount > config.maxAmount) revert InvalidAmount();
        if (msg.value < config.bridgeFee) revert InsufficientFee();

        // Generate request ID
        requestId = keccak256(abi.encodePacked(msg.sender, _token, _amount, block.timestamp, requestCount++));

        // Store request
        bridgeRequests[requestId] = BridgeRequest({
            user: msg.sender,
            token: _token,
            amount: _amount,
            destinationChain: _destinationChain,
            timestamp: block.timestamp,
            completed: false,
            txHash: bytes32(0)
        });

        // In production, this would call actual CCIP router
        // For demo purposes, we simulate the bridge
        _simulateCCIPTransfer(_token, _amount, _destinationChain, _receiver, requestId);

        bridgeVolume[_token] += _amount;
        totalBridgeVolume += _amount;

        emit BridgeRequested(requestId, msg.sender, _amount, _destinationChain);
        return requestId;
    }

    /**
     * @dev Initiate cross-chain transfer via LayerZero
     */
    function bridgeViaLayerZero(
        address _token,
        uint256 _amount,
        uint256 _destinationChain,
        address _receiver
    ) external payable onlyVault returns (bytes32 requestId) {
        BridgeConfig memory config = bridgeConfigs[_destinationChain];
        if (!config.isActive) revert BridgeInactive();
        if (_amount < config.minAmount || _amount > config.maxAmount) revert InvalidAmount();
        if (msg.value < config.bridgeFee) revert InsufficientFee();

        // Generate request ID
        requestId = keccak256(abi.encodePacked(msg.sender, _token, _amount, block.timestamp, requestCount++));

        // Store request
        bridgeRequests[requestId] = BridgeRequest({
            user: msg.sender,
            token: _token,
            amount: _amount,
            destinationChain: _destinationChain,
            timestamp: block.timestamp,
            completed: false,
            txHash: bytes32(0)
        });

        // In production, this would call actual LayerZero endpoint
        _simulateLayerZeroTransfer(_token, _amount, _destinationChain, _receiver, requestId);

        bridgeVolume[_token] += _amount;
        totalBridgeVolume += _amount;

        emit BridgeRequested(requestId, msg.sender, _amount, _destinationChain);
        return requestId;
    }

    /**
     * @dev Simulate CCIP transfer (in production, this calls actual CCIP router)
     */
    function _simulateCCIPTransfer(
        address _token,
        uint256 _amount,
        uint256 _destinationChain,
        address _receiver,
        bytes32 _requestId
    ) internal {
        // In production implementation:
        // 1. Approve CCIP router to spend tokens
        // 2. Build CCIP message with destination chain selector
        // 3. Call ccipSend function
        // 4. Handle fees and return message ID
        
        // For demo, we mark as completed
        bytes32 txHash = keccak256(abi.encodePacked(_token, _amount, _destinationChain, _receiver));
        bridgeRequests[_requestId].completed = true;
        bridgeRequests[_requestId].txHash = txHash;
        
        emit BridgeCompleted(_requestId, txHash);
    }

    /**
     * @dev Simulate LayerZero transfer (in production, this calls actual LZ endpoint)
     */
    function _simulateLayerZeroTransfer(
        address _token,
        uint256 _amount,
        uint256 _destinationChain,
        address _receiver,
        bytes32 _requestId
    ) internal {
        // In production implementation:
        // 1. Encode the payload
        // 2. Call LayerZero endpoint's send function
        // 3. Handle adapter parameters and fees
        // 4. Return nonce
        
        // For demo, we mark as completed
        bytes32 txHash = keccak256(abi.encodePacked(_token, _amount, _destinationChain, _receiver));
        bridgeRequests[_requestId].completed = true;
        bridgeRequests[_requestId].txHash = txHash;
        
        emit BridgeCompleted(_requestId, txHash);
    }

    /**
     * @dev Receive cross-chain message from CCIP
     */
    function ccipReceive(
        bytes32 /* _messageId */,
        address _token,
        uint256 _amount,
        address _receiver
    ) external {
        if (!authorizedBridges[msg.sender]) revert Unauthorized();
        
        // Transfer tokens to receiver
        (bool success, ) = _token.call(
            abi.encodeWithSignature("transfer(address,uint256)", _receiver, _amount)
        );
        require(success, "Transfer failed");
    }

    /**
     * @dev Receive cross-chain message from LayerZero
     */
    function lzReceive(
        uint16 /* _srcChainId */,
        bytes memory /* _srcAddress */,
        uint64 /* _nonce */,
        bytes memory _payload
    ) external {
        if (msg.sender != layerZeroEndpoint) revert Unauthorized();
        
        // Decode payload and process
        (address token, uint256 amount, address receiver) = abi.decode(_payload, (address, uint256, address));
        
        // Transfer tokens to receiver
        (bool success, ) = token.call(
            abi.encodeWithSignature("transfer(address,uint256)", receiver, amount)
        );
        require(success, "Transfer failed");
    }

    /**
     * @dev Estimate bridge fees for a transfer
     */
    function estimateBridgeFee(
        uint256 _destinationChain,
        uint256 _amount
    ) external view returns (uint256 ccipFee, uint256 layerZeroFee) {
        BridgeConfig memory config = bridgeConfigs[_destinationChain];
        
        // Base fee + dynamic fee based on amount
        ccipFee = config.bridgeFee + (_amount * 10) / 10000; // 0.1%
        layerZeroFee = config.bridgeFee + (_amount * 15) / 10000; // 0.15%
        
        return (ccipFee, layerZeroFee);
    }

    /**
     * @dev Get bridge request status
     */
    function getBridgeStatus(bytes32 _requestId) external view returns (
        bool completed,
        bytes32 txHash,
        uint256 timestamp
    ) {
        BridgeRequest memory request = bridgeRequests[_requestId];
        return (request.completed, request.txHash, request.timestamp);
    }

    /**
     * @dev Get supported destination chains
     */
    function getSupportedChains() external pure returns (uint256[] memory chains) {
        // In production, maintain a dynamic list
        // For demo, return hardcoded common chains
        chains = new uint256[](5);
        chains[0] = 1; // Ethereum
        chains[1] = 137; // Polygon
        chains[2] = 42161; // Arbitrum
        chains[3] = 10; // Optimism
        chains[4] = 295; // Hedera
        return chains;
    }

    /**
     * @dev Toggle bridge status for a chain
     */
    function setBridgeStatus(uint256 _chainId, bool _isActive) external onlyOwner {
        bridgeConfigs[_chainId].isActive = _isActive;
        emit BridgeStatusChanged(_chainId, _isActive);
    }

    /**
     * @dev Update bridge fee
     */
    function updateBridgeFee(uint256 _chainId, uint256 _newFee) external onlyOwner {
        bridgeConfigs[_chainId].bridgeFee = _newFee;
    }

    /**
     * @dev Set vault address
     */
    function setVault(address _vault) external onlyOwner {
        vault = _vault;
    }

    /**
     * @dev Withdraw accumulated bridge fees
     */
    function withdrawFees(address payable _recipient) external onlyOwner {
        uint256 balance = address(this).balance;
        (bool success, ) = _recipient.call{value: balance}("");
        require(success, "Withdrawal failed");
    }

    /**
     * @dev Emergency withdrawal of stuck tokens
     */
    function emergencyWithdraw(address _token, uint256 _amount) external onlyOwner {
        (bool success, ) = _token.call(
            abi.encodeWithSignature("transfer(address,uint256)", owner, _amount)
        );
        require(success, "Transfer failed");
    }

    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert Unauthorized();
        owner = newOwner;
    }

    /**
     * @dev Receive ETH for bridge fees
     */
    receive() external payable {}
}

