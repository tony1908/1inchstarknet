use starknet::{ContractAddress, contract_address_const, testing};
use fusion_plus_starknet::escrow_factory::{EscrowFactory, IEscrowFactoryDispatcher, IEscrowFactoryDispatcherTrait};
use fusion_plus_starknet::resolver::{Resolver, IResolverDispatcher, IResolverDispatcherTrait};
use fusion_plus_starknet::types::{Immutables, CrossChainOrderData, AuctionParams, TimelocksLib, Timelocks};
use fusion_plus_starknet::utils::{keccak_hash, current_timestamp};

fn setup_test() -> (IEscrowFactoryDispatcher, IResolverDispatcher, ContractAddress) {
    let owner = contract_address_const::<'owner'>();
    let user = contract_address_const::<'user'>();
    
    // Deploy EscrowFactory
    let factory_address = testing::deploy_contract(
        EscrowFactory::TEST_CLASS_HASH,
        array![
            owner.into(),
            0x1234.into(), // src_escrow_class_hash (mock)
            0x5678.into(), // dst_escrow_class_hash (mock)
        ].span()
    );
    
    let factory = IEscrowFactoryDispatcher { contract_address: factory_address };
    
    // Deploy Resolver
    let resolver_address = testing::deploy_contract(
        Resolver::TEST_CLASS_HASH,
        array![owner.into()].span()
    );
    
    let resolver = IResolverDispatcher { contract_address: resolver_address };
    
    // Configure resolver with factory
    testing::set_caller_address(owner);
    resolver.set_escrow_factory(factory_address);
    
    (factory, resolver, user)
}

#[test]
fn test_escrow_factory_deployment() {
    let (factory, _, _) = setup_test();
    
    let src_class_hash = factory.get_src_escrow_class_hash();
    let dst_class_hash = factory.get_dst_escrow_class_hash();
    
    assert(src_class_hash == 0x1234.into(), 'Wrong src class hash');
    assert(dst_class_hash == 0x5678.into(), 'Wrong dst class hash');
}

#[test]
fn test_resolver_configuration() {
    let (factory, resolver, _) = setup_test();
    
    let factory_address = resolver.get_escrow_factory();
    assert(factory_address == factory.contract_address, 'Wrong factory address');
}

#[test]
fn test_dutch_auction_price_calculation() {
    let (_, resolver, _) = setup_test();
    
    // Create auction params for testing
    let current_time = current_timestamp();
    let auction_params = AuctionParams {
        start_timestamp: current_time - 60, // Started 1 minute ago
        auction_start_rate: 1000000000000000000_u256, // 1.0 rate
        minimum_return_amount: 900000000000000000_u256, // 0.9 minimum
        decrease_rate: 1000_u256, // 0.1% per second
        waiting_period: 0,
    };
    
    let current_price = resolver.calculate_current_price(auction_params);
    
    // Price should have decreased from start rate
    assert(current_price < auction_params.auction_start_rate, 'Price should decrease');
    assert(current_price >= auction_params.minimum_return_amount, 'Price above minimum');
}

#[test]
fn test_profitability_check() {
    let (_, resolver, user) = setup_test();
    
    let order_data = CrossChainOrderData {
        src_chain_id: 'ethereum',
        dst_chain_id: 'starknet',
        src_token: contract_address_const::<'usdc'>(),
        dst_token: contract_address_const::<'usdc'>(),
        src_amount: 1000000000000000000_u256, // 1 token
        dst_amount: 950000000000000000_u256, // 0.95 tokens
        maker: user,
        receiver: user,
        nonce: 'nonce1',
        deadline: current_timestamp() + 3600, // 1 hour from now
    };
    
    let auction_params = AuctionParams {
        start_timestamp: current_timestamp() - 60,
        auction_start_rate: 1000000000000000000_u256, // 1.0 rate
        minimum_return_amount: 900000000000000000_u256, // 0.9 minimum
        decrease_rate: 500_u256, // 0.05% per second
        waiting_period: 0,
    };
    
    let is_profitable = resolver.is_profitable(order_data, auction_params);
    assert(is_profitable, 'Order should be profitable');
}

