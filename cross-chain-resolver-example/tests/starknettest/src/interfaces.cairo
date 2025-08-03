use crate::types::{CrossChainOrder, EscrowParams, EscrowInitialization};

#[starknet::interface]
pub trait IResolver<TContractState> {
    fn create_order(ref self: TContractState, order: CrossChainOrder) -> felt252;
    fn fill_order(ref self: TContractState, order_hash: felt252, escrow_params: EscrowParams) -> bool;
    fn cancel_order(ref self: TContractState, order_hash: felt252) -> bool;
    fn get_order(self: @TContractState, order_hash: felt252) -> CrossChainOrder;
    fn is_order_filled(self: @TContractState, order_hash: felt252) -> bool;
    fn get_escrow_params(self: @TContractState, order_hash: felt252) -> EscrowParams;
    fn get_owner(self: @TContractState) -> starknet::ContractAddress;
}

#[starknet::interface]
pub trait IEscrowFactory<TContractState> {
    fn deploy_src_escrow(ref self: TContractState, initialization: EscrowInitialization) -> starknet::ContractAddress;
    fn deploy_dst_escrow(ref self: TContractState, initialization: EscrowInitialization) -> starknet::ContractAddress;
    fn get_escrow_address(self: @TContractState, escrow_id: felt252) -> starknet::ContractAddress;
    fn get_src_escrow_class_hash(self: @TContractState) -> starknet::ClassHash;
    fn get_dst_escrow_class_hash(self: @TContractState) -> starknet::ClassHash;
    fn get_owner(self: @TContractState) -> starknet::ContractAddress;
}

#[starknet::interface]
pub trait IEscrowSrc<TContractState> {
    fn deposit(
        ref self: TContractState,
        maker: starknet::ContractAddress,
        resolver: starknet::ContractAddress,
        asset: starknet::ContractAddress,
        amount: u256,
        secret_hash: felt252,
        safety_deposit: u256
    ) -> bool;
    fn withdraw(ref self: TContractState, secret: felt252) -> bool;
    fn cancel(ref self: TContractState) -> bool;
    fn finalize(ref self: TContractState) -> bool;
    fn get_status(self: @TContractState) -> (bool, bool, u64);
    fn get_escrow_info(self: @TContractState) -> (starknet::ContractAddress, starknet::ContractAddress, starknet::ContractAddress, u256, felt252);
}

#[starknet::interface]
pub trait IEscrowDst<TContractState> {
    fn deposit(
        ref self: TContractState,
        maker: starknet::ContractAddress,
        resolver: starknet::ContractAddress,
        asset: starknet::ContractAddress,
        amount: u256,
        secret_hash: felt252,
        safety_deposit: u256
    ) -> bool;
    fn withdraw(ref self: TContractState, secret: felt252) -> bool;
    fn cancel(ref self: TContractState) -> bool;
    fn finalize(ref self: TContractState) -> bool;
    fn get_status(self: @TContractState) -> (bool, bool, u64);
    fn get_escrow_info(self: @TContractState) -> (starknet::ContractAddress, starknet::ContractAddress, starknet::ContractAddress, u256, felt252);
}