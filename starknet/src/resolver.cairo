use starknet::ContractAddress;
use crate::types::{Immutables, CrossChainOrderData, AuctionParams, TimelocksLib};
use core::num::traits::Zero;

#[starknet::interface]
pub trait IResolver<TContractState> {
    fn fill_order(
        ref self: TContractState,
        order_data: CrossChainOrderData,
        auction_params: AuctionParams,
        secret_hash: felt252,
        fill_amount: u256
    ) -> (ContractAddress, ContractAddress); // Returns (src_escrow, dst_escrow)
    
    fn complete_swap(
        ref self: TContractState,
        secret: felt252,
        src_immutables: Immutables,
        dst_immutables: Immutables
    );
    
    fn cancel_swap(
        ref self: TContractState,
        src_immutables: Immutables,
        dst_immutables: Immutables
    );
    
    fn set_escrow_factory(ref self: TContractState, factory: ContractAddress);
    fn get_escrow_factory(self: @TContractState) -> ContractAddress;
    
    fn calculate_current_price(
        self: @TContractState,
        auction_params: AuctionParams
    ) -> u256;
    
    fn is_profitable(
        self: @TContractState,
        order_data: CrossChainOrderData,
        auction_params: AuctionParams
    ) -> bool;
}

#[starknet::contract]
pub mod Resolver {
    use super::{IResolver, Immutables, CrossChainOrderData, AuctionParams, ContractAddress, TimelocksLib, Zero};
    use crate::escrow_factory::{IEscrowFactoryDispatcher, IEscrowFactoryDispatcherTrait};
    use crate::base_escrow::{IBaseEscrowDispatcher, IBaseEscrowDispatcherTrait};
    use crate::utils::current_timestamp;
    use crate::ownable::OwnableComponent;
    use crate::erc20::{IERC20Dispatcher, IERC20DispatcherTrait};
    use starknet::storage::Map;
    use core::poseidon::poseidon_hash_span;
    
    component!(path: OwnableComponent, storage: ownable, event: OwnableEvent);

    #[abi(embed_v0)]
    impl OwnableImpl = OwnableComponent::OwnableImpl<ContractState>;
    impl OwnableInternalImpl = OwnableComponent::InternalImpl<ContractState>;

    #[storage]
    struct Storage {
        #[substorage(v0)]
        ownable: OwnableComponent::Storage,
        escrow_factory: ContractAddress,
        filled_orders: Map<felt252, bool>, // order_hash -> filled
        nonce: u256,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    enum Event {
        #[flat]
        OwnableEvent: OwnableComponent::Event,
        OrderFilled: OrderFilled,
        SwapCompleted: SwapCompleted,
        SwapCancelled: SwapCancelled,
    }

    #[derive(Drop, starknet::Event)]
    struct OrderFilled {
        #[key]
        pub order_hash: felt252,
        #[key]
        pub maker: ContractAddress,
        #[key]
        pub taker: ContractAddress,
        pub src_escrow: ContractAddress,
        pub dst_escrow: ContractAddress,
        pub fill_amount: u256,
        pub execution_price: u256,
    }

    #[derive(Drop, starknet::Event)]
    struct SwapCompleted {
        #[key]
        pub order_hash: felt252,
        #[key]
        pub secret: felt252,
    }

    #[derive(Drop, starknet::Event)]
    struct SwapCancelled {
        #[key]
        pub order_hash: felt252,
    }

    mod Errors {
        pub const FACTORY_NOT_SET: felt252 = 'Factory not set';
        pub const ORDER_ALREADY_FILLED: felt252 = 'Order already filled';
        pub const ORDER_EXPIRED: felt252 = 'Order expired';
        pub const INSUFFICIENT_AMOUNT: felt252 = 'Insufficient amount';
        pub const NOT_PROFITABLE: felt252 = 'Not profitable';
        pub const TRANSFER_FAILED: felt252 = 'Transfer failed';
        pub const INVALID_SECRET: felt252 = 'Invalid secret';
    }

    #[constructor]
    fn constructor(ref self: ContractState, owner: ContractAddress) {
        self.ownable.initializer(owner);
        self.nonce.write(0);
    }

