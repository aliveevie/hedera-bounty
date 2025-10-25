import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { network } from "hardhat";

describe("MultiOracleAggregator", async function () {
  const { viem } = await network.connect();
  const [owner, user1] = await viem.getWalletClients();

  it("Should set the correct owner", async function () {
    const pythOracle = "0x0000000000000000000000000000000000000001";
    const supraOracle = "0x0000000000000000000000000000000000000002";

    const oracle = await viem.deployContract("MultiOracleAggregator", [
      pythOracle,
      supraOracle,
    ]);

    const contractOwner = await oracle.read.owner();
    assert.equal(contractOwner.toLowerCase(), owner.account.address.toLowerCase());
  });

  it("Should set the correct oracle addresses", async function () {
    const pythOracle = "0x0000000000000000000000000000000000000001";
    const supraOracle = "0x0000000000000000000000000000000000000002";

    const oracle = await viem.deployContract("MultiOracleAggregator", [
      pythOracle,
      supraOracle,
    ]);

    const pythAddr = await oracle.read.pythOracle();
    const supraAddr = await oracle.read.supraOracle();
    
    assert.equal(pythAddr.toLowerCase(), pythOracle.toLowerCase());
    assert.equal(supraAddr.toLowerCase(), supraOracle.toLowerCase());
  });

  it("Should allow owner to configure oracle", async function () {
    const pythOracle = "0x0000000000000000000000000000000000000001";
    const supraOracle = "0x0000000000000000000000000000000000000002";

    const oracle = await viem.deployContract("MultiOracleAggregator", [
      pythOracle,
      supraOracle,
    ]);

    const chainlinkFeed = "0x0000000000000000000000000000000000000003";
    const pythPriceId = "0x0000000000000000000000000000000000000000000000000000000000000001";

    await oracle.write.configureOracle([
      "HBAR/USD",
      chainlinkFeed,
      pythPriceId,
      1,
      8,
    ]);

    const config = await oracle.read.oracleConfigs(["HBAR/USD"]);
    assert.equal(config[0].toLowerCase(), chainlinkFeed.toLowerCase());
    assert.equal(config[4], true); // isActive
  });

  it("Should allow owner to toggle oracle status", async function () {
    const pythOracle = "0x0000000000000000000000000000000000000001";
    const supraOracle = "0x0000000000000000000000000000000000000002";

    const oracle = await viem.deployContract("MultiOracleAggregator", [
      pythOracle,
      supraOracle,
    ]);

    await oracle.write.configureOracle([
      "HBAR/USD",
      "0x0000000000000000000000000000000000000003",
      "0x0000000000000000000000000000000000000000000000000000000000000001",
      1,
      8,
    ]);

    await oracle.write.setOracleStatus(["HBAR/USD", false]);

    const config = await oracle.read.oracleConfigs(["HBAR/USD"]);
    assert.equal(config[4], false); // isActive
  });
});
