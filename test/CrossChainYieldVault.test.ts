import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { network } from "hardhat";

describe("CrossChainYieldVault", async function () {
  const { viem } = await network.connect();
  const [owner, user1] = await viem.getWalletClients();

  it("Should deploy and set correct owner", async function () {
    const oracleAddr = "0x0000000000000000000000000000000000000001";
    const bridgeAddr = "0x0000000000000000000000000000000000000002";
    const htsService = "0x0000000000000000000000000000000000000167";

    const vault = await viem.deployContract("CrossChainYieldVault", [
      oracleAddr,
      bridgeAddr,
      htsService,
    ]);

    const contractOwner = await vault.read.owner();
    assert.equal(contractOwner.toLowerCase(), owner.account.address.toLowerCase());
  });

  it("Should start with zero total shares and assets", async function () {
    const vault = await viem.deployContract("CrossChainYieldVault", [
      "0x0000000000000000000000000000000000000001",
      "0x0000000000000000000000000000000000000002",
      "0x0000000000000000000000000000000000000167",
    ]);

    const totalShares = await vault.read.totalShares();
    const totalAssets = await vault.read.totalAssets();

    assert.equal(totalShares, 0n);
    assert.equal(totalAssets, 0n);
  });

  it("Should allow owner to add supported tokens", async function () {
    const vault = await viem.deployContract("CrossChainYieldVault", [
      "0x0000000000000000000000000000000000000001",
      "0x0000000000000000000000000000000000000002",
      "0x0000000000000000000000000000000000000167",
    ]);

    const tokenAddress = "0x0000000000000000000000000000000000000010";
    await vault.write.addSupportedToken([tokenAddress, false]);

    const isSupported = await vault.read.supportedTokens([tokenAddress]);
    assert.equal(isSupported, true);
  });

  it("Should allow owner to add strategies", async function () {
    const vault = await viem.deployContract("CrossChainYieldVault", [
      "0x0000000000000000000000000000000000000001",
      "0x0000000000000000000000000000000000000002",
      "0x0000000000000000000000000000000000000167",
    ]);

    await vault.write.addStrategy([
      "0x0000000000000000000000000000000000000020",
      5000n,
      1200n,
      "Ethereum",
    ]);

    const strategy = await vault.read.strategies([0n]);
    assert.equal(strategy[4], true); // isActive
  });

  it("Should allow owner to update fees", async function () {
    const vault = await viem.deployContract("CrossChainYieldVault", [
      "0x0000000000000000000000000000000000000001",
      "0x0000000000000000000000000000000000000002",
      "0x0000000000000000000000000000000000000167",
    ]);

    await vault.write.updateFees([1500n, 200n]);

    const performanceFee = await vault.read.performanceFee();
    assert.equal(performanceFee, 1500n);
  });
});
