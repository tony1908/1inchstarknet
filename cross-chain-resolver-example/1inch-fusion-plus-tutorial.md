# 1inch Fusion+ Cross-Chain Swaps: Complete Tutorial

## Table of Contents

1. [Introduction](#introduction)
2. [Core Concepts](#core-concepts)
3. [Architecture Overview](#architecture-overview)
4. [Key Components](#key-components)
5. [Implementation Details](#implementation-details)
6. [Step-by-Step Workflow](#step-by-step-workflow)
7. [Code Walkthrough](#code-walkthrough)
8. [Running the Example](#running-the-example)
9. [Security Considerations](#security-considerations)
10. [Advanced Features](#advanced-features)

## Introduction

1inch Fusion+ is an intent-based atomic cross-chain swap protocol that revolutionizes how users exchange assets across different blockchain networks. Unlike traditional bridging solutions that often require centralized intermediaries, Fusion+ provides a trustless, decentralized approach that combines the security of atomic swaps with the efficiency of Dutch auction mechanisms.

This tutorial will guide you through understanding and implementing a complete cross-chain resolver example that demonstrates how to swap tokens between Ethereum and Binance Smart Chain using the 1inch Fusion+ protocol.

### Key Benefits of 1inch Fusion+

- **Trustless**: No need to trust centralized bridges or intermediaries
- **Competitive Pricing**: Dutch auction mechanism ensures best rates
- **User-Friendly**: Simplified UX compared to traditional atomic swaps
- **Secure**: Built on proven cryptographic primitives (hashlocks and timelocks)
- **Gas Efficient**: Users don't pay gas fees for failed transactions

## Core Concepts

### Atomic Swaps Foundation

Fusion+ builds upon classic atomic swaps, which ensure that either both parties successfully exchange their assets, or no exchange takes place. The protocol uses two key cryptographic mechanisms:

1. **Hashlock**: A cryptographic lock that requires revealing a secret to unlock funds
2. **Timelock**: A time-based condition that automatically returns funds if the swap isn't completed within a specified timeframe

### Intent-Based Architecture

Instead of users manually executing each step of a cross-chain swap, Fusion+ uses an intent-based approach:

- Users express their intent by signing an order
- Resolvers (professional market makers) execute the swap on behalf of users
- Dutch auction mechanism ensures competitive pricing

### Dutch Auction Mechanism

The protocol uses a Dutch auction where:
- Price starts high and decreases over time
- Multiple resolvers compete to fill orders
- First resolver to find the price profitable executes the swap
- Partial fills are supported for large orders

## Architecture Overview

```
┌─────────────────┐         ┌─────────────────┐
│   Source Chain  │         │Destination Chain│
│   (Ethereum)    │         │      (BSC)      │
├─────────────────┤         ├─────────────────┤
│   User Wallet   │         │   User Wallet   │
│      ↓          │         │       ↑         │
│  Limit Order    │  ←───→  │   Resolver      │
│   Protocol      │         │   Contract      │
│      ↓          │         │       ↓         │
│ Source Escrow   │         │   Dst Escrow    │
│   Contract      │         │   Contract      │
└─────────────────┘         └─────────────────┘
         ↑                           ↑
         └─────── Resolver ──────────┘
              (Off-chain)
```

## Key Components

### 1. EscrowFactory Contract

The `EscrowFactory` is responsible for creating escrow contracts on both source and destination chains. It provides:

- Standardized escrow deployment
- Event emission for tracking
- Implementation address management

### 2. Resolver Contract

The `Resolver` contract acts as the intermediary that:

- Deploys escrows on both chains
- Manages the swap execution
- Handles withdrawals and cancellations
- Provides safety through deposits

### 3. Cross-Chain SDK

The SDK provides:

- Order creation and signing utilities
- Hashlock and timelock management  
- Address computation helpers
- Event parsing capabilities

## Implementation Details

### Order Structure

Every cross-chain swap begins with creating a `CrossChainOrder`:

```typescript
const order = Sdk.CrossChainOrder.new(
    escrowFactoryAddress,
    {
        salt: randomBigInt,
        maker: userAddress,
        makingAmount: parseUnits('100', 6), // 100 USDC
        takingAmount: parseUnits('99', 6),  // 99 USDC (accounting for fees)
        makerAsset: sourceTokenAddress,
        takerAsset: destinationTokenAddress
    },
    {
        hashLock: Sdk.HashLock.forSingleFill(secret),
        timeLocks: timeLockConfiguration,
        srcChainId: 1,    // Ethereum
        dstChainId: 56,   // BSC
        srcSafetyDeposit: parseEther('0.001'),
        dstSafetyDeposit: parseEther('0.001')
    },
    auctionDetails,
    orderConfiguration
);
```

### Hashlock Management

Fusion+ supports two types of hashlocks:

1. **Single Fill**: One secret for complete order execution
2. **Multiple Fill**: Merkle tree of secrets for partial fills

```typescript
// Single fill
const hashLock = Sdk.HashLock.forSingleFill(secret);

// Multiple fills
const secrets = Array.from({length: 11}).map(() => randomBytes(32));
const leaves = Sdk.HashLock.getMerkleLeaves(secrets);
const hashLock = Sdk.HashLock.forMultipleFills(leaves);
```

### Timelock Configuration

Timelocks ensure safety for all participants:

```typescript
const timeLocks = Sdk.TimeLocks.new({
    srcWithdrawal: 10n,        // Finality lock
    srcPublicWithdrawal: 120n, // Private withdrawal period
    srcCancellation: 121n,     // Cancellation start
    srcPublicCancellation: 122n, // Public cancellation
    dstWithdrawal: 10n,        // Finality lock
    dstPublicWithdrawal: 100n, // Private withdrawal period
    dstCancellation: 101n      // Cancellation start
});
```

## Step-by-Step Workflow

### Phase 1: Order Creation and Announcement

1. **User creates order**: User signs a cross-chain swap intent
2. **Order broadcast**: Relayer shares the order with all resolvers
3. **Dutch auction begins**: Price starts high and decreases over time

```typescript
// User signs the order
const signature = await user.signOrder(chainId, order);
const orderHash = order.getOrderHash(chainId);
```

### Phase 2: Resolver Execution

1. **Source escrow deployment**: Resolver deposits tokens and creates source escrow
2. **Destination escrow deployment**: Resolver creates matching escrow on destination chain

```typescript
// Deploy source escrow
await resolver.send(
    resolverContract.deploySrc(
        chainId, order, signature, takerTraits, fillAmount
    )
);

// Deploy destination escrow  
await resolver.send(
    resolverContract.deployDst(dstImmutables)
);
```

### Phase 3: Secret Revelation and Withdrawal

1. **Finality check**: System waits for chain finality
2. **Secret sharing**: After verification, secret is shared with resolvers
3. **Withdrawals**: Both parties withdraw their funds using the secret

```typescript
// User withdrawal on destination chain
await resolver.send(
    resolverContract.withdraw('dst', dstEscrowAddress, secret, immutables)
);

// Resolver withdrawal on source chain
await resolver.send(
    resolverContract.withdraw('src', srcEscrowAddress, secret, immutables)
);
```

### Phase 4: Recovery (Optional)

If something goes wrong, participants can recover their funds:

```typescript
// Cancel escrows if swap fails
await resolver.send(
    resolverContract.cancel('dst', dstEscrowAddress, immutables)
);
await resolver.send(
    resolverContract.cancel('src', srcEscrowAddress, immutables)
);
```

## Code Walkthrough

### Resolver Contract Analysis

The `Resolver.sol` contract is the heart of the implementation:

```solidity
contract Resolver is Ownable {
    IEscrowFactory private immutable _FACTORY;
    IOrderMixin private immutable _LOP;

    function deploySrc(
        IBaseEscrow.Immutables calldata immutables,
        IOrderMixin.Order calldata order,
        bytes32 r, bytes32 vs,
        uint256 amount,
        TakerTraits takerTraits,
        bytes calldata args
    ) external payable onlyOwner {
        // Set deployment timestamp
        IBaseEscrow.Immutables memory immutablesMem = immutables;
        immutablesMem.timelocks = TimelocksLib.setDeployedAt(
            immutables.timelocks, block.timestamp
        );
        
        // Compute escrow address
        address computed = _FACTORY.addressOfEscrowSrc(immutablesMem);
        
        // Transfer safety deposit
        (bool success,) = address(computed).call{
            value: immutablesMem.safetyDeposit
        }("");
        if (!success) revert IBaseEscrow.NativeTokenSendingFailure();
        
        // Fill the order
        takerTraits = TakerTraits.wrap(
            TakerTraits.unwrap(takerTraits) | uint256(1 << 251)
        );
        bytes memory argsMem = abi.encodePacked(computed, args);
        _LOP.fillOrderArgs(order, r, vs, amount, takerTraits, argsMem);
    }
}
```

### TypeScript Integration Layer

The TypeScript `Resolver` class provides a clean interface:

```typescript
export class Resolver {
    public deploySrc(
        chainId: number,
        order: Sdk.CrossChainOrder,
        signature: string,
        takerTraits: Sdk.TakerTraits,
        amount: bigint
    ): TransactionRequest {
        const {r, yParityAndS: vs} = Signature.from(signature);
        const {args, trait} = takerTraits.encode();
        const immutables = order.toSrcImmutables(
            chainId, 
            new Sdk.Address(this.srcAddress), 
            amount
        );

        return {
            to: this.srcAddress,
            data: this.iface.encodeFunctionData('deploySrc', [
                immutables.build(),
                order.build(),
                r, vs, amount, trait, args
            ]),
            value: order.escrowExtension.srcSafetyDeposit
        };
    }
}
```

## Running the Example

### Prerequisites

1. Install dependencies:
```bash
pnpm install
```

2. Install Foundry:
```bash
curl -L https://foundry.paradigm.xyz | bash
```

3. Install contract dependencies:
```bash
forge install
```

### Environment Setup

Set up your RPC endpoints:

```bash
export SRC_CHAIN_RPC="https://eth.merkle.io"
export DST_CHAIN_RPC="wss://bsc-rpc.publicnode.com"
```

### Running Tests

Execute the test suite:

```bash
SRC_CHAIN_RPC=ETH_FORK_URL DST_CHAIN_RPC=BNB_FORK_URL pnpm test
```

The tests demonstrate three scenarios:
1. **Single Fill**: Complete order execution with one secret
2. **Multiple Fill (100%)**: Full order using Merkle tree secrets
3. **Multiple Fill (50%)**: Partial order execution
4. **Cancellation**: Recovery scenario when swap fails

### Test Account Configuration

The example uses predefined test accounts:

```typescript
const accounts = {
    owner: "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266",
    user: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8", 
    resolver: "0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC"
};
```

## Security Considerations

### Timelock Safety

The protocol implements multiple timelock layers:

1. **Finality Lock**: Prevents execution during potential chain reorganizations
2. **Private Withdrawal**: Gives executing resolver exclusive withdrawal rights
3. **Public Withdrawal**: Allows any resolver to complete if original fails
4. **Cancellation**: Enables fund recovery if swap cannot complete

### Safety Deposits

Resolvers must provide safety deposits that:
- Incentivize proper execution
- Compensate for gas costs
- Provide penalties for malicious behavior

### Secret Management

Critical security practices:
- Secrets must be cryptographically secure random values
- Secrets are only shared after both escrows are verified
- Merkle tree structure prevents secret leakage in partial fills

### Access Control

- Resolver contracts are owned and controlled
- Only whitelisted resolvers can execute swaps
- Emergency functions for recovery scenarios

## Advanced Features

### Partial Fills

Large orders can be filled in parts by multiple resolvers:

```typescript
// Calculate appropriate secret index for partial fill
const fillAmount = order.makingAmount / 2n;
const secretIndex = Number(
    (BigInt(secrets.length - 1) * (fillAmount - 1n)) / order.makingAmount
);

// Use corresponding secret for this fill amount
const secret = secrets[secretIndex];
```

### Dutch Auction Configuration

Customize auction behavior:

```typescript
const auctionDetails = new Sdk.AuctionDetails({
    initialRateBump: 0,           // Starting price premium
    points: [                     // Price curve points
        {coefficient: 1000000n, delay: 0n},
        {coefficient: 995000n, delay: 30n},
        {coefficient: 990000n, delay: 60n}
    ],
    duration: 120n,               // Auction duration
    startTime: blockTimestamp     // When auction begins
});
```

### Gas Price Adjustments

The protocol can adjust prices based on gas conditions:

- Monitor base fee changes
- Adjust price curves dynamically
- Ensure profitability for resolvers
- Reduce order expiration probability

### Multi-Chain Support

Extend to additional chains by:

1. Deploying EscrowFactory on new chains
2. Configuring chain-specific parameters
3. Adding chain support to SDK
4. Updating resolver contracts

## Conclusion

1inch Fusion+ represents a significant advancement in cross-chain swap technology, combining the security of atomic swaps with the efficiency of intent-based execution and competitive Dutch auctions. This implementation example demonstrates how to build practical, secure cross-chain applications that provide excellent user experience while maintaining decentralization and trustlessness.

The modular architecture makes it easy to extend support to additional chains and customize auction mechanisms for specific use cases. The comprehensive test suite ensures reliability and provides clear examples of both successful swaps and failure recovery scenarios.

For production deployment, carefully consider timelock parameters, safety deposit amounts, and access control mechanisms to ensure optimal security and user experience for your specific use case.