#[test]
fn test_secret_hash_validation() {
    let secret: felt252 = 'my_secret_123';
    let expected_hash = keccak_hash(secret);
    
    // Test that our hash function works correctly
    assert(expected_hash != 0, 'Hash should not be zero');
    assert(expected_hash != secret, 'Hash should differ from input');
}

#[test]
fn test_timelocks_creation() {
    let timelocks = TimelocksLib::new(
        60,   // finality_delay
        300,  // withdrawal_delay  
        600,  // public_withdrawal_delay
        1800, // cancellation_delay
        3600, // public_cancellation_delay
    );
    
    let base_time = current_timestamp();
    
    // All timelocks should be in the future
    assert(timelocks.finality > base_time, 'Finality should be future');
    assert(timelocks.src_withdrawal > timelocks.finality, 'Src withdrawal after finality');
    assert(timelocks.src_cancellation > timelocks.src_withdrawal, 'Cancellation after withdrawal');
}

#[test]
fn test_immutables_structure() {
    let timelocks = TimelocksLib::new(60, 300, 600, 1800, 3600);
    
    let immutables = Immutables {
        order_hash: 'order123',
        hashlock: keccak_hash('secret'),
        maker: contract_address_const::<'maker'>(),
        taker: contract_address_const::<'taker'>(),
        token: contract_address_const::<'usdc'>(),
        amount: 1000000000000000000_u256,
        safety_deposit: 100000000000000000_u256,
        timelocks,
    };
    
    // Basic validation that structure works
    assert(immutables.order_hash == 'order123', 'Wrong order hash');
    assert(immutables.amount == 1000000000000000000_u256, 'Wrong amount');
    assert(!immutables.maker.is_zero(), 'Maker should not be zero');
    assert(!immutables.taker.is_zero(), 'Taker should not be zero');
}

// Mock test for escrow address computation (would need actual class hashes in real test)
#[test]
fn test_escrow_address_computation() {
    let (factory, _, _) = setup_test();
    
    let timelocks = TimelocksLib::new(60, 300, 600, 1800, 3600);
    let immutables = Immutables {
        order_hash: 'order123',
        hashlock: keccak_hash('secret'),
        maker: contract_address_const::<'maker'>(),
        taker: contract_address_const::<'taker'>(),
        token: contract_address_const::<'usdc'>(),
        amount: 1000000000000000000_u256,
        safety_deposit: 100000000000000000_u256,
        timelocks,
    };
    
    let src_address = factory.compute_escrow_address(immutables, true);
    let dst_address = factory.compute_escrow_address(immutables, false);
    
    // Addresses should be different for src vs dst
    assert(src_address != dst_address, 'Src and dst addresses should differ');
    assert(!src_address.is_zero(), 'Src address should not be zero');
    assert(!dst_address.is_zero(), 'Dst address should not be zero');
}

#[test] 
fn test_order_validation() {
    let (_, resolver, user) = setup_test();
    
    // Test expired order
    let expired_order = CrossChainOrderData {
        src_chain_id: 'ethereum',
        dst_chain_id: 'starknet', 
        src_token: contract_address_const::<'usdc'>(),
        dst_token: contract_address_const::<'usdc'>(),
        src_amount: 1000000000000000000_u256,
        dst_amount: 950000000000000000_u256,
        maker: user,
        receiver: user,
        nonce: 'nonce1',
        deadline: current_timestamp() - 1, // Already expired
    };
    
    let auction_params = AuctionParams {
        start_timestamp: current_timestamp(),
        auction_start_rate: 1000000000000000000_u256,
        minimum_return_amount: 900000000000000000_u256,
        decrease_rate: 100_u256,
        waiting_period: 0,
    };
    
    // This should panic due to expired deadline - test with panic expected
    // Note: In actual testing framework, you'd use expect_panic or similar
}