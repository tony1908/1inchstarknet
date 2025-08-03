#!/bin/bash

# Deploy contracts to your running devnet using starkli
# This is the most reliable way to deploy to starknet-devnet

set -e

echo "🚀 Deploying 1inch Fusion+ Contracts to Devnet"
echo "==============================================="
echo ""

# Check if we're in the right directory
if [[ ! -f "Scarb.toml" ]]; then
    echo "❌ Please run this script from the starknettest directory"
    exit 1
fi

# Check if starkli is installed
STARKLI_BIN=""
if command -v starkli &> /dev/null; then
    STARKLI_BIN="starkli"
elif [ -f "$HOME/.starkli/bin/starkli" ]; then
    STARKLI_BIN="$HOME/.starkli/bin/starkli"
else
    echo "❌ starkli not found!"
    echo "📥 Install with: curl -L https://get.starkli.sh | sh"
    echo "   Then restart your terminal and try again"
    exit 1
fi

echo "✅ Using starkli: $STARKLI_BIN"

# Configuration from your devnet
DEVNET_URL="http://127.0.0.1:5050"
DEPLOYER_ADDRESS="0x076308982814e9f71938c2d26b2655379192f23ef721c2f32549a89af7b4127c"
DEPLOYER_PRIVATE_KEY="0x000000000000000000000000000000003c43dc44d58a7250f8c38ff12caa4687"

echo "📡 Devnet URL: $DEVNET_URL"
echo "👤 Deployer: $DEPLOYER_ADDRESS"
echo ""

# Check if devnet is running
echo "🔍 Checking if devnet is running..."
if ! curl -s "$DEVNET_URL/is_alive" >/dev/null 2>&1; then
    echo "❌ Devnet is not running!"
    echo "💡 Start it in another terminal with: starknet-devnet"
    exit 1
fi
echo "✅ Devnet is running"
echo ""

# Build contracts first
echo "🔨 Building contracts..."
scarb build || {
    echo "❌ Build failed!"
    exit 1
}
echo "✅ Contracts built successfully"
echo ""

# Create deployment results file
echo "📝 Initializing deployment results..."
cat > deployed_contracts.json << EOF
{
  "network": "starknet-devnet",
  "devnet_url": "$DEVNET_URL",
  "deployer_address": "$DEPLOYER_ADDRESS",
  "deployer_private_key": "$DEPLOYER_PRIVATE_KEY",
  "eth_token_address": "0x49D36570D4E46F48E99674BD3FCC84644DDD6B96F7C741B1562B82F9E004DC7",
  "strk_token_address": "0x4718F5A0FC34CC1AF16A1CDEE98FFB20C31F5CD61D6AB07201858F4287C938D",
  "deployed_contracts": {},
  "accounts": [
    {
      "address": "0x076308982814e9f71938c2d26b2655379192f23ef721c2f32549a89af7b4127c",
      "private_key": "0x000000000000000000000000000000003c43dc44d58a7250f8c38ff12caa4687"
    },
    {
      "address": "0x0410b0149e64fba6d8d3e409808c45f298b3543d4666d3354fcbfbedfb8ec40e",
      "private_key": "0x000000000000000000000000000000003b4c742b8f80cc569fd2175b6e675f77"
    },
    {
      "address": "0x027cd5bdd1bd56fe6cd3637392e6d4a32d4163c440b43bdda5d7b83a569a41fb",
      "private_key": "0x000000000000000000000000000000000dafa08db7ac36c9448f17ba31fab94d"
    }
  ]
}
EOF

echo "📦 Starting contract deployment..."
echo ""

