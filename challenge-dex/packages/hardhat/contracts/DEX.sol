// SPDX-License-Identifier: MIT
pragma solidity 0.8.20; //Do not change the solidity version as it negatively impacts submission grading

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract DEX {
    /////////////////
    /// Errors //////
    /////////////////

    error DexAlreadyInitialized();
    error TokenTransferFailed();
    error InvalidEthAmount();
    error InvalidTokenAmount();
    error InsufficientTokenBalance(uint256 available, uint256 required);
    error InsufficientTokenAllowance(uint256 available, uint256 required);
    error EthTransferFailed(address to, uint256 amount);
    error InsufficientLiquidity(uint256 available, uint256 required);

    //////////////////////
    /// State Variables //
    //////////////////////

    IERC20 public immutable token;
    uint256 public totalLiquidity;
    mapping(address => uint256) public liquidity;

    ////////////////
    /// Events /////
    ////////////////

    event EthToTokenSwap(address swapper, uint256 tokenOutput, uint256 ethInput);
    event TokenToEthSwap(address swapper, uint256 tokensInput, uint256 ethOutput);
    event LiquidityProvided(address liquidityProvider, uint256 liquidityMinted, uint256 ethInput, uint256 tokensInput);
    event LiquidityRemoved(address liquidityRemover, uint256 liquidityWithdrawn, uint256 tokensOutput, uint256 ethOutput);

    ///////////////////
    /// Constructor ///
    ///////////////////

    constructor(address tokenAddr) {
        token = IERC20(tokenAddr);
    }

    ///////////////////
    /// Functions /////
    ///////////////////

    function init(uint256 tokens) public payable returns (uint256 initialLiquidity) {
        if (totalLiquidity != 0) revert DexAlreadyInitialized();
        if (msg.value == 0) revert InvalidEthAmount();
        if (tokens == 0) revert InvalidTokenAmount();

        uint256 userBalance = token.balanceOf(msg.sender);
        if (userBalance < tokens) revert InsufficientTokenBalance(userBalance, tokens);

        uint256 userAllowance = token.allowance(msg.sender, address(this));
        if (userAllowance < tokens) revert InsufficientTokenAllowance(userAllowance, tokens);

        totalLiquidity = address(this).balance;
        liquidity[msg.sender] = totalLiquidity;

        bool success = token.transferFrom(msg.sender, address(this), tokens);
        if (!success) revert TokenTransferFailed();

        return totalLiquidity;
    }

    function price(uint256 xInput, uint256 xReserves, uint256 yReserves) public pure returns (uint256 yOutput) {
        if (xInput == 0 || xReserves == 0 || yReserves == 0) {
            return 0;
        }
        uint256 xInputWithFee = xInput * 997;
        uint256 numerator = xInputWithFee * yReserves;
        uint256 denominator = (xReserves * 1000) + xInputWithFee;
        return numerator / denominator;
    }

    function getLiquidity(address lp) public view returns (uint256 lpLiquidity) {
        return liquidity[lp];
    }

    function ethToToken() public payable returns (uint256 tokenOutput) {
        if (msg.value == 0) revert InvalidEthAmount();

        uint256 ethReserve = address(this).balance - msg.value;
        uint256 tokenReserve = token.balanceOf(address(this));
        if (ethReserve == 0 || tokenReserve == 0) revert InsufficientLiquidity(0, msg.value);

        tokenOutput = price(msg.value, ethReserve, tokenReserve);
        if (tokenOutput == 0 || tokenOutput >= tokenReserve) {
            revert InsufficientLiquidity(tokenReserve, tokenOutput);
        }

        bool success = token.transfer(msg.sender, tokenOutput);
        if (!success) revert TokenTransferFailed();

        emit EthToTokenSwap(msg.sender, tokenOutput, msg.value);
        return tokenOutput;
    }

    function tokenToEth(uint256 tokenInput) public returns (uint256 ethOutput) {
        if (tokenInput == 0) revert InvalidTokenAmount();

        uint256 userBalance = token.balanceOf(msg.sender);
        if (userBalance < tokenInput) revert InsufficientTokenBalance(userBalance, tokenInput);

        uint256 userAllowance = token.allowance(msg.sender, address(this));
        if (userAllowance < tokenInput) revert InsufficientTokenAllowance(userAllowance, tokenInput);

        uint256 tokenReserve = token.balanceOf(address(this));
        uint256 ethReserve = address(this).balance;
        if (tokenReserve == 0 || ethReserve == 0) revert InsufficientLiquidity(0, tokenInput);

        ethOutput = price(tokenInput, tokenReserve, ethReserve);
        if (ethOutput == 0 || ethOutput >= ethReserve) {
            revert InsufficientLiquidity(ethReserve, ethOutput);
        }

        bool tokenSuccess = token.transferFrom(msg.sender, address(this), tokenInput);
        if (!tokenSuccess) revert TokenTransferFailed();

        (bool sent, ) = payable(msg.sender).call{ value: ethOutput }("");
        if (!sent) revert EthTransferFailed(msg.sender, ethOutput);

        emit TokenToEthSwap(msg.sender, tokenInput, ethOutput);
        return ethOutput;
    }

    function deposit() public payable returns (uint256 tokensDeposited) {
        if (msg.value == 0) revert InvalidEthAmount();

        uint256 ethReserve = address(this).balance - msg.value;
        uint256 tokenReserve = token.balanceOf(address(this));
        if (totalLiquidity == 0 || ethReserve == 0) revert InsufficientLiquidity(totalLiquidity, msg.value);

        uint256 tokenDeposit = ((msg.value * tokenReserve) / ethReserve) + 1;

        uint256 userBalance = token.balanceOf(msg.sender);
        if (userBalance < tokenDeposit) revert InsufficientTokenBalance(userBalance, tokenDeposit);

        uint256 userAllowance = token.allowance(msg.sender, address(this));
        if (userAllowance < tokenDeposit) revert InsufficientTokenAllowance(userAllowance, tokenDeposit);

        uint256 liquidityMinted = (msg.value * totalLiquidity) / ethReserve;
        liquidity[msg.sender] += liquidityMinted;
        totalLiquidity += liquidityMinted;

        bool success = token.transferFrom(msg.sender, address(this), tokenDeposit);
        if (!success) revert TokenTransferFailed();

        emit LiquidityProvided(msg.sender, liquidityMinted, msg.value, tokenDeposit);
        return tokenDeposit;
    }

    function withdraw(uint256 amount) public returns (uint256 ethAmount, uint256 tokenAmount) {
        if (amount == 0) revert InvalidEthAmount();

        uint256 userLiquidity = liquidity[msg.sender];
        if (userLiquidity < amount) revert InsufficientLiquidity(userLiquidity, amount);

        uint256 ethReserve = address(this).balance;
        uint256 tokenReserve = token.balanceOf(address(this));

        ethAmount = (amount * ethReserve) / totalLiquidity;
        tokenAmount = (amount * tokenReserve) / totalLiquidity;

        liquidity[msg.sender] = userLiquidity - amount;
        totalLiquidity -= amount;

        (bool sent, ) = payable(msg.sender).call{ value: ethAmount }("");
        if (!sent) revert EthTransferFailed(msg.sender, ethAmount);

        bool tokenSuccess = token.transfer(msg.sender, tokenAmount);
        if (!tokenSuccess) revert TokenTransferFailed();

        emit LiquidityRemoved(msg.sender, amount, tokenAmount, ethAmount);
        return (ethAmount, tokenAmount);
    }
}

