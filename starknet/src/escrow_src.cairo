use starknet::ContractAddress;
use crate::types::{Immutables, TimeStage, TimelocksLib};
use core::num::traits::Zero;

#[starknet::interface]
pub trait IEscrowSrc<TContractState> {
    fn withdraw_to(
        ref self: TContractState, 
        secret: felt252, 
        target: ContractAddress, 
        immutables: Immutables
    );
    fn public_withdraw(ref self: TContractState, secret: felt252, immutables: Immutables);
    fn public_cancel(ref self: TContractState, immutables: Immutables);
}

#[starknet::contract]
pub mod EscrowSrc {
    use super::{IEscrowSrc, Immutables, ContractAddress, TimeStage, TimelocksLib, Zero};
    use crate::base_escrow::{BaseEscrowComponent, IBaseEscrow};
    use crate::erc20::{IERC20Dispatcher, IERC20DispatcherTrait};
    
    component!(path: BaseEscrowComponent, storage: base_escrow, event: BaseEscrowEvent);
    
    // Only use internal impl
    impl BaseEscrowInternalImpl = BaseEscrowComponent::InternalImpl<ContractState>;

    #[storage]
    struct Storage {
        #[substorage(v0)]
        base_escrow: BaseEscrowComponent::Storage,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    enum Event {
        #[flat]
        BaseEscrowEvent: BaseEscrowComponent::Event,
    }

    #[constructor]
    fn constructor(ref self: ContractState, rescue_delay: u64) {
        self.base_escrow.initializer(rescue_delay);
    }

    #[abi(embed_v0)]
    impl EscrowSrcImpl of IEscrowSrc<ContractState> {
        fn withdraw_to(
            ref self: ContractState, 
            secret: felt252, 
            target: ContractAddress, 
            immutables: Immutables
        ) {
            self.base_escrow._only_taker(@immutables);
            self.base_escrow._validate_time_after(immutables.timelocks.get_stage_time(TimeStage::SrcWithdrawal));
            self.base_escrow._validate_time_before(immutables.timelocks.get_stage_time(TimeStage::SrcCancellation));
            
            self._withdraw_to(secret, target, immutables);
        }

        fn public_withdraw(ref self: ContractState, secret: felt252, immutables: Immutables) {
            self.base_escrow._validate_time_after(immutables.timelocks.get_stage_time(TimeStage::SrcPublicWithdrawal));
            self.base_escrow._validate_time_before(immutables.timelocks.get_stage_time(TimeStage::SrcCancellation));
            
            self._withdraw_to(secret, immutables.taker, immutables);
        }

        fn public_cancel(ref self: ContractState, immutables: Immutables) {
            self.base_escrow._validate_time_after(immutables.timelocks.get_stage_time(TimeStage::SrcPublicCancellation));
            
            self._cancel(immutables);
        }
    }

    #[abi(embed_v0)]
    impl BaseEscrowImpl of IBaseEscrow<ContractState> {
        fn withdraw(ref self: ContractState, secret: felt252, immutables: Immutables) {
            self.base_escrow._only_taker(@immutables);
            self.base_escrow._validate_time_after(immutables.timelocks.get_stage_time(TimeStage::SrcWithdrawal));
            self.base_escrow._validate_time_before(immutables.timelocks.get_stage_time(TimeStage::SrcCancellation));
            
            self._withdraw_to(secret, starknet::get_caller_address(), immutables);
        }

        fn cancel(ref self: ContractState, immutables: Immutables) {
            self.base_escrow._only_taker(@immutables);
            self.base_escrow._validate_time_after(immutables.timelocks.get_stage_time(TimeStage::SrcCancellation));
            
            self._cancel(immutables);
        }

        fn rescue_funds(
            ref self: ContractState, 
            token: ContractAddress, 
            amount: u256, 
            immutables: Immutables
        ) {
            self.base_escrow.rescue_funds(token, amount, immutables);
        }

        fn get_factory(self: @ContractState) -> ContractAddress {
            self.base_escrow.get_factory()
        }

        fn get_rescue_delay(self: @ContractState) -> u64 {
            self.base_escrow.get_rescue_delay()
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn _withdraw_to(
            ref self: ContractState, 
            secret: felt252, 
            target: ContractAddress, 
            immutables: Immutables
        ) {
            self.base_escrow._validate_immutables(@immutables);
            self.base_escrow._validate_secret(secret, @immutables);
            
            // Transfer ERC20 tokens to target
            if !immutables.token.is_zero() {
                let erc20 = IERC20Dispatcher { contract_address: immutables.token };
                erc20.transfer(target, immutables.amount);
            }
            
            // Transfer safety deposit to caller would happen here
            // In Cairo, native token transfers are handled differently
            
            self.base_escrow.emit(BaseEscrowComponent::Withdrawal { secret });
        }

        fn _cancel(ref self: ContractState, immutables: Immutables) {
            self.base_escrow._validate_immutables(@immutables);
            
            // Transfer ERC20 tokens back to maker
            if !immutables.token.is_zero() {
                let erc20 = IERC20Dispatcher { contract_address: immutables.token };
                erc20.transfer(immutables.maker, immutables.amount);
            }
            
            // Transfer safety deposit to caller would happen here
            
            self.base_escrow.emit(BaseEscrowComponent::EscrowCancelled {});
        }
    }
}