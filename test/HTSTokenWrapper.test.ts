import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { network } from "hardhat";

describe("HTSTokenWrapper", async function () {
  const { viem } = await network.connect();
  const [owner, user1] = await viem.getWalletClients();

  it("Should set the correct owner", async function () {
    const wrapper = await viem.deployContract("HTSTokenWrapper", []);

    const contractOwner = await wrapper.read.owner();
    assert.equal(contractOwner.toLowerCase(), owner.account.address.toLowerCase());
  });

  it("Should set the HTS address", async function () {
    const wrapper = await viem.deployContract("HTSTokenWrapper", []);

    const htsAddress = await wrapper.read.HTS();
    assert.equal(htsAddress.toLowerCase(), "0x0000000000000000000000000000000000000167");
  });

  it("Should return correct initial stats", async function () {
    const wrapper = await viem.deployContract("HTSTokenWrapper", []);

    const stats = await wrapper.read.getWrapperStats();
    assert.equal(stats[0], 0n); // totalTokensWrapped
    assert.equal(stats[1], 0n); // uniqueTokens
  });
});
