import 'dotenv/config';
import { createPublicClient, http, formatEther } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';

const customHederaTestnet = {
  id: 296,
  name: 'Hedera Testnet',
  nativeCurrency: { name: 'HBAR', symbol: 'HBAR', decimals: 18 },
  rpcUrls: {
    default: { http: [process.env.HEDERA_RPC_URL || 'https://testnet.hashio.io/api'] },
    public: { http: [process.env.HEDERA_RPC_URL || 'https://testnet.hashio.io/api'] },
  },
};

async function main() {
  console.log('\n🔍 Checking Hedera Account Balance...\n');

  const privateKey = process.env.HEDERA_PRIVATE_KEY as `0x${string}`;
  if (!privateKey) {
    console.error('❌ Error: HEDERA_PRIVATE_KEY not found in environment');
    console.log('\nPlease set your private key in .env file:');
    console.log('HEDERA_PRIVATE_KEY=0x...\n');
    process.exit(1);
  }

  const account = privateKeyToAccount(privateKey);
  
  const publicClient = createPublicClient({
    chain: customHederaTestnet,
    transport: http(),
  });

  try {
    console.log(`📍 Account Address: ${account.address}`);
    
    const balance = await publicClient.getBalance({ address: account.address });
    const balanceInHBAR = formatEther(balance);
    
    console.log(`💰 Balance: ${balanceInHBAR} HBAR`);
    
    if (balance === 0n) {
      console.log('\n⚠️  Warning: Account has zero balance!');
      console.log('Please fund your account from the faucet:');
      console.log('🚰 https://portal.hedera.com/faucet\n');
    } else if (balance < BigInt('50000000000000000000')) { // Less than 50 HBAR
      console.log('\n⚠️  Warning: Low balance!');
      console.log('Consider funding your account for deployment:');
      console.log('🚰 https://portal.hedera.com/faucet\n');
    } else {
      console.log('\n✅ Balance is sufficient for deployment!\n');
    }

    // Check network
    const blockNumber = await publicClient.getBlockNumber();
    console.log(`🔗 Connected to Hedera Testnet`);
    console.log(`📦 Latest Block: ${blockNumber}`);
    
    console.log('\n✅ Connection successful!\n');

  } catch (error) {
    console.error('\n❌ Error connecting to Hedera:', error);
    console.log('\nPossible issues:');
    console.log('1. Check your RPC URL');
    console.log('2. Verify your private key format');
    console.log('3. Ensure internet connection\n');
    process.exit(1);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });

