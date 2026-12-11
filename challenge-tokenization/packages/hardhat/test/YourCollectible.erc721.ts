import { network } from "hardhat";
import { expect } from "chai";
import type { YourCollectible } from "../types/ethers-contracts/index.js";

describe("YourCollectible ERC-721 functionality", function () {
  let myContract: YourCollectible;
  let ethers: Awaited<ReturnType<typeof network.create>>["ethers"];

  beforeEach(async function () {
    ({ ethers } = await network.create());
    const factory = await ethers.getContractFactory("YourCollectible");
    myContract = (await factory.deploy()) as YourCollectible;
  });

  it("Should mint an item with correct ownerOf, balanceOf, and tokenURI", async function () {
    const [owner] = await ethers.getSigners();
    const ipfsHash = "QmfVMAmNM1kDEBYrC2TPzQDoCRFH6F5tE1e9Mr4FkkR5Xr";

    await myContract.mintItem(owner.address, ipfsHash);

    expect(await myContract.ownerOf(1n)).to.equal(owner.address);
    expect(await myContract.balanceOf(owner.address)).to.equal(1n);
    expect(await myContract.tokenURI(1n)).to.equal(`https://ipfs.io/ipfs/${ipfsHash}`);
  });

  it("Should transfer an NFT via transferFrom", async function () {
    const [owner, recipient] = await ethers.getSigners();

    await myContract.mintItem(owner.address, "QmHashTransferFrom");
    await myContract.transferFrom(owner.address, recipient.address, 1n);

    expect(await myContract.ownerOf(1n)).to.equal(recipient.address);
    expect(await myContract.balanceOf(owner.address)).to.equal(0n);
    expect(await myContract.balanceOf(recipient.address)).to.equal(1n);
  });

  it("Should transfer an NFT via safeTransferFrom", async function () {
    const [owner, recipient] = await ethers.getSigners();

    await myContract.mintItem(owner.address, "QmHashSafeTransferFrom");
    await myContract["safeTransferFrom(address,address,uint256)"](owner.address, recipient.address, 1n);

    expect(await myContract.ownerOf(1n)).to.equal(recipient.address);
    expect(await myContract.balanceOf(owner.address)).to.equal(0n);
    expect(await myContract.balanceOf(recipient.address)).to.equal(1n);
  });
});
