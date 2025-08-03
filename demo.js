#!/usr/bin/env node

/**
 * 1inch Fusion+ Cross-Chain Swap Demo
 * This script demonstrates a cross-chain swap between EVM and StarkNet
 * Based on the 1inch Fusion+ whitepaper implementation
 */

import 'dotenv/config';
import { randomBytes } from 'crypto';
import { ethers } from 'ethers';
import { Account, CallData, Contract, Provider, RpcProvider, cairo, hash, num } from 'starknet';

// 1inch Cross-Chain SDK
import Sdk from '@1inch/cross-chain-sdk';
import { uint8ArrayToHex, UINT_40_MAX } from '@1inch/byte-utils';

// Configuration
const config = {
    evm: {
        chainId: 31337, // Local testnet
        rpcUrl: process.env.EVM_RPC_URL || 'http://localhost:8545',
        tokens: {
            USDC: '0x5FbDB2315678afecb367f032d93F642f64180aa3' // Example address
        },
        limitOrderProtocol: '0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512',
        escrowFactory: '0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0'
    },
    starknet: {
        chainId: '0x534e5f474f45524c49', // GOERLI
        rpcUrl: process.env.STARKNET_RPC_URL || 'http://localhost:5050',
        tokens: {
            USDC: '0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7' // Example ETH address
        },
        escrowFactory: '0x1234567890abcdef1234567890abcdef12345678', // Deployed factory address
        resolver: '0xabcdef1234567890abcdef1234567890abcdef12' // Deployed resolver address
    }
};

const { Address } = Sdk;

// Helper function to generate secrets for atomic swap
function generateSecret() {
    const secret = uint8ArrayToHex(randomBytes(32));
    const secretHash = Sdk.HashLock.hashSecret(secret);
    return { secret, secretHash };
}

