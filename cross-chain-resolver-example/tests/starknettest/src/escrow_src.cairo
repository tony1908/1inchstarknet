#[starknet::contract]
pub mod EscrowSrc {
    use starknet::ContractAddress;
    use starknet::get_caller_address;
    use starknet::get_block_timestamp;
    use starknet::storage::{StoragePointerReadAccess, StoragePointerWriteAccess};
    use core::num::traits::Zero;
    use crate::interfaces::IEscrowSrc;

    #[storage]
    struct Storage {
        withdrawal_timelock: u64,
        maker: ContractAddress,
        resolver: ContractAddress,
        asset: ContractAddress,
        amount: u256,
        secret_hash: felt252,
        safety_deposit: u256,
        is_withdrawn: bool,
        is_cancelled: bool,
        finalized_at: u64,
        creator: ContractAddress,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        Deposited: Deposited,
        Withdrawn: Withdrawn,
        Cancelled: Cancelled,
        Finalized: Finalized,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Deposited {
        #[key]
        pub depositor: ContractAddress,
        pub amount: u256,
        pub safety_deposit: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Withdrawn {
        #[key]
        pub resolver: ContractAddress,
        pub secret: felt252,
        pub amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Cancelled {
        #[key]
        pub maker: ContractAddress,
        pub amount: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Finalized {
        pub timestamp: u64,
    }

    #[constructor]
    fn constructor(ref self: ContractState, withdrawal_timelock: u64) {
        self.withdrawal_timelock.write(withdrawal_timelock);
        self.creator.write(get_caller_address());
    }

    #[abi(embed_v0)]
    impl EscrowSrcImpl of IEscrowSrc<ContractState> {
        fn deposit(
            ref self: ContractState,
            maker: ContractAddress,
            resolver: ContractAddress,
            asset: ContractAddress,
            amount: u256,
            secret_hash: felt252,
            safety_deposit: u256
        ) -> bool {
            assert(self.maker.read().is_zero(), 'Already initialized');
            
            // Store escrow parameters (simplified - no actual token transfer for demo)
            self.maker.write(maker);
            self.resolver.write(resolver);
            self.asset.write(asset);
            self.amount.write(amount);
            self.secret_hash.write(secret_hash);
            self.safety_deposit.write(safety_deposit);
            
            self.emit(Deposited {
                depositor: maker,
                amount,
                safety_deposit,
            });
            
            true
        }

        fn withdraw(ref self: ContractState, secret: felt252) -> bool {
            assert(!self.is_withdrawn.read(), 'Already withdrawn');
            assert(!self.is_cancelled.read(), 'Already cancelled');
            
            // Verify secret hash
            let secret_hash = core::poseidon::poseidon_hash_span(array![secret].span());
            assert(secret_hash == self.secret_hash.read(), 'Invalid secret');
            
            let resolver = self.resolver.read();
            let amount = self.amount.read();
            
            self.is_withdrawn.write(true);
            
            self.emit(Withdrawn {
                resolver,
                secret,
                amount,
            });
            
            true
        }

        fn cancel(ref self: ContractState) -> bool {
            assert(!self.is_withdrawn.read(), 'Already withdrawn');
            assert(!self.is_cancelled.read(), 'Already cancelled');
            
            let current_time = get_block_timestamp();
            let finalized_at = self.finalized_at.read();
            let timelock = self.withdrawal_timelock.read();
            
            // Check if cancellation timelock has passed
            assert(current_time >= finalized_at + timelock, 'Timelock not expired');
            
            let maker = self.maker.read();
            let amount = self.amount.read();
            
            self.is_cancelled.write(true);
            
            self.emit(Cancelled {
                maker,
                amount,
            });
            
            true
        }

        fn finalize(ref self: ContractState) -> bool {
            assert(self.finalized_at.read() == 0, 'Already finalized');
            
            let current_time = get_block_timestamp();
            self.finalized_at.write(current_time);
            
            self.emit(Finalized {
                timestamp: current_time,
            });
            
            true
        }

        fn get_status(self: @ContractState) -> (bool, bool, u64) {
            (self.is_withdrawn.read(), self.is_cancelled.read(), self.finalized_at.read())
        }

        fn get_escrow_info(self: @ContractState) -> (ContractAddress, ContractAddress, ContractAddress, u256, felt252) {
            (
                self.maker.read(),
                self.resolver.read(),
                self.asset.read(),
                self.amount.read(),
                self.secret_hash.read()
            )
        }
    }
}

