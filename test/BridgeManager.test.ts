import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { network } from "hardhat";
import { parseEther } from "viem";

describe("BridgeManager", async function () {
  const { viem } = await network.connect();
  const [owner, user1] = await viem.getWalletClients();
  const publicClient = await viem.getPublicClient();

  describe("Deployment", async function () {
    it("Should set the correct owner", async function () {
      const ccipRouter = "0x0000000000000000000000000000000000000001";
      const lzEndpoint = "0x0000000000000000000000000000000000000002";

      const bridgeManager = await viem.deployContract("BridgeManager", [
        ccipRouter,
        lzEndpoint,
      ]);

      const contractOwner = await bridgeManager.read.owner();
      assert.equal(contractOwner.toLowerCase(), owner.account.address.toLowerCase());
    });

    it("Should set the correct bridge addresses", async function () {
      const ccipRouter = "0x0000000000000000000000000000000000000001";
      const lzEndpoint = "0x0000000000000000000000000000000000000002";

      const bridgeManager = await viem.deployContract("BridgeManager", [
        ccipRouter,
        lzEndpoint,
      ]);

      const ccipAddr = await bridgeManager.read.ccipRouter();
      const lzAddr = await bridgeManager.read.layerZeroEndpoint();

      assert.equal(ccipAddr.toLowerCase(), ccipRouter.toLowerCase());
      assert.equal(lzAddr.toLowerCase(), lzEndpoint.toLowerCase());
    });

    it("Should allow owner to configure bridge", async function () {
      const ccipRouter = "0x0000000000000000000000000000000000000001";
      const lzEndpoint = "0x0000000000000000000000000000000000000002";

      const bridgeManager = await viem.deployContract("BridgeManager", [
        ccipRouter,
        lzEndpoint,
      ]);

      const chainId = 137n; // Polygon
      const bridgeAddress = "0x0000000000000000000000000000000000000003";

      await bridgeManager.write.configureBridge([
        chainId,
        bridgeAddress,
        1n,
        109,
        parseEther("10"),
        parseEther("10000"),
        parseEther("0.01"),
      ]);

      const config = await bridgeManager.read.bridgeConfigs([chainId]);
      assert.equal(config[0].toLowerCase(), bridgeAddress.toLowerCase());
      assert.equal(config[3], true); // isActive
    });

    it("Should return supported chains", async function () {
      const ccipRouter = "0x0000000000000000000000000000000000000001";
      const lzEndpoint = "0x0000000000000000000000000000000000000002";

      const bridgeManager = await viem.deployContract("BridgeManager", [
        ccipRouter,
        lzEndpoint,
      ]);

      const chains = await bridgeManager.read.getSupportedChains();

      assert.equal(chains.length, 5);
      assert.equal(chains[0], 1n); // Ethereum
      assert.equal(chains[4], 295n); // Hedera
    });
  });
});

