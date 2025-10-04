#!/bin/bash

# BuyOnlyToken Project Initialization Script
# Run this script after cloning the repository

echo "======================================"
echo "BuyOnlyToken Project Setup"
echo "======================================"

# Check for required tools
echo "Checking requirements..."

if ! command -v forge &> /dev/null; then
    echo "❌ Foundry not installed. Please install from https://book.getfoundry.sh/getting-started/installation"
    exit 1
fi

if ! command -v node &> /dev/null; then
    echo "❌ Node.js not installed. Please install from https://nodejs.org"
    exit 1
fi

echo "✅ All requirements met"

# Install dependencies
echo "Installing dependencies..."

echo "Installing Foundry libraries..."
forge install openzeppelin/openzeppelin-contracts --no-commit
forge install uniswap/v3-core --no-commit
forge install uniswap/v3-periphery --no-commit

echo "Installing Node packages..."
npm install

# Create required directories
echo "Creating directories..."
mkdir -p deployments
mkdir -p broadcast

# Setup environment
echo "Setting up environment..."
if [ ! -f .env ]; then
    cp .env.example .env
    echo "✅ Created .env file from template"
    echo "⚠️  Please update .env with your configuration"
else
    echo "✅ .env file already exists"
fi

# Build contracts
echo "Building contracts..."
forge build

# Run initial tests
echo "Running tests..."
forge test

echo ""
echo "======================================"
echo "✅ Setup Complete!"
echo "======================================"
echo ""
echo "Next steps:"
echo "1. Update .env with your configuration"
echo "2. Run 'make test' to verify everything works"
echo "3. Run 'make deploy-test' to deploy to testnet"
echo "4. Review DEPLOY_CHECKLIST.md before mainnet"
echo ""
echo "Important files:"
echo "- README.md: Project documentation"
echo "- DEPLOY_CHECKLIST.md: Deployment guide"
echo "- AUDIT_CHECKLIST.md: Security checklist"
echo "- BUYER_DISCLOSURE.md: User warning"
echo ""
echo "Need help? Check the documentation or contact support"