# Function to deploy a contract
deploy_contract() {
    local contract_name=$1
    local contract_file=$2
    local constructor_args=$3
    
    echo "🔨 Deploying $contract_name..."
    
    # Check if contract file exists
    if [[ ! -f "target/dev/$contract_file" ]]; then
        echo "   ❌ Contract file not found: target/dev/$contract_file"
        return 1
    fi
    
    # Declare the contract
    echo "   📤 Declaring $contract_name..."
    declare_output=$($STARKLI_BIN declare "target/dev/$contract_file" \
        --rpc "$DEVNET_URL" \
        --private-key "$DEPLOYER_PRIVATE_KEY" \
        --account "$DEPLOYER_ADDRESS" 2>&1)
    
    if [[ $? -ne 0 ]]; then
        # Check if already declared
        if echo "$declare_output" | grep -q "already declared"; then
            echo "   ℹ️  Contract already declared, extracting class hash..."
            class_hash=$(echo "$declare_output" | grep -o "0x[0-9a-fA-F]*" | head -1)
        else
            echo "   ❌ Failed to declare $contract_name:"
            echo "$declare_output"
            return 1
        fi
    else
        # Extract class hash from successful declaration
        class_hash=$(echo "$declare_output" | grep -o "0x[0-9a-fA-F]*" | head -1)
    fi
    
    if [[ -z "$class_hash" ]]; then
        echo "   ❌ Could not extract class hash for $contract_name"
        return 1
    fi
    
    echo "   ✅ $contract_name declared with class hash: $class_hash"
    
    # Deploy the contract
    echo "   🚀 Deploying $contract_name..."
    
    if [[ -n "$constructor_args" ]]; then
        deploy_cmd="$STARKLI_BIN deploy $class_hash $constructor_args --rpc $DEVNET_URL --private-key $DEPLOYER_PRIVATE_KEY --account $DEPLOYER_ADDRESS"
    else
        deploy_cmd="$STARKLI_BIN deploy $class_hash --rpc $DEVNET_URL --private-key $DEPLOYER_PRIVATE_KEY --account $DEPLOYER_ADDRESS"
    fi
    
    deploy_output=$(eval $deploy_cmd 2>&1)
    
    if [[ $? -ne 0 ]]; then
        echo "   ❌ Failed to deploy $contract_name:"
        echo "$deploy_output"
        return 1
    fi
    
    # Extract contract address
    contract_address=$(echo "$deploy_output" | grep -o "0x[0-9a-fA-F]*" | tail -1)
    
    if [[ -z "$contract_address" ]]; then
        echo "   ❌ Could not extract contract address for $contract_name"
        return 1
    fi
    
    echo "   ✅ $contract_name deployed!"
    echo "      Address: $contract_address"
    echo "      Class Hash: $class_hash"
    
    # Update deployment file
    python3 << EOF
import json
with open('deployed_contracts.json', 'r') as f:
    data = json.load(f)
data['deployed_contracts']['$contract_name'] = {
    'address': '$contract_address',
    'class_hash': '$class_hash'
}
with open('deployed_contracts.json', 'w') as f:
    json.dump(data, f, indent=2)
EOF
    
    echo ""
    return 0
}

# Deploy contracts in order (simplified without constructors for initial test)
echo "📦 Deploying TestToken..."
deploy_contract "TestToken" "fusion_plus_starknet_TestToken.contract_class.json" "\"TestUSDC\" \"TUSDC\" 18 1000000000000000000000000 $DEPLOYER_ADDRESS"

echo "📦 Deploying EscrowSrc..."
deploy_contract "EscrowSrc" "fusion_plus_starknet_EscrowSrc.contract_class.json" "3600"

echo "📦 Deploying EscrowDst..."
deploy_contract "EscrowDst" "fusion_plus_starknet_EscrowDst.contract_class.json" "3600"

echo "📦 Deploying EscrowFactory..."
deploy_contract "EscrowFactory" "fusion_plus_starknet_EscrowFactory.contract_class.json" "$DEPLOYER_ADDRESS 0x1234 0x5678"

echo "📦 Deploying Resolver..."
deploy_contract "Resolver" "fusion_plus_starknet_Resolver.contract_class.json" "$DEPLOYER_ADDRESS"

# Summary
echo "🎉 Deployment Complete!"
echo "======================="
echo ""

if [[ -f "deployed_contracts.json" ]]; then
    echo "✅ Contract addresses saved to deployed_contracts.json"
    echo ""
    echo "📋 Deployed contracts:"
    python3 << 'EOF'
import json
try:
    with open('deployed_contracts.json', 'r') as f:
        data = json.load(f)
    
    contracts = data.get('deployed_contracts', {})
    if contracts:
        for name, info in contracts.items():
            print(f"   📦 {name:<12}: {info['address']}")
    else:
        print("   ❌ No contracts deployed successfully")
        
    print(f"\n📡 Devnet URL: {data['devnet_url']}")
    print(f"💰 ETH Token: {data['eth_token_address']}")
    print(f"💎 STRK Token: {data['strk_token_address']}")
    
except Exception as e:
    print(f"Error reading deployment results: {e}")
EOF
else
    echo "❌ No deployment results file found"
fi

echo ""
echo "🚀 Ready for testing!"
echo "   Run: python3 test_real_interactions.py"
echo ""
echo "💡 To check contract status:"
echo "   $STARKLI_BIN call <CONTRACT_ADDRESS> <FUNCTION> --rpc $DEVNET_URL"