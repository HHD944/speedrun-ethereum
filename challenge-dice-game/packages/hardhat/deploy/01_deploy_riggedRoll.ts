import { artifacts, deployScript } from "../rocketh/deploy.js";

export default deployScript(
  async env => {
    const { deployer } = env.namedAccounts;
    const diceGame = env.get("DiceGame");
    const diceGameAddress = diceGame.address;

    const riggedRoll = await env.deploy("RiggedRoll", {
      account: deployer,
      artifact: artifacts.RiggedRoll,
      args: [diceGameAddress],
    });

    const frontendAddress = process.env.FRONTEND_ADDRESS?.trim();
    if (frontendAddress && frontendAddress.toLowerCase() !== deployer.toLowerCase()) {
      try {
        await env.execute(riggedRoll, {
          functionName: "transferOwnership",
          args: [frontendAddress as `0x${string}`],
          account: deployer,
        });
      } catch (err) {
        console.log(err);
      }
    }
  },
  { tags: ["RiggedRoll"], dependencies: ["DiceGame"] },
);