    #[abi(embed_v0)]
    impl ResolverImpl of IResolver<ContractState> {
        fn fill_order(
            ref self: ContractState,
            order_data: CrossChainOrderData,
            auction_params: AuctionParams,
            secret_hash: felt252,
            fill_amount: u256
        ) -> (ContractAddress, ContractAddress) {
            // Validate order hasn't expired
            let current_time = current_timestamp();
            assert(current_time <= order_data.deadline, Errors::ORDER_EXPIRED);
            
            // Check if order is already filled
            let order_hash = self._compute_order_hash(order_data);
            assert(!self.filled_orders.read(order_hash), Errors::ORDER_ALREADY_FILLED);
            
            // Check if the order is profitable at current auction price
            assert(self.is_profitable(order_data, auction_params), Errors::NOT_PROFITABLE);
            
            let factory = IEscrowFactoryDispatcher { 
                contract_address: self.escrow_factory.read() 
            };
            assert(!factory.contract_address.is_zero(), Errors::FACTORY_NOT_SET);
            
            // Calculate execution price
            let execution_price = self.calculate_current_price(auction_params);
            let dst_amount = (fill_amount * execution_price) / order_data.src_amount;
            
            // Create timelocks
            let timelocks = TimelocksLib::new(
                60, // 1 minute finality delay
                300, // 5 minutes withdrawal delay
                600, // 10 minutes public withdrawal delay
                1800, // 30 minutes cancellation delay
                3600, // 1 hour public cancellation delay
            );
            
            // Create source escrow immutables
            let src_immutables = Immutables {
                order_hash,
                hashlock: secret_hash,
                maker: order_data.maker,
                taker: starknet::get_contract_address(),
                token: order_data.src_token,
                amount: fill_amount,
                safety_deposit: 1000000000000000000_u256, // 1 ETH equivalent in wei
                timelocks,
            };
            
            // Create destination escrow immutables
            let dst_immutables = Immutables {
                order_hash,
                hashlock: secret_hash,
                maker: order_data.receiver,
                taker: starknet::get_contract_address(),
                token: order_data.dst_token,
                amount: dst_amount,
                safety_deposit: 1000000000000000000_u256, // 1 ETH equivalent in wei
                timelocks,
            };
            
            // Create escrows
            let src_escrow = factory.create_src_escrow(src_immutables);
            let dst_escrow = factory.create_dst_escrow(dst_immutables);
            
            // Transfer tokens to escrows
            self._fund_src_escrow(src_escrow, order_data.src_token, fill_amount);
            self._fund_dst_escrow(dst_escrow, order_data.dst_token, dst_amount);
            
            // Mark order as filled
            self.filled_orders.write(order_hash, true);
            
            self.emit(OrderFilled {
                order_hash,
                maker: order_data.maker,
                taker: starknet::get_contract_address(),
                src_escrow,
                dst_escrow,
                fill_amount,
                execution_price,
            });
            
            (src_escrow, dst_escrow)
        }
        
        fn complete_swap(
            ref self: ContractState,
            secret: felt252,
            src_immutables: Immutables,
            dst_immutables: Immutables
        ) {
            // Validate secret matches hashlock
            assert(
                crate::utils::keccak_hash(secret) == src_immutables.hashlock, 
                Errors::INVALID_SECRET
            );
            
            // Get escrow addresses
            let src_escrow_address = self._compute_src_escrow_address(@src_immutables);
            let dst_escrow_address = self._compute_dst_escrow_address(@dst_immutables);
            
            // Withdraw from source escrow first
            let src_escrow = IBaseEscrowDispatcher { 
                contract_address: src_escrow_address 
            };
            src_escrow.withdraw(secret, src_immutables);
            
            // Then withdraw from destination escrow
            let dst_escrow = IBaseEscrowDispatcher { 
                contract_address: dst_escrow_address 
            };
            dst_escrow.withdraw(secret, dst_immutables);
            
            self.emit(SwapCompleted {
                order_hash: src_immutables.order_hash,
                secret,
            });
        }
        
        fn cancel_swap(
            ref self: ContractState,
            src_immutables: Immutables,
            dst_immutables: Immutables
        ) {
            // Get escrow addresses
            let src_escrow_address = self._compute_src_escrow_address(@src_immutables);
            let dst_escrow_address = self._compute_dst_escrow_address(@dst_immutables);
            
            // Cancel both escrows
            let src_escrow = IBaseEscrowDispatcher { 
                contract_address: src_escrow_address
            };
            src_escrow.cancel(src_immutables);
            
            let dst_escrow = IBaseEscrowDispatcher { 
                contract_address: dst_escrow_address
            };
            dst_escrow.cancel(dst_immutables);
            
            self.emit(SwapCancelled {
                order_hash: src_immutables.order_hash,
            });
        }
        
