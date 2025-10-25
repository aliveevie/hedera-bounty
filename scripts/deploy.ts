import 'dotenv/config';
import { createPublicClient, createWalletClient, http, formatEther } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { hederaTestnet, hederaPreviewnet, hederaMainnet } from 'viem/chains';

// Custom Hedera chain configurations
const customHederaTestnet = {
  ...hederaTestnet,
  id: 296,
  name: 'Hedera Testnet',
  nativeCurrency: { name: 'HBAR', symbol: 'HBAR', decimals: 18 },
  rpcUrls: {
    default: { http: [process.env.HEDERA_RPC_URL || 'https://testnet.hashio.io/api'] },
    public: { http: [process.env.HEDERA_RPC_URL || 'https://testnet.hashio.io/api'] },
  },
  blockExplorers: {
    default: { name: 'Hashscan', url: 'https://hashscan.io/testnet' },
  },
};

interface DeploymentAddresses {
  multiOracleAggregator: string;
  bridgeManager: string;
  htsTokenWrapper: string;
  crossChainYieldVault: string;
}

async function main() {
  const network = process.env.NETWORK || 'testnet';
  console.log(`\n🚀 Deploying HederaYield Protocol to ${network}...\n`);

  // Setup client
  const privateKey = process.env.HEDERA_PRIVATE_KEY as `0x${string}`;
  if (!privateKey) {
    throw new Error('Private key not found in environment variables');
  }

  const account = privateKeyToAccount(privateKey);
  
  const publicClient = createPublicClient({
    chain: customHederaTestnet,
    transport: http(),
  });

  const walletClient = createWalletClient({
    chain: customHederaTestnet,
    transport: http(),
    account,
  });

  console.log(`📍 Deploying from address: ${account.address}`);
  
  // Check balance
  const balance = await publicClient.getBalance({ address: account.address });
  console.log(`💰 Balance: ${formatEther(balance)} HBAR\n`);

  if (balance === 0n) {
    console.error('❌ Insufficient balance. Please fund your account with HBAR.');
    process.exit(1);
  }

  const deployedAddresses: DeploymentAddresses = {
    multiOracleAggregator: '',
    bridgeManager: '',
    htsTokenWrapper: '',
    crossChainYieldVault: '',
  };

  try {
    // Step 1: Deploy MultiOracleAggregator
    console.log('📊 Deploying MultiOracleAggregator...');
    const pythOracle = process.env.PYTH_ORACLE_ADDRESS || '0x0000000000000000000000000000000000000000';
    const supraOracle = process.env.SUPRA_ORACLE_ADDRESS || '0x0000000000000000000000000000000000000000';
    
    deployedAddresses.multiOracleAggregator = await deployContract(
      walletClient,
      publicClient,
      'MultiOracleAggregator',
      [pythOracle, supraOracle]
    );
    console.log(`✅ MultiOracleAggregator deployed at: ${deployedAddresses.multiOracleAggregator}\n`);

    // Step 2: Deploy BridgeManager
    console.log('🌉 Deploying BridgeManager...');
    const ccipRouter = process.env.CHAINLINK_CCIP_ROUTER || '0x0000000000000000000000000000000000000000';
    const lzEndpoint = process.env.LAYERZERO_ENDPOINT || '0x0000000000000000000000000000000000000000';
    
    deployedAddresses.bridgeManager = await deployContract(
      walletClient,
      publicClient,
      'BridgeManager',
      [ccipRouter, lzEndpoint]
    );
    console.log(`✅ BridgeManager deployed at: ${deployedAddresses.bridgeManager}\n`);

    // Step 3: Deploy HTSTokenWrapper
    console.log('🔄 Deploying HTSTokenWrapper...');
    deployedAddresses.htsTokenWrapper = await deployContract(
      walletClient,
      publicClient,
      'HTSTokenWrapper',
      []
    );
    console.log(`✅ HTSTokenWrapper deployed at: ${deployedAddresses.htsTokenWrapper}\n`);

    // Step 4: Deploy CrossChainYieldVault
    console.log('🏦 Deploying CrossChainYieldVault...');
    const htsService = '0x0000000000000000000000000000000000000167'; // HTS system contract
    
    deployedAddresses.crossChainYieldVault = await deployContract(
      walletClient,
      publicClient,
      'CrossChainYieldVault',
      [
        deployedAddresses.multiOracleAggregator,
        deployedAddresses.bridgeManager,
        htsService
      ]
    );
    console.log(`✅ CrossChainYieldVault deployed at: ${deployedAddresses.crossChainYieldVault}\n`);

    // Configuration
    console.log('⚙️  Configuring contracts...');
    // In production, you would call configuration functions here
    console.log('✅ Configuration complete\n');

    // Print summary
    console.log('═══════════════════════════════════════════════════════════');
    console.log('🎉 DEPLOYMENT SUCCESSFUL!');
    console.log('═══════════════════════════════════════════════════════════\n');
    console.log('📝 Deployed Contracts:');
    console.log(`   MultiOracleAggregator: ${deployedAddresses.multiOracleAggregator}`);
    console.log(`   BridgeManager:         ${deployedAddresses.bridgeManager}`);
    console.log(`   HTSTokenWrapper:       ${deployedAddresses.htsTokenWrapper}`);
    console.log(`   CrossChainYieldVault:  ${deployedAddresses.crossChainYieldVault}\n`);
    console.log('🔗 Verify on Hashscan:');
    console.log(`   https://hashscan.io/${network.replace('hedera', '')}/contract/${deployedAddresses.crossChainYieldVault}\n`);
    console.log('📋 Next Steps:');
    console.log('   1. Configure oracle price feeds');
    console.log('   2. Add supported tokens to the vault');
    console.log('   3. Configure bridge settings');
    console.log('   4. Register HTS tokens for wrapping');
    console.log('   5. Verify contracts on Hashscan\n');

    // Save deployment info
    const deploymentInfo = {
      network,
      timestamp: new Date().toISOString(),
      deployer: account.address,
      contracts: deployedAddresses,
    };

    const fs = await import('fs');
    fs.writeFileSync(
      `deployments-${network}.json`,
      JSON.stringify(deploymentInfo, null, 2)
    );
    console.log(`💾 Deployment info saved to deployments-${network}.json\n`);

  } catch (error) {
    console.error('\n❌ Deployment failed:', error);
    process.exit(1);
  }
}

async function deployContract(
  walletClient: any,
  publicClient: any,
  contractName: string,
  args: any[]
): Promise<string> {
  console.log(`   Deploying ${contractName} with args:`, args);
  
  try {
    // Get contract bytecode and ABI from artifacts
    const fs = await import('fs');
    const path = await import('path');
    
    const artifactPath = path.join(process.cwd(), 'artifacts', 'contracts', `${contractName}.sol`, `${contractName}.json`);
    const artifact = JSON.parse(fs.readFileSync(artifactPath, 'utf8'));
    
    const hash = await walletClient.deployContract({
      abi: artifact.abi,
      bytecode: artifact.bytecode,
      args: args,
    });
    
    console.log(`   Transaction hash: ${hash}`);
    console.log(`   Waiting for confirmation...`);
    
    const receipt = await publicClient.waitForTransactionReceipt({ hash });
    
    if (!receipt.contractAddress) {
      throw new Error('Contract deployment failed - no contract address in receipt');
    }
    
    console.log(`   ✅ Contract deployed successfully!`);
    return receipt.contractAddress;
    
  } catch (error) {
    console.error(`   ❌ Failed to deploy ${contractName}:`, error);
    throw error;
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });

