// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Nonces.sol";
import "../utils/AntiBot.sol";
import "./extensions/TokenMisc.sol";

/**
 * @title BuyOnlyToken
 * @notice Advanced ERC-20 token with buy-only mechanics, fees, anti-bot, and extensive features
 * @dev WARNING: This token can block sells, which may be perceived as a honeypot. Full disclosure required.
 */
contract BuyOnlyToken is 
    ERC20, 
    ERC20Permit, 
    ERC20Votes, 
    Pausable, 
    AccessControl, 
    ReentrancyGuard,
    AntiBot,
    TokenMisc 
{
    // ============ Roles ============
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    
    // ============ State Variables ============
    bool public sellAllowed;
    uint256 public immutable maxSupply;
    uint256 public launchBlock;
    uint256 public launchTimestamp;
    
    // Liquidity pools tracking
    mapping(address => bool) public isLiquidityPool;
    mapping(address => bool) public isExemptFromFees;
    mapping(address => bool) public isExemptFromLimits;
    mapping(address => bool) public isBlacklisted;
    mapping(address => bool) public isWhitelisted;
    
    // Fee configuration
    uint256 public buyFee;
    uint256 public sellFee;
    uint256 public constant FEE_DENOMINATOR = 10000;
    uint256 public constant MAX_FEE = 2000; // 20% max fee
    
    // Fee distribution
    address public treasuryAddress;
    address public buybackAddress;
    uint256 public treasuryShare = 5000; // 50%
    uint256 public buybackShare = 3000;  // 30%
    uint256 public burnShare = 2000;     // 20%
    
    // Transaction limits
    uint256 public maxTransactionAmount;
    uint256 public maxWalletAmount;
    
    // Accumulated fees
    uint256 public totalFeesCollected;
    uint256 public totalTokensBurned;
    
    // ============ Events ============
    event SellAllowedUpdated(bool allowed);
    event LiquidityPoolUpdated(address pool, bool isPool);
    event FeesUpdated(uint256 buyFee, uint256 sellFee);
    event FeeAddressesUpdated(address treasury, address buyback);
    event FeeSharesUpdated(uint256 treasuryShare, uint256 buybackShare, uint256 burnShare);
    event ExemptionUpdated(address account, bool exemptFees, bool exemptLimits);
    event BlacklistUpdated(address account, bool blacklisted);
    event WhitelistUpdated(address account, bool whitelisted);
    event LimitsUpdated(uint256 maxTx, uint256 maxWallet);
    event FeesCollected(uint256 amount, uint256 toTreasury, uint256 toBuyback, uint256 toBurn);
    event TokenLaunched(uint256 block, uint256 timestamp);
    
    // ============ Constructor ============
    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _totalSupply,
        address _owner,
        address _treasury,
        address _buyback
    ) 
        ERC20(_name, _symbol) 
        ERC20Permit(_name)
        Ownable(_owner)
    {
        require(_totalSupply > 0, "Invalid supply");
        require(_owner != address(0), "Invalid owner");
        require(_treasury != address(0), "Invalid treasury");
        require(_buyback != address(0), "Invalid buyback");
        
        maxSupply = _totalSupply;
        treasuryAddress = _treasury;
        buybackAddress = _buyback;
        
        // Default fees (3% buy, 5% sell)
        buyFee = 300;
        sellFee = 500;
        
        // Default limits (1% max tx, 2% max wallet)
        maxTransactionAmount = (_totalSupply * 100) / FEE_DENOMINATOR;
        maxWalletAmount = (_totalSupply * 200) / FEE_DENOMINATOR;
        
        // Setup roles
        _grantRole(DEFAULT_ADMIN_ROLE, _owner);
        _grantRole(ADMIN_ROLE, _owner);
        _grantRole(OPERATOR_ROLE, _owner);
        _grantRole(MINTER_ROLE, _owner);
        _grantRole(PAUSER_ROLE, _owner);
        
        // Mint initial supply
        _mint(_owner, _totalSupply);
        
        // Setup exemptions
        isExemptFromFees[_owner] = true;
        isExemptFromFees[address(this)] = true;
        isExemptFromFees[_treasury] = true;
        isExemptFromFees[_buyback] = true;
        
        isExemptFromLimits[_owner] = true;
        isExemptFromLimits[address(this)] = true;
        isExemptFromLimits[_treasury] = true;
        isExemptFromLimits[_buyback] = true;
        
        emit TokenLaunched(block.number, block.timestamp);
    }
    
    // ============ Admin Functions ============
    
    /**
     * @notice Enable or disable selling
     * @param _allowed Whether selling is allowed
     */
    function setSellAllowed(bool _allowed) external onlyRole(ADMIN_ROLE) {
        sellAllowed = _allowed;
        emit SellAllowedUpdated(_allowed);
    }
    
    /**
     * @notice Mark an address as liquidity pool
     * @param _pool Address to mark
     * @param _isPool Whether it's a pool
     */
    function setLiquidityPool(address _pool, bool _isPool) external onlyRole(OPERATOR_ROLE) {
        require(_pool != address(0), "Invalid pool");
        isLiquidityPool[_pool] = _isPool;
        emit LiquidityPoolUpdated(_pool, _isPool);
    }
    
    /**
     * @notice Update buy and sell fees
     * @param _buyFee New buy fee
     * @param _sellFee New sell fee
     */
    function setFees(uint256 _buyFee, uint256 _sellFee) external onlyRole(ADMIN_ROLE) {
        require(_buyFee <= MAX_FEE && _sellFee <= MAX_FEE, "Fees too high");
        buyFee = _buyFee;
        sellFee = _sellFee;
        emit FeesUpdated(_buyFee, _sellFee);
    }
    
    /**
     * @notice Update fee recipient addresses
     * @param _treasury New treasury address
     * @param _buyback New buyback address
     */
    function setFeeAddresses(address _treasury, address _buyback) external onlyRole(ADMIN_ROLE) {
        require(_treasury != address(0) && _buyback != address(0), "Invalid address");
        treasuryAddress = _treasury;
        buybackAddress = _buyback;
        emit FeeAddressesUpdated(_treasury, _buyback);
    }
    
    /**
     * @notice Update fee distribution shares
     * @param _treasuryShare Treasury percentage (in basis points)
     * @param _buybackShare Buyback percentage
     * @param _burnShare Burn percentage
     */
    function setFeeShares(
        uint256 _treasuryShare,
        uint256 _buybackShare,
        uint256 _burnShare
    ) external onlyRole(ADMIN_ROLE) {
        require(_treasuryShare + _buybackShare + _burnShare == FEE_DENOMINATOR, "Invalid shares");
        treasuryShare = _treasuryShare;
        buybackShare = _buybackShare;
        burnShare = _burnShare;
        emit FeeSharesUpdated(_treasuryShare, _buybackShare, _burnShare);
    }
    
    /**
     * @notice Set fee and limit exemptions
     * @param _account Account to update
     * @param _exemptFees Exempt from fees
     * @param _exemptLimits Exempt from limits
     */
    function setExemptions(
        address _account,
        bool _exemptFees,
        bool _exemptLimits
    ) external onlyRole(OPERATOR_ROLE) {
        isExemptFromFees[_account] = _exemptFees;
        isExemptFromLimits[_account] = _exemptLimits;
        emit ExemptionUpdated(_account, _exemptFees, _exemptLimits);
    }
    
    /**
     * @notice Update blacklist status
     * @param _account Account to update
     * @param _blacklisted Whether to blacklist
     */
    function setBlacklisted(address _account, bool _blacklisted) external onlyRole(OPERATOR_ROLE) {
        isBlacklisted[_account] = _blacklisted;
        emit BlacklistUpdated(_account, _blacklisted);
    }
    
    /**
     * @notice Update whitelist status
     * @param _account Account to update
     * @param _whitelisted Whether to whitelist
     */
    function setWhitelisted(address _account, bool _whitelisted) external onlyRole(OPERATOR_ROLE) {
        isWhitelisted[_account] = _whitelisted;
        emit WhitelistUpdated(_account, _whitelisted);
    }
    
    /**
     * @notice Update transaction limits
     * @param _maxTx Max transaction amount
     * @param _maxWallet Max wallet amount
     */
    function setLimits(uint256 _maxTx, uint256 _maxWallet) external onlyRole(ADMIN_ROLE) {
        require(_maxTx >= totalSupply() / 1000, "Max tx too low"); // Min 0.1%
        require(_maxWallet >= totalSupply() / 500, "Max wallet too low"); // Min 0.2%
        maxTransactionAmount = _maxTx;
        maxWalletAmount = _maxWallet;
        emit LimitsUpdated(_maxTx, _maxWallet);
    }
    
    /**
     * @notice Launch trading and enable anti-bot
     */
    function launch() external onlyRole(ADMIN_ROLE) {
        require(launchBlock == 0, "Already launched");
        launchBlock = block.number;
        launchTimestamp = block.timestamp;
        _enableAntiBot();
    }
    
    /**
     * @notice Get past votes at specific block
     */
    function getPastVotes(address account, uint256 blockNumber) 
        public 
        view 
        override 
        returns (uint256) 
    {
        return super.getPastVotes(account, blockNumber);
    }
    
    /**
     * @notice Pause token transfers
     */
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }
    
    /**
     * @notice Unpause token transfers
     */
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }
    
    // ============ Transfer Logic ============
    
    function _update(
        address from,
        address to,
        uint256 amount
    ) internal override(ERC20, ERC20Votes) {
        // Check paused state
        require(!paused(), "Pausable: paused");
        
        if (from != address(0) && to != address(0)) {
            // This is a transfer
            require(amount > 0, "Zero amount");
            
            // Blacklist check
            require(!isBlacklisted[from] && !isBlacklisted[to], "Blacklisted");
            
            // Anti-bot check
            if (_isAntiBotEnabled()) {
                _antiBotCheck(from, to, amount);
            }
            
            // Buy-only mechanism
            bool isSell = isLiquidityPool[to];
            bool isBuy = isLiquidityPool[from];
            
            if (isSell && !sellAllowed) {
                require(isWhitelisted[from] || hasRole(OPERATOR_ROLE, from), "Selling not allowed");
            }
            
            // Limits check
            if (!isExemptFromLimits[from] && !isExemptFromLimits[to]) {
                require(amount <= maxTransactionAmount, "Exceeds max tx");
                
                if (!isLiquidityPool[to]) {
                    require(
                        balanceOf(to) + amount <= maxWalletAmount,
                        "Exceeds max wallet"
                    );
                }
            }
            
            // Calculate and apply fees
            uint256 feeAmount = 0;
            if (!isExemptFromFees[from] && !isExemptFromFees[to]) {
                if (isBuy) {
                    feeAmount = (amount * buyFee) / FEE_DENOMINATOR;
                } else if (isSell) {
                    feeAmount = (amount * sellFee) / FEE_DENOMINATOR;
                }
            }
            
            if (feeAmount > 0) {
                // Process fees before the main transfer
                uint256 toTreasury = (feeAmount * treasuryShare) / FEE_DENOMINATOR;
                uint256 toBuyback = (feeAmount * buybackShare) / FEE_DENOMINATOR;
                uint256 toBurn = feeAmount - toTreasury - toBuyback;
                
                totalFeesCollected += feeAmount;
                
                if (toTreasury > 0) {
                    super._update(from, treasuryAddress, toTreasury);
                }
                
                if (toBuyback > 0) {
                    super._update(from, buybackAddress, toBuyback);
                }
                
                if (toBurn > 0) {
                    super._update(from, address(0), toBurn); // Burn
                    totalTokensBurned += toBurn;
                }
                
                // Reduce amount by fee
                amount = amount - feeAmount;
                
                emit FeesCollected(feeAmount, toTreasury, toBuyback, toBurn);
            }
        }
        
        super._update(from, to, amount);
    }
    
    
    // ============ View Functions ============
    
    /**
     * @notice Check if trading is launched
     */
    function isLaunched() external view returns (bool) {
        return launchBlock > 0;
    }
    
    /**
     * @notice Get circulating supply (total - burned)
     */
    function circulatingSupply() external view returns (uint256) {
        return totalSupply();
    }
    
    // ============ Overrides ============
    
    function nonces(address owner) public view virtual override(ERC20Permit, Nonces) returns (uint256) {
        return super.nonces(owner);
    }
}
