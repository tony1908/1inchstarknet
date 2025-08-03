use starknet::ContractAddress;
use crate::types::Immutables;

#[starknet::interface]
pub trait IBaseEscrow<TContractState> {
    fn withdraw(ref self: TContractState, secret: felt252, immutables: Immutables);
    fn cancel(ref self: TContractState, immutables: Immutables);
    fn rescue_funds(
        ref self: TContractState, 
        token: ContractAddress, 
        amount: u256, 
        immutables: Immutables
    );
    fn get_factory(self: @TContractState) -> ContractAddress;
    fn get_rescue_delay(self: @TContractState) -> u64;
}

#[starknet::component]
pub mod BaseEscrowComponent {
    use super::{IBaseEscrow, Immutables, ContractAddress};
    use crate::utils::{validate_secret, validate_timelock, transfer_tokens};
    
    #[storage]
    struct Storage {
        factory: ContractAddress,
        rescue_delay: u64,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        EscrowCancelled: EscrowCancelled,
        FundsRescued: FundsRescued,
        Withdrawal: Withdrawal,
    }

    #[derive(Drop, starknet::Event)]
    pub struct EscrowCancelled {}

    #[derive(Drop, starknet::Event)]
    pub struct FundsRescued {
        #[key]
        pub token: ContractAddress,
        pub amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Withdrawal {
        #[key]
        pub secret: felt252,
    }

    mod Errors {
        pub const INVALID_CALLER: felt252 = 'Invalid caller';
        pub const INVALID_SECRET: felt252 = 'Invalid secret';
        pub const INVALID_TIME: felt252 = 'Invalid time';
        pub const INVALID_IMMUTABLES: felt252 = 'Invalid immutables';
        pub const NATIVE_TOKEN_SEND_FAILURE: felt252 = 'Native token send failure';
    }

    #[embeddable_as(BaseEscrowImpl)]
    impl BaseEscrow<
        TContractState, +HasComponent<TContractState>
    > of IBaseEscrow<ComponentState<TContractState>> {
        fn withdraw(ref self: ComponentState<TContractState>, secret: felt252, immutables: Immutables) {
            panic!("Must be implemented in derived contract");
        }

        fn cancel(ref self: ComponentState<TContractState>, immutables: Immutables) {
            panic!("Must be implemented in derived contract");
        }

        fn rescue_funds(
            ref self: ComponentState<TContractState>, 
            token: ContractAddress, 
            amount: u256, 
            immutables: Immutables
        ) {
            self._only_taker(@immutables);
            self._validate_immutables(@immutables);
            
            let rescue_start_time = immutables.timelocks.finality + self.rescue_delay.read();
            assert(validate_timelock(rescue_start_time, false), Errors::INVALID_TIME);
            
            transfer_tokens(token, starknet::get_caller_address(), amount);
            self.emit(FundsRescued { token, amount });
        }

        fn get_factory(self: @ComponentState<TContractState>) -> ContractAddress {
            self.factory.read()
        }

        fn get_rescue_delay(self: @ComponentState<TContractState>) -> u64 {
            self.rescue_delay.read()
        }
    }
    
    #[generate_trait]
    pub impl InternalImpl<
        TContractState, +HasComponent<TContractState>
    > of InternalTrait<TContractState> {
        fn initializer(
            ref self: ComponentState<TContractState>, 
            rescue_delay: u64
        ) {
            self.factory.write(starknet::get_caller_address());
            self.rescue_delay.write(rescue_delay);
        }
        
        fn _only_taker(self: @ComponentState<TContractState>, immutables: @Immutables) {
            assert(starknet::get_caller_address() == *immutables.taker, Errors::INVALID_CALLER);
        }
        
        fn _validate_secret(
            self: @ComponentState<TContractState>, 
            secret: felt252, 
            immutables: @Immutables
        ) {
            assert(validate_secret(secret, *immutables.hashlock), Errors::INVALID_SECRET);
        }
        
        fn _validate_immutables(self: @ComponentState<TContractState>, immutables: @Immutables) {
            // In a real implementation, this would validate the immutables hash
            // against the contract's expected hash
        }
        
        fn _validate_time_after(self: @ComponentState<TContractState>, time: u64) {
            assert(validate_timelock(time, false), Errors::INVALID_TIME);
        }
        
        fn _validate_time_before(self: @ComponentState<TContractState>, time: u64) {
            assert(validate_timelock(time, true), Errors::INVALID_TIME);
        }
    }
}