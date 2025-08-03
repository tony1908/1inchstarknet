#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct Timelocks {
    pub finality: u64,
    pub src_withdrawal: u64,
    pub dst_withdrawal: u64,
    pub src_cancellation: u64,
    pub dst_cancellation: u64,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct Immutables {
    pub maker_asset: starknet::ContractAddress,
    pub taker_asset: starknet::ContractAddress, 
    pub src_receiver: starknet::ContractAddress,
    pub dst_receiver: starknet::ContractAddress,
    pub amount: u256,
    pub dst_amount: u256,
    pub secret_hash: felt252,
    pub salt: felt252,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct EscrowRanking {
    pub maker: starknet::ContractAddress,
    pub resolver: starknet::ContractAddress,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct EscrowInitialization {
    pub timelocks: Timelocks,
    pub immutables: Immutables,
    pub ranking: EscrowRanking,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct CrossChainOrder {
    pub maker: starknet::ContractAddress,
    pub making_amount: u256,
    pub taking_amount: u256,
    pub maker_asset: starknet::ContractAddress,
    pub taker_asset: starknet::ContractAddress,
    pub salt: felt252,
    pub secret_hash: felt252,
    pub deadline: u64,
    pub nonce: felt252,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct EscrowParams {
    pub src_escrow: starknet::ContractAddress,
    pub dst_escrow: starknet::ContractAddress,
    pub src_amount: u256,
    pub dst_amount: u256,
    pub safety_deposit: u256,
}