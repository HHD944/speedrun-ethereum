import { isAddress, parseEther } from "viem";
import { artifacts, deployScript } from "../rocketh/deploy.js";

/**
 * Deploys "Balloons" and "DEX".
 *
 * On localhost, the deployer account is the one that comes with Hardhat, which is already funded.
 *
 * When deploying to live networks (e.g `yarn deploy --network sepolia`), the deployer account
 * should have sufficient balance to pay for the gas fees for contract creation.
 *
 * You can generate a random account with `yarn generate` which will fill DEPLOYER_PRIVATE_KEY_ENCRYPTED
 * in the .env file (used in hardhat.config.ts).
 * Run `yarn account` to check the deployer balance on every network.
 */
export default deployScript(
  async ({ deploy, execute, read, namedAccounts, network }) => {
    const { deployer } = namedAccounts;
    const isLocalNetwork = network.chain.id === 31337;

    const balloons = await deploy("Balloons", {
      account: deployer,
      artifact: artifacts.Balloons,
      args: [],
    });

    const dex = await deploy("DEX", {
      account: deployer,
      artifact: artifacts.DEX,
      args: [balloons.address],
    });

    // Optional BAL distribution to a configured frontend wallet address (avoid hardcoded unknown addresses)
    const frontendAddress = process.env.FRONTEND_ADDRESS;
    if (frontendAddress && isAddress(frontendAddress) && frontendAddress.toLowerCase() !== deployer.toLowerCase()) {
      const frontendBalAmount = parseEther(process.env.FRONTEND_BAL_AMOUNT ?? "10");
      const currentFrontendBal = (await read(balloons, {
        functionName: "balanceOf",
        args: [frontendAddress],
      })) as bigint;
      if (currentFrontendBal === 0n && frontendBalAmount > 0n) {
        console.log(`Transferring ${process.env.FRONTEND_BAL_AMOUNT ?? "10"} BAL to frontend address ${frontendAddress}...`);
        await execute(balloons, {
          functionName: "transfer",
          args: [frontendAddress, frontendBalAmount],
          account: deployer,
        });
      }
    }

    // Initialize DEX liquidity pool if not yet initialized
    const currentLiquidity = (await read(dex, {
      functionName: "totalLiquidity",
    })) as bigint;

    if (currentLiquidity === 0n && process.env.SKIP_DEX_INIT !== "true") {
      const defaultAmount = isLocalNetwork ? "5" : "0.01";
      const ethInitStr = process.env.INITIAL_ETH_LIQUIDITY ?? defaultAmount;
      const balInitStr = process.env.INITIAL_BAL_LIQUIDITY ?? defaultAmount;
      const ethInitAmount = parseEther(ethInitStr);
      const balInitAmount = parseEther(balInitStr);

      console.log(`Approving DEX (${dex.address}) to take ${balInitStr} BAL from deployer...`);
      await execute(balloons, {
        functionName: "approve",
        args: [dex.address, balInitAmount],
        account: deployer,
      });

      console.log(`Initializing DEX with ${ethInitStr} ETH and ${balInitStr} BAL...`);
      await execute(dex, {
        functionName: "init",
        args: [balInitAmount],
        value: ethInitAmount,
        account: deployer,
      });
    } else if (currentLiquidity > 0n) {
      console.log(`DEX already initialized with totalLiquidity = ${currentLiquidity.toString()}`);
    }
  },
  // Tags are useful if you have multiple deploy files and only want to run one of them.
  // e.g. yarn deploy --tags DEX
  { tags: ["Balloons", "DEX"] },
);
