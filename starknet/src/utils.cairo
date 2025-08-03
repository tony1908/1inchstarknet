use starknet::ContractAddress;
use crate::erc20::{IERC20Dispatcher, IERC20DispatcherTrait};
use core::num::traits::Zero;
use core::poseidon::poseidon_hash_span;

pub fn keccak_hash(data: felt252) -> felt252 {
    // Use poseidon hash instead of keccak for now (keccak requires different import)
    let mut hash_data = array![];
    hash_data.append(data);
    poseidon_hash_span(hash_data.span())
}

pub fn transfer_tokens(token: ContractAddress, to: ContractAddress, amount: u256) {
    if token.is_zero() {
        // Handle native token transfer - not directly supported in Cairo
        // Would need to use a different mechanism
        panic!("Native token transfer not implemented");
    } else {
        // Handle ERC20 token transfer
        let erc20 = IERC20Dispatcher { contract_address: token };
        erc20.transfer(to, amount);
    }
}

pub fn validate_secret(secret: felt252, hashlock: felt252) -> bool {
    keccak_hash(secret) == hashlock
}

pub fn current_timestamp() -> u64 {
    starknet::get_block_timestamp()
}

pub fn validate_timelock(required_time: u64, before: bool) -> bool {
    let current_time = current_timestamp();
    if before {
        current_time < required_time
    } else {
        current_time >= required_time
    }
}