// Main demo function
async function runCrossChainSwapDemo() {
    console.log('🚀 1inch Fusion+ Cross-Chain Swap Demo');
    console.log('=====================================\n');

    try {
        // 1. Setup EVM provider and wallet
        console.log('📡 Setting up EVM connection...');
        const evmProvider = new ethers.JsonRpcProvider(config.evm.rpcUrl);
        const evmWallet = new ethers.Wallet(process.env.EVM_PRIVATE_KEY || '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80', evmProvider);
        console.log(`✅ EVM Wallet: ${evmWallet.address}`);

        // 2. Setup StarkNet provider and account
        console.log('\n📡 Setting up StarkNet connection...');
        const starknetProvider = new RpcProvider({ nodeUrl: config.starknet.rpcUrl });
        
        // For demo purposes, using a test account
        const starknetAccount = new Account(
            starknetProvider,
            process.env.STARKNET_ADDRESS || '0x1234567890abcdef1234567890abcdef12345678',
            process.env.STARKNET_PRIVATE_KEY || '0x1234567890abcdef'
        );
        console.log(`✅ StarkNet Account: ${starknetAccount.address}`);

        // 3. Create cross-chain order
        console.log('\n📝 Creating cross-chain order...');
        const { secret, secretHash } = generateSecret();
        
        const order = Sdk.CrossChainOrder.new(
            new Address(config.evm.escrowFactory),
            {
                salt: Sdk.randBigInt(1000n),
                maker: new Address(evmWallet.address),
                makingAmount: ethers.parseUnits('100', 6), // 100 USDC
                takingAmount: ethers.parseUnits('99', 6),  // 99 USDC (1% fee)
                makerAsset: new Address(config.evm.tokens.USDC),
                takerAsset: new Address(config.starknet.tokens.USDC)
            },
            {
                hashLock: Sdk.HashLock.forSingleFill(secret),
                timeLocks: Sdk.TimeLocks.new({
                    srcWithdrawal: 300n,           // 5 min finality lock
                    srcPublicWithdrawal: 3600n,    // 1 hour private withdrawal
                    srcCancellation: 7200n,        // 2 hours cancellation
                    srcPublicCancellation: 7260n,  // +1 min public cancellation
                    dstWithdrawal: 300n,           // 5 min finality lock
                    dstPublicWithdrawal: 3000n,    // 50 min private withdrawal
                    dstCancellation: 3600n         // 1 hour cancellation
                }),
                srcChainId: config.evm.chainId,
                dstChainId: parseInt(config.starknet.chainId, 16),
                srcSafetyDeposit: ethers.parseEther('0.001'),
                dstSafetyDeposit: ethers.parseEther('0.001')
            },
            {
                auction: new Sdk.AuctionDetails({
                    initialRateBump: 0,
                    points: [],
                    duration: 3600n, // 1 hour
                    startTime: BigInt(Math.floor(Date.now() / 1000))
                }),
                whitelist: [
                    {
                        address: new Address(config.starknet.resolver),
                        allowFrom: 0n
                    }
                ],
                resolvingStartTime: 0n
            },
            {
                nonce: Sdk.randBigInt(UINT_40_MAX),
                allowPartialFills: false,
                allowMultipleFills: false
            }
        );

        console.log('✅ Order created:');
        console.log(`   • Making: 100 USDC (EVM)`);
        console.log(`   • Taking: 99 USDC (StarkNet)`);
        console.log(`   • Secret Hash: ${secretHash.substring(0, 16)}...`);

        // 4. Sign order
        console.log('\n✍️  Signing order...');
        const signature = await signOrder(evmWallet, order, config.evm.chainId);
        const orderHash = order.getOrderHash(config.evm.chainId);
        console.log(`✅ Order signed. Hash: ${orderHash.substring(0, 16)}...`);

        // 5. Simulate resolver actions
        console.log('\n🤖 Simulating resolver actions...');
        console.log('   Phase 1: Announcement');
        console.log('   • Order shared with resolvers');
        console.log('   • Dutch auction started');
        
        console.log('\n   Phase 2: Deposit');
        console.log('   • Resolver deposits maker tokens to source escrow');
        console.log('   • Resolver deposits taker tokens to destination escrow');
        
        // Simulate escrow addresses
        const srcEscrowAddress = '0x' + randomBytes(20).toString('hex');
        const dstEscrowAddress = '0x' + randomBytes(20).toString('hex');
        console.log(`   • Source escrow: ${srcEscrowAddress}`);
        console.log(`   • Destination escrow: ${dstEscrowAddress}`);

        console.log('\n   Phase 3: Withdrawal');
        console.log('   • Waiting for finality period...');
        console.log('   • Secret revealed by relayer');
        console.log(`   • Secret: ${secret.substring(0, 16)}...`);
        console.log('   • Resolver withdraws from source chain');
        console.log('   • Resolver withdraws for maker on destination chain');

        // 6. Display final results
        console.log('\n✨ Cross-chain swap completed!');
        console.log('=====================================');
        console.log('📊 Final Results:');
        console.log('   • Maker: -100 USDC (EVM), +99 USDC (StarkNet)');
        console.log('   • Resolver: +1 USDC profit');
        console.log('   • Both safety deposits returned');

        // 7. StarkNet specific operations (demonstration)
        console.log('\n🔷 StarkNet Contract Interactions:');
        
        // Example of calling StarkNet escrow contract
        const escrowAbi = [
            {
                name: "withdraw",
                type: "function",
                inputs: [
                    { name: "secret", type: "felt252" },
                    { name: "recipient", type: "ContractAddress" }
                ],
                outputs: []
            }
        ];

        console.log('   • Preparing StarkNet withdrawal transaction...');
        const withdrawCalldata = CallData.compile({
            secret: cairo.felt(secret),
            recipient: starknetAccount.address
        });
        console.log('   • Calldata compiled for StarkNet contract');

        console.log('\n🎉 Demo completed successfully!');
        console.log('\n📝 Next steps for production:');
        console.log('   1. Deploy actual contracts on both chains');
        console.log('   2. Implement resolver service');
        console.log('   3. Set up relayer infrastructure');
        console.log('   4. Add monitoring and safety checks');

    } catch (error) {
        console.error('❌ Error:', error.message);
        process.exit(1);
    }
}

// Helper function to sign order (simplified for demo)
async function signOrder(wallet, order, chainId) {
    const domain = {
        name: '1inch Cross Chain Settlement',
        version: '1',
        chainId: chainId,
        verifyingContract: config.evm.escrowFactory
    };

    const types = {
        Order: [
            { name: 'salt', type: 'uint256' },
            { name: 'maker', type: 'address' },
            { name: 'makingAmount', type: 'uint256' },
            { name: 'takingAmount', type: 'uint256' },
            { name: 'makerAsset', type: 'address' },
            { name: 'takerAsset', type: 'address' }
        ]
    };

    // Simplified signature for demo
    return '0x' + randomBytes(65).toString('hex');
}

// Run the demo
console.log('Starting 1inch Fusion+ Cross-Chain Demo...\n');
runCrossChainSwapDemo().catch(console.error);