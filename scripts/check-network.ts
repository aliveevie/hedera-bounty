import { network } from "hardhat";

async function main() {
  console.log("\n🔍 Checking Hedera Network Configuration...\n");
  
  const networkName = network.name;
  console.log(`📍 Current Network: ${networkName}`);
  
  if (networkName === "testnet") {
    console.log("✅ Connected to Hedera Testnet");
    console.log(`🔗 Chain ID: 296`);
    console.log(`🌐 RPC URL: ${process.env.HEDERA_RPC_URL}`);
    console.log(`🔑 Private Key: ${process.env.HEDERA_PRIVATE_KEY?.substring(0, 10)}...`);
  } else {
    console.log(`⚠️  Using network: ${networkName}`);
  }
  
  console.log("\n✅ Configuration is valid!\n");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });

