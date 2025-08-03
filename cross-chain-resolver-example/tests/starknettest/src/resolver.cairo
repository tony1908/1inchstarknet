#[starknet::contract]
pub mod Resolver {
    use starknet::ContractAddress;
    use starknet::get_caller_address;
    use starknet::storage::{Map, StorageMapReadAccess, StorageMapWriteAccess, StoragePointerReadAccess, StoragePointerWriteAccess};
    use core::num::traits::Zero;
    use crate::types::{CrossChainOrder, EscrowParams};
    use crate::interfaces::IResolver;

    #[storage]
    struct Storage {
        owner: ContractAddress,
        orders: Map<felt252, CrossChainOrder>,
        filled_orders: Map<felt252, bool>,
        escrows: Map<felt252, EscrowParams>,
        resolver_deposits: Map<ContractAddress, u256>,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        OrderCreated: OrderCreated,
        OrderFilled: OrderFilled,
        OrderCancelled: OrderCancelled,
        EscrowCreated: EscrowCreated,
    }

    #[derive(Drop, starknet::Event)]
    pub struct OrderCreated {
        #[key]
        pub order_hash: felt252,
        #[key]
        pub maker: ContractAddress,
        pub making_amount: u256,
        pub taking_amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct OrderFilled {
        #[key]
        pub order_hash: felt252,
        #[key]
        pub resolver: ContractAddress,
        pub filled_amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct OrderCancelled {
        #[key]
        pub order_hash: felt252,
        #[key]
        pub maker: ContractAddress,
    }

    #[derive(Drop, starknet::Event)]
    pub struct EscrowCreated {
        #[key]
        pub order_hash: felt252,
        pub src_escrow: ContractAddress,
        pub dst_escrow: ContractAddress,
    }

    #[constructor]
    fn constructor(ref self: ContractState, owner: ContractAddress) {
        self.owner.write(owner);
    }

    #[abi(embed_v0)]
    impl ResolverImpl of IResolver<ContractState> {
        fn create_order(
            ref self: ContractState,
            order: CrossChainOrder
        ) -> felt252 {
            let order_hash = self._compute_order_hash(@order);
            assert(!self.filled_orders.read(order_hash), 'Order already exists');
            
            self.orders.write(order_hash, order);
            
            self.emit(OrderCreated {
                order_hash,
                maker: order.maker,
                making_amount: order.making_amount,
                taking_amount: order.taking_amount,
            });
            
            order_hash
        }

        fn fill_order(
            ref self: ContractState,
            order_hash: felt252,
            escrow_params: EscrowParams
        ) -> bool {
            let order = self.orders.read(order_hash);
            assert(!order.maker.is_zero(), 'Order does not exist');
            assert(!self.filled_orders.read(order_hash), 'Order already filled');
            
            let resolver = get_caller_address();
            
            // Store escrow information
            self.escrows.write(order_hash, escrow_params);
            self.filled_orders.write(order_hash, true);
            
            self.emit(OrderFilled {
                order_hash,
                resolver,
                filled_amount: order.making_amount,
            });
            
            self.emit(EscrowCreated {
                order_hash,
                src_escrow: escrow_params.src_escrow,
                dst_escrow: escrow_params.dst_escrow,
            });
            
            true
        }

        fn cancel_order(ref self: ContractState, order_hash: felt252) -> bool {
            let order = self.orders.read(order_hash);
            assert(!order.maker.is_zero(), 'Order does not exist');
            assert(!self.filled_orders.read(order_hash), 'Order already filled');
            
            let caller = get_caller_address();
            assert(caller == order.maker, 'Only maker can cancel');
            
            // Mark as cancelled (using filled flag for simplicity)
            self.filled_orders.write(order_hash, true);
            
            self.emit(OrderCancelled {
                order_hash,
                maker: order.maker,
            });
            
            true
        }

        fn get_order(self: @ContractState, order_hash: felt252) -> CrossChainOrder {
            self.orders.read(order_hash)
        }

        fn is_order_filled(self: @ContractState, order_hash: felt252) -> bool {
            self.filled_orders.read(order_hash)
        }

        fn get_escrow_params(self: @ContractState, order_hash: felt252) -> EscrowParams {
            self.escrows.read(order_hash)
        }

        fn get_owner(self: @ContractState) -> ContractAddress {
            self.owner.read()
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn _compute_order_hash(self: @ContractState, order: @CrossChainOrder) -> felt252 {
            // Simplified hash computation using Poseidon
            let hash_input = array![
                (*order.maker).into(),
                (*order.making_amount).low.into(),
                (*order.making_amount).high.into(),
                (*order.taking_amount).low.into(),
                (*order.taking_amount).high.into(),
                (*order.maker_asset).into(),
                (*order.taker_asset).into(),
                *order.salt,
                *order.secret_hash,
                (*order.deadline).into(),
                *order.nonce
            ];
            
            core::poseidon::poseidon_hash_span(hash_input.span())
        }
    }
}

