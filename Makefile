# BuyOnlyToken Makefile
# Convenient commands for development and deployment

.PHONY: help install test deploy

help:
	@echo "Available commands:"
	@echo "  make install       - Install dependencies"
	@echo "  make test          - Run all tests"
	@echo "  make test-gas      - Run tests with gas reporting"
	@echo "  make test-security - Run security tests"
	@echo "  make coverage      - Generate coverage report"
	@echo "  make deploy-base   - Deploy to Base mainnet"
	@echo "  make deploy-bsc    - Deploy to BSC mainnet"
	@echo "  make deploy-test   - Deploy to testnets"
	@echo "  make verify        - Verify contracts on explorer"
	@echo "  make clean         - Clean build artifacts"

# Installation
install:
	npm install
	forge install openzeppelin/openzeppelin-contracts
	forge install uniswap/v3-core
	forge install uniswap/v3-periphery

# Testing
test:
	forge test

test-gas:
	forge test --gas-report

test-security:
	forge test --match-contract SecurityTest -vvv

test-integration:
	forge test --match-contract IntegrationTest -vvv

coverage:
	forge coverage

# Building
build:
	forge build --optimizer-runs 200

clean:
	forge clean
	rm -rf out cache

# Deployment
deploy-base:
	forge script script/Deploy.s.sol:Deploy --rpc-url base --broadcast --verify

deploy-bsc:
	forge script script/Deploy.s.sol:Deploy --rpc-url bsc --broadcast --verify

# VEGA Token Deployment
deploy-vega-base:
	@echo "Deploying VEGA Token to Base Mainnet..."
	forge script script/DeployVEGA.s.sol:DeployVEGA --rpc-url $(BASE_RPC_URL) --broadcast --verify --etherscan-api-key $(BASESCAN_API_KEY) -vvvv

deploy-vega-bsc:
	@echo "Deploying VEGA Token to BSC Mainnet..."
	forge script script/DeployVEGA.s.sol:DeployVEGA --rpc-url $(BSC_RPC_URL) --broadcast --verify --etherscan-api-key $(BSCSCAN_API_KEY) -vvvv

deploy-vega-base-test:
	@echo "Testing VEGA deployment on Base Sepolia..."
	forge script script/DeployVEGA.s.sol:DeployVEGA --rpc-url $(BASE_SEPOLIA_RPC_URL) --broadcast --verify --etherscan-api-key $(BASESCAN_API_KEY) -vvvv

deploy-vega-bsc-test:
	@echo "Testing VEGA deployment on BSC Testnet..."
	forge script script/DeployVEGA.s.sol:DeployVEGA --rpc-url $(BSC_TESTNET_RPC_URL) --broadcast --verify --etherscan-api-key $(BSCSCAN_API_KEY) -vvvv

deploy-base-test:
	forge script script/Deploy.s.sol:Deploy --rpc-url base-sepolia --broadcast --verify

deploy-bsc-test:
	forge script script/Deploy.s.sol:Deploy --rpc-url bsc-testnet --broadcast --verify

deploy-local:
	anvil --fork-url ${BASE_RPC_URL} &
	sleep 5
	forge script script/Deploy.s.sol:Deploy --rpc-url localhost --broadcast

# Liquidity
add-liquidity-base:
	forge script script/AddLiquidity.s.sol:AddLiquidity --rpc-url base --broadcast

add-liquidity-bsc:
	forge script script/AddLiquidity.s.sol:AddLiquidity --rpc-url bsc --broadcast

# Verification
verify-base:
	forge verify-contract --chain base --watch $$(cat deployments/8453_deployment.json | jq -r .token) BuyOnlyToken

verify-bsc:
	forge verify-contract --chain bsc --watch $$(cat deployments/56_deployment.json | jq -r .token) BuyOnlyToken

# Security
slither:
	slither src/ --config-file slither.config.json

mythril:
	myth analyze src/token/BuyOnlyToken.sol

audit:
	@echo "Running security checks..."
	@make slither
	@make test-security
	@echo "Security checks complete. Review AUDIT_CHECKLIST.md"

# Gas optimization
snapshot:
	forge snapshot

gas-report:
	forge test --gas-report > GAS_REPORT.txt
	@echo "Gas report saved to GAS_REPORT.txt"

# Documentation
docs:
	forge doc

# Development
watch:
	forge test --watch

format:
	forge fmt

# Network status
check-base:
	cast chain-id --rpc-url base
	cast gas-price --rpc-url base

check-bsc:
	cast chain-id --rpc-url bsc
	cast gas-price --rpc-url bsc

# Emergency
pause-base:
	cast send $$(cat deployments/8453_deployment.json | jq -r .token) "pause()" --rpc-url base

pause-bsc:
	cast send $$(cat deployments/56_deployment.json | jq -r .token) "pause()" --rpc-url bsc
