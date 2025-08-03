# 1inch Fusion+ Code Documentation

## Overview

This document provides detailed technical documentation for each important component of the 1inch Fusion+ cross-chain resolver implementation. Each section includes code analysis, function explanations, and integration details.

---

## Table of Contents

1. [Resolver.sol Contract](#resolversol-contract)
2. [TestEscrowFactory.sol Contract](#testescrowfactorysol-contract)
3. [Resolver TypeScript Class](#resolver-typescript-class)
4. [EscrowFactory TypeScript Class](#escrowfactory-typescript-class)
5. [Main Test Suite](#main-test-suite)
6. [Configuration Management](#configuration-management)
7. [Wallet Helper Class](#wallet-helper-class)

---

## Resolver.sol Contract

**Location**: `contracts/src/Resolver.sol`

### Purpose
The Resolver contract acts as the primary interface for executing cross-chain swaps. It handles escrow deployment, fund management, and provides safety mechanisms through ownership controls.

### Key Features
- Deploys source and destination escrows
- Manages safety deposits
- Handles withdrawals and cancellations
- Provides arbitrary call functionality for advanced operations

### Contract Structure

```solidity
contract Resolver is Ownable {
    using ImmutablesLib for IBaseEscrow.Immutables;
    using TimelocksLib for Timelocks;

    error InvalidLength();
    error LengthMismatch();

    IEscrowFactory private immutable _FACTORY;
    IOrderMixin private immutable _LOP;
}
```

### Constructor Analysis

```solidity
constructor(IEscrowFactory factory, IOrderMixin lop, address initialOwner) 
    Ownable(initialOwner) 
{
    _FACTORY = factory;
    _LOP = lop;
}
```

**Parameters**:
- `factory`: EscrowFactory contract for creating escrows
- `lop`: Limit Order Protocol contract for order execution
- `initialOwner`: Address that will own the resolver contract

### Core Functions

#### deploySrc()

**Location**: `contracts/src/Resolver.sol:47-68`

```solidity
function deploySrc(
    IBaseEscrow.Immutables calldata immutables,
    IOrderMixin.Order calldata order,
    bytes32 r,
    bytes32 vs,
    uint256 amount,
    TakerTraits takerTraits,
    bytes calldata args
) external payable onlyOwner
```

**Purpose**: Deploys the source chain escrow and fills the limit order.

**Process**:
1. Updates immutables with current timestamp
2. Computes escrow address deterministically
3. Transfers safety deposit to escrow address
4. Sets target flag in taker traits
5. Fills the limit order through LOP

**Critical Security Features**:
- `onlyOwner` modifier prevents unauthorized execution
- Safety deposit transfer ensures escrow funding
- Deterministic address computation prevents front-running

#### deployDst()

**Location**: `contracts/src/Resolver.sol:73-75`

```solidity
function deployDst(
    IBaseEscrow.Immutables calldata dstImmutables, 
    uint256 srcCancellationTimestamp
) external onlyOwner payable
```

**Purpose**: Creates the destination chain escrow contract.

**Parameters**:
- `dstImmutables`: Escrow configuration for destination chain
- `srcCancellationTimestamp`: Cancellation time from source chain

**Security Note**: Requires matching safety deposit value in msg.value

#### withdraw()

**Location**: `contracts/src/Resolver.sol:77-79`

```solidity
function withdraw(
    IEscrow escrow, 
    bytes32 secret, 
    IBaseEscrow.Immutables calldata immutables
) external
```

**Purpose**: Withdraws funds from an escrow using the revealed secret.

**Key Points**:
- No access control - anyone can execute withdrawal with valid secret
- Secret validation happens in escrow contract
- Immutables ensure correct escrow state

#### cancel()

**Location**: `contracts/src/Resolver.sol:82-84`

```solidity
function cancel(
    IEscrow escrow, 
    IBaseEscrow.Immutables calldata immutables
) external
```

**Purpose**: Cancels an escrow and returns funds to original owners.

**Usage**: Called when swap cannot be completed due to timeouts or failures

#### arbitraryCalls()

**Location**: `contracts/src/Resolver.sol:89-97`

```solidity
function arbitraryCalls(
    address[] calldata targets, 
    bytes[] calldata arguments
) external onlyOwner
```

**Purpose**: Allows owner to make arbitrary contract calls.

**Security Considerations**:
- Restricted to contract owner only
- Forwards revert reasons for debugging
- Useful for emergency situations or advanced operations

**Risk Assessment**: High-privilege function requiring trusted owner

---

## TestEscrowFactory.sol Contract

**Location**: `contracts/src/TestEscrowFactory.sol`

### Purpose
Extends the base EscrowFactory for testing purposes with simplified constructor parameters.

### Implementation

```solidity
contract TestEscrowFactory is EscrowFactory {
    constructor(
        address limitOrderProtocol,
        IERC20 feeToken,
        IERC20 accessToken,
        address owner,
        uint32 rescueDelaySrc,
        uint32 rescueDelayDst
    ) EscrowFactory(
        limitOrderProtocol, 
        feeToken, 
        accessToken, 
        owner, 
        rescueDelayDst,  // Note: Parameter order issue here
        rescueDelayDst
    ) {}
}
```

**Constructor Bug**: There appears to be a parameter passing issue where `rescueDelaySrc` is not used and `rescueDelayDst` is passed twice.

### Inheritance Chain
- Extends `EscrowFactory` from cross-chain-swap library
- Inherits all escrow creation and management functionality
- Provides simplified constructor for test environments

---

## Resolver TypeScript Class

**Location**: `tests/resolver.ts`

### Purpose
Provides a TypeScript interface for interacting with the Resolver smart contract, abstracting complex contract interactions into simple method calls.

### Class Structure

```typescript
export class Resolver {
    private readonly iface = new Interface(Contract.abi)

    constructor(
        public readonly srcAddress: string,
        public readonly dstAddress: string
    ) {}
}
```

### Key Methods

#### deploySrc()

**Location**: `tests/resolver.ts:13-38`

```typescript
public deploySrc(
    chainId: number,
    order: Sdk.CrossChainOrder,
    signature: string,
    takerTraits: Sdk.TakerTraits,
    amount: bigint,
    hashLock = order.escrowExtension.hashLockInfo
): TransactionRequest
```

**Process**:
1. Extracts signature components (r, vs)
2. Encodes taker traits and arguments
3. Converts order to source immutables
4. Builds transaction request with encoded function data

**Key Features**:
- Automatic signature parsing
- Immutables generation from order
- Safety deposit inclusion in transaction value

#### deployDst()

**Location**: `tests/resolver.ts:40-54`

```typescript
public deployDst(
    immutables: Sdk.Immutables
): TransactionRequest
```

**Purpose**: Creates transaction request for destination escrow deployment.

**Implementation Details**:
- Uses immutables from SrcEscrowCreated event
- Extracts cancellation timestamp from timelocks
- Includes safety deposit in transaction value

#### withdraw()

**Location**: `tests/resolver.ts:56-66`

```typescript
public withdraw(
    side: 'src' | 'dst',
    escrow: Sdk.Address,
    secret: string,
    immutables: Sdk.Immutables
): TransactionRequest
```

**Features**:
- Supports both source and destination withdrawals
- Type-safe side parameter
- Automatic address resolution based on side

#### cancel()

**Location**: `tests/resolver.ts:68-74`

```typescript
public cancel(
    side: 'src' | 'dst', 
    escrow: Sdk.Address, 
    immutables: Sdk.Immutables
): TransactionRequest
```

**Purpose**: Creates cancellation transaction for either chain.

---

## EscrowFactory TypeScript Class

**Location**: `tests/escrow-factory.ts`

### Purpose
Provides utilities for interacting with EscrowFactory contracts, including implementation queries and event parsing.

### Class Structure

```typescript
export class EscrowFactory {
    private iface = new Interface(EscrowFactoryContract.abi)

    constructor(
        private readonly provider: JsonRpcProvider,
        private readonly address: string
    ) {}
}
```

### Key Methods

#### getSourceImpl() & getDestinationImpl()

**Location**: `tests/escrow-factory.ts:13-33`

```typescript
public async getSourceImpl(): Promise<Sdk.Address> {
    return Sdk.Address.fromBigInt(
        BigInt(
            await this.provider.call({
                to: this.address,
                data: id('ESCROW_SRC_IMPLEMENTATION()').slice(0, 10)
            })
        )
    )
}
```

**Purpose**: Retrieves implementation addresses for escrow contracts.

**Technical Details**:
- Uses direct contract call with function selector
- Converts returned bytes to Address type
- Required for escrow address computation

#### getSrcDeployEvent()

**Location**: `tests/escrow-factory.ts:35-67`

```typescript
public async getSrcDeployEvent(
    blockHash: string
): Promise<[Sdk.Immutables, Sdk.DstImmutablesComplement]>
```

**Process**:
1. Queries logs for SrcEscrowCreated events
2. Decodes event data using contract interface
3. Converts raw data to SDK types
4. Returns immutables and complement data

**Return Values**:
- `Sdk.Immutables`: Complete escrow configuration
- `Sdk.DstImmutablesComplement`: Additional data for destination escrow

**Usage**: Essential for creating matching destination escrows

---

## Main Test Suite

**Location**: `tests/main.spec.ts`

### Test Structure Overview

The test suite demonstrates three primary scenarios:
1. **Single Fill Swaps**: Complete order execution
2. **Multiple Fill Swaps**: Partial order execution with Merkle trees
3. **Cancellation**: Recovery when swaps fail

### Test Environment Setup

#### Chain Initialization

**Location**: `tests/main.spec.ts:698-734`

```typescript
async function initChain(cnf: ChainConfig): Promise<{
    node?: CreateServerReturnType; 
    provider: JsonRpcProvider; 
    escrowFactory: string; 
    resolver: string
}>
```

**Process**:
1. Creates provider (fork or direct connection)
2. Deploys EscrowFactory contract
3. Deploys Resolver contract
4. Returns deployment addresses

#### Account Setup

**Location**: `tests/main.spec.ts:65-100`

```typescript
beforeAll(async () => {
    // Initialize chains
    [src, dst] = await Promise.all([
        initChain(config.chain.source), 
        initChain(config.chain.destination)
    ])

    // Create wallet instances
    srcChainUser = new Wallet(userPk, src.provider)
    dstChainUser = new Wallet(userPk, dst.provider)
    srcChainResolver = new Wallet(resolverPk, src.provider)
    dstChainResolver = new Wallet(resolverPk, dst.provider)

    // Setup token balances and approvals
    await setupTokenBalances()
})
```

### Test Case Analysis

#### Single Fill Test

**Location**: `tests/main.spec.ts:126-260`

**Key Steps**:
1. Create order with single secret
2. User signs order
3. Resolver fills order on source chain
4. Resolver creates destination escrow
5. Wait for finality period
6. Execute withdrawals with secret
7. Verify balance changes

**Critical Validations**:
```typescript
// Verify user transferred funds to resolver on source
expect(initialBalances.src.user - resultBalances.src.user)
    .toBe(order.makingAmount)

// Verify resolver transferred funds to user on destination
expect(resultBalances.dst.user - initialBalances.dst.user)
    .toBe(order.takingAmount)
```

#### Multiple Fill Test (100%)

**Location**: `tests/main.spec.ts:262-412`

**Unique Features**:
- Uses 11 secrets in Merkle tree structure
- Demonstrates complete fill with last secret
- Shows Merkle proof generation and usage

```typescript
const secrets = Array.from({length: 11}).map(() => 
    uint8ArrayToHex(randomBytes(32))
)
const secretHashes = secrets.map((s) => Sdk.HashLock.hashSecret(s))
const leaves = Sdk.HashLock.getMerkleLeaves(secrets)
```

#### Multiple Fill Test (50%)

**Location**: `tests/main.spec.ts:414-564`

**Key Differences**:
- Partial fill amount: `order.makingAmount / 2n`
- Secret index calculation based on fill percentage
- Proportional balance validations

#### Cancellation Test

**Location**: `tests/main.spec.ts:567-695`

**Scenario**: User doesn't reveal secret, leading to cancellation

**Process**:
1. Deploy both escrows normally
2. Wait past cancellation timeout
3. Resolver cancels both escrows
4. Verify funds returned to original owners

---

## Configuration Management

**Location**: `tests/config.ts`

### Environment Schema

```typescript
const ConfigSchema = z.object({
    SRC_CHAIN_RPC: z.string().url(),
    DST_CHAIN_RPC: z.string().url(),
    SRC_CHAIN_CREATE_FORK: bool.default('true'),
    DST_CHAIN_CREATE_FORK: bool.default('true')
})
```

### Chain Configuration

```typescript
export const config = {
    chain: {
        source: {
            chainId: Sdk.NetworkEnum.ETHEREUM,
            url: fromEnv.SRC_CHAIN_RPC,
            limitOrderProtocol: '0x111111125421ca6dc452d289314280a0f8842a65',
            wrappedNative: '0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2',
            tokens: {
                USDC: {
                    address: '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48',
                    donor: '0xd54F23BE482D9A58676590fCa79c8E43087f92fB'
                }
            }
        },
        destination: {
            chainId: Sdk.NetworkEnum.BINANCE,
            // ... similar structure for BSC
        }
    }
}
```

**Key Features**:
- Environment variable validation with Zod
- Separate configurations for source and destination chains
- Built-in token configurations with donor addresses
- Fork creation flags for testing

---

## Wallet Helper Class

**Location**: `tests/wallet.ts`

### Purpose
Provides utilities for wallet operations including balance queries, token transfers, and order signing.

### Key Methods

#### Token Operations

```typescript
// Get token balance
async tokenBalance(token: string): Promise<bigint>

// Top up from donor address
async topUpFromDonor(
    token: string, 
    donor: string, 
    amount: bigint
): Promise<void>

// Approve token spending
async approveToken(
    token: string, 
    spender: string, 
    amount: bigint
): Promise<void>
```

#### Order Signing

```typescript
async signOrder(
    chainId: number, 
    order: Sdk.CrossChainOrder
): Promise<string>
```

**Implementation**:
- Uses EIP-712 structured data signing
- Generates domain separator for chain
- Returns signature string for contract verification

### Transaction Utilities

```typescript
async send(tx: TransactionRequest): Promise<{
    txHash: string
    blockHash: string
    blockTimestamp: bigint
}>
```

**Features**:
- Automatic nonce management
- Transaction receipt waiting
- Block information extraction
- Error handling and retries

---

## Integration Patterns

### Order Lifecycle Management

1. **Creation**: User creates and signs order
2. **Broadcasting**: Order shared with resolvers
3. **Execution**: Resolver fills order and creates escrows
4. **Completion**: Secret revelation and fund withdrawal
5. **Recovery**: Cancellation if needed

### Error Handling Strategies

1. **Timelock Protection**: Multiple timeout layers
2. **Safety Deposits**: Economic incentives for proper execution
3. **Cancellation Mechanisms**: Fund recovery paths
4. **Event Monitoring**: Real-time swap tracking

### Security Best Practices

1. **Access Control**: Owner-only critical functions
2. **Signature Validation**: EIP-712 structured signing
3. **Deterministic Addressing**: Prevents front-running
4. **Multi-layer Timeouts**: Comprehensive safety nets

### Performance Optimizations

1. **Batch Operations**: Multiple calls in single transaction
2. **Gas Price Monitoring**: Dynamic fee adjustments
3. **Partial Fills**: Large order optimization
4. **Event-driven Architecture**: Efficient state tracking

---

## Deployment Considerations

### Contract Deployment Order

1. Deploy EscrowFactory with proper parameters
2. Deploy Resolver with factory and LOP addresses
3. Configure access controls and ownership
4. Verify all contract interactions

### Testing Strategy

1. **Unit Tests**: Individual component testing
2. **Integration Tests**: Full swap scenarios
3. **Fork Testing**: Real network simulation
4. **Failure Testing**: Cancellation and timeout scenarios

### Production Checklist

- [ ] Timelock parameters configured correctly
- [ ] Safety deposit amounts appropriate
- [ ] Access controls properly set
- [ ] Emergency procedures documented
- [ ] Monitoring and alerting systems ready
- [ ] User documentation complete

This documentation provides comprehensive coverage of all critical code components in the 1inch Fusion+ cross-chain resolver implementation, enabling developers to understand, modify, and extend the system effectively.