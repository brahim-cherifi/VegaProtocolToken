// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IDodoPMM
 * @notice Simplified DODO PMM interface for price initialization
 */
interface IDodoPMM {
    function initializePMM(
        address maintainer,
        address baseToken,
        address quoteToken,
        uint256 lpFeeRate,
        uint256 mtFeeRate,
        uint256 i,
        uint256 k
    ) external;
    
    function reset(
        address newMaintainer,
        uint256 newLpFeeRate,
        uint256 newMtFeeRate,
        uint256 newI,
        uint256 newK
    ) external;
    
    function depositBase(uint256 amount) external returns (uint256);
    function depositQuote(uint256 amount) external returns (uint256);
    function withdrawBase(uint256 amount) external returns (uint256);
    function withdrawQuote(uint256 amount) external returns (uint256);
    
    function sellBase(address to) external returns (uint256);
    function sellQuote(address to) external returns (uint256);
    
    function flashLoan(
        uint256 baseAmount,
        uint256 quoteAmount,
        address assetTo,
        bytes calldata data
    ) external;
    
    function getExpectedTarget() external view returns (uint256 baseTarget, uint256 quoteTarget);
    function getOraclePrice() external view returns (uint256);
    function getMidPrice() external view returns (uint256);
    
    event Deposit(
        address indexed payer,
        address indexed receiver,
        bool isBaseToken,
        uint256 amount,
        uint256 lpTokenAmount
    );
    
    event Withdraw(
        address indexed payer,
        address indexed receiver,
        bool isBaseToken,
        uint256 amount,
        uint256 lpTokenAmount
    );
    
    event SellBaseToken(address indexed seller, uint256 payBase, uint256 receiveQuote);
    event SellQuoteToken(address indexed seller, uint256 payQuote, uint256 receiveBase);
}

/**
 * @title IDODOFactory
 * @notice Interface for DODO Factory to create PMM pairs
 */
interface IDODOFactory {
    function createDODOPrivatePool(
        address baseToken,
        address quoteToken,
        uint256 baseInAmount,
        uint256 quoteInAmount,
        uint256 lpFeeRate,
        uint256 i,
        uint256 k,
        bool isOpenTWAP
    ) external returns (address newPrivatePool);
    
    function getDODOPool(
        address baseToken,
        address quoteToken
    ) external view returns (address[] memory pools);
}

/**
 * @title IDODOProxy
 * @notice Interface for DODO Proxy for advanced operations
 */
interface IDODOProxy {
    function createDODOPrivatePool(
        address baseToken,
        address quoteToken,
        uint256 baseInAmount,
        uint256 quoteInAmount,
        uint256 lpFeeRate,
        uint256 i,
        uint256 k,
        bool isOpenTWAP,
        uint256 deadline
    ) external returns (address newPrivatePool);
    
    function resetDODOPrivatePool(
        address pool,
        uint256[] memory paramList,
        uint256[] memory amountList,
        uint8 flag,
        uint256 minBaseReserve,
        uint256 minQuoteReserve,
        uint256 deadline
    ) external;
}