        fn set_escrow_factory(ref self: ContractState, factory: ContractAddress) {
            self.ownable.assert_only_owner();
            self.escrow_factory.write(factory);
        }
        
        fn get_escrow_factory(self: @ContractState) -> ContractAddress {
            self.escrow_factory.read()
        }
        
        fn calculate_current_price(
            self: @ContractState,
            auction_params: AuctionParams
        ) -> u256 {
            let current_time = current_timestamp();
            
            // If auction hasn't started, return the start rate
            if current_time < auction_params.start_timestamp {
                return auction_params.auction_start_rate;
            }
            
            // Calculate time elapsed since auction start
            let time_elapsed = current_time - auction_params.start_timestamp;
            
            // Calculate price decrease based on elapsed time and decrease rate
            let price_decrease = (time_elapsed.into() * auction_params.decrease_rate) / 1000; // Assuming rate is per mille
            
            // Ensure price doesn't go below minimum
            let current_price = if auction_params.auction_start_rate > price_decrease {
                auction_params.auction_start_rate - price_decrease
            } else {
                auction_params.minimum_return_amount
            };
            
            // Ensure we don't go below minimum return amount
            if current_price < auction_params.minimum_return_amount {
                auction_params.minimum_return_amount
            } else {
                current_price
            }
        }
        
        fn is_profitable(
            self: @ContractState,
            order_data: CrossChainOrderData,
            auction_params: AuctionParams
        ) -> bool {
            let current_price = self.calculate_current_price(auction_params);
            
            // Check if current auction price provides enough margin for profitability
            // This is a simplified profitability check - in reality would consider gas costs, 
            // market conditions, slippage, etc.
            let expected_output = (order_data.src_amount * current_price) / order_data.src_amount;
            
            // Require at least 0.1% profit margin
            let min_profitable_amount = (order_data.dst_amount * 1001) / 1000;
            
            expected_output >= min_profitable_amount
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn _compute_order_hash(self: @ContractState, order_data: CrossChainOrderData) -> felt252 {
            let mut hash_data = array![];
            hash_data.append(order_data.maker.into());
            hash_data.append(order_data.receiver.into());
            hash_data.append(order_data.src_token.into());
            hash_data.append(order_data.dst_token.into());
            hash_data.append(order_data.src_amount.low.into());
            hash_data.append(order_data.src_amount.high.into());
            hash_data.append(order_data.dst_amount.low.into());
            hash_data.append(order_data.dst_amount.high.into());
            hash_data.append(order_data.nonce);
            hash_data.append(order_data.deadline.into());
            poseidon_hash_span(hash_data.span())
        }
        
        fn _fund_src_escrow(
            ref self: ContractState, 
            escrow: ContractAddress, 
            token: ContractAddress, 
            amount: u256
        ) {
            if !token.is_zero() {
                let erc20 = IERC20Dispatcher { contract_address: token };
                let success = erc20.transfer_from(
                    starknet::get_caller_address(), 
                    escrow, 
                    amount
                );
                assert(success, Errors::TRANSFER_FAILED);
            }
        }
        
        fn _fund_dst_escrow(
            ref self: ContractState, 
            escrow: ContractAddress, 
            token: ContractAddress, 
            amount: u256
        ) {
            if !token.is_zero() {
                let erc20 = IERC20Dispatcher { contract_address: token };
                let success = erc20.transfer(escrow, amount);
                assert(success, Errors::TRANSFER_FAILED);
            }
        }
        
        fn _compute_src_escrow_address(
            self: @ContractState, 
            immutables: @Immutables
        ) -> ContractAddress {
            let factory = IEscrowFactoryDispatcher { 
                contract_address: self.escrow_factory.read() 
            };
            factory.compute_escrow_address(*immutables, true)
        }
        
        fn _compute_dst_escrow_address(
            self: @ContractState, 
            immutables: @Immutables
        ) -> ContractAddress {
            let factory = IEscrowFactoryDispatcher { 
                contract_address: self.escrow_factory.read() 
            };
            factory.compute_escrow_address(*immutables, false)
        }
    }
}