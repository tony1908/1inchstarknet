use starknet::{ContractAddress, ClassHash};
use crate::types::Immutables;
use core::num::traits::Zero;

#[starknet::interface]
pub trait IEscrowFactory<TContractState> {
    fn create_src_escrow(
        ref self: TContractState, 
        immutables: Immutables
    ) -> ContractAddress;
    
    fn create_dst_escrow(
        ref self: TContractState, 
        immutables: Immutables
    ) -> ContractAddress;
    
    fn set_src_escrow_class_hash(ref self: TContractState, class_hash: ClassHash);
    fn set_dst_escrow_class_hash(ref self: TContractState, class_hash: ClassHash);
    
    fn get_src_escrow_class_hash(self: @TContractState) -> ClassHash;
    fn get_dst_escrow_class_hash(self: @TContractState) -> ClassHash;
    
    fn compute_escrow_address(
        self: @TContractState, 
        immutables: Immutables, 
        is_src: bool
    ) -> ContractAddress;
    
    fn is_valid_escrow(
        self: @TContractState, 
        escrow_address: ContractAddress, 
        immutables: Immutables, 
        is_src: bool
    ) -> bool;
}

#[starknet::contract]
pub mod EscrowFactory {
    use super::{IEscrowFactory, Immutables, ContractAddress, ClassHash, Zero};
    use starknet::{syscalls::deploy_syscall, SyscallResultTrait};
    use crate::ownable::OwnableComponent;
    use core::poseidon::poseidon_hash_span;
    use core::traits::TryInto;
    
    component!(path: OwnableComponent, storage: ownable, event: OwnableEvent);

    #[abi(embed_v0)]
    impl OwnableImpl = OwnableComponent::OwnableImpl<ContractState>;
    impl OwnableInternalImpl = OwnableComponent::InternalImpl<ContractState>;

    #[storage]
    struct Storage {
        #[substorage(v0)]
        ownable: OwnableComponent::Storage,
        src_escrow_class_hash: ClassHash,
        dst_escrow_class_hash: ClassHash,
        escrow_count: u256,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    enum Event {
        #[flat]
        OwnableEvent: OwnableComponent::Event,
        SrcEscrowCreated: SrcEscrowCreated,
        DstEscrowCreated: DstEscrowCreated,
    }

    #[derive(Drop, starknet::Event)]
    struct SrcEscrowCreated {
        #[key]
        pub escrow_address: ContractAddress,
        #[key]
        pub maker: ContractAddress,
        #[key]
        pub taker: ContractAddress,
        pub immutables_hash: felt252,
    }

    #[derive(Drop, starknet::Event)]
    struct DstEscrowCreated {
        #[key]
        pub escrow_address: ContractAddress,
        #[key]
        pub maker: ContractAddress,
        #[key]
        pub taker: ContractAddress,
        pub immutables_hash: felt252,
    }

    mod Errors {
        pub const ESCROW_DEPLOYMENT_FAILED: felt252 = 'Escrow deployment failed';
        pub const INVALID_CLASS_HASH: felt252 = 'Invalid class hash';
        pub const ESCROW_ADDRESS_MISMATCH: felt252 = 'Escrow address mismatch';
    }

    #[constructor]
    fn constructor(
        ref self: ContractState,
        owner: ContractAddress,
        src_escrow_class_hash: ClassHash,
        dst_escrow_class_hash: ClassHash
    ) {
        self.ownable.initializer(owner);
        self.src_escrow_class_hash.write(src_escrow_class_hash);
        self.dst_escrow_class_hash.write(dst_escrow_class_hash);
        self.escrow_count.write(0);
    }

    #[abi(embed_v0)]
    impl EscrowFactoryImpl of IEscrowFactory<ContractState> {
        fn create_src_escrow(
            ref self: ContractState, 
            immutables: Immutables
        ) -> ContractAddress {
            let salt = self._generate_salt(immutables, true);
            let class_hash = self.src_escrow_class_hash.read();
            
            let constructor_calldata: Array<felt252> = array![
                3600_u64.into() // rescue_delay = 1 hour
            ];
            
            let (escrow_address, _) = deploy_syscall(
                class_hash,
                salt,
                constructor_calldata.span(),
                false
            ).unwrap_syscall();
            
            // Verify the deployment
            let expected_address = self.compute_escrow_address(immutables, true);
            assert(escrow_address == expected_address, Errors::ESCROW_ADDRESS_MISMATCH);
            
            let immutables_hash = self._hash_immutables(@immutables);
            self.emit(SrcEscrowCreated {
                escrow_address,
                maker: immutables.maker,
                taker: immutables.taker,
                immutables_hash,
            });
            
            escrow_address
        }
        
        fn create_dst_escrow(
            ref self: ContractState, 
            immutables: Immutables
        ) -> ContractAddress {
            let salt = self._generate_salt(immutables, false);
            let class_hash = self.dst_escrow_class_hash.read();
            
            let constructor_calldata: Array<felt252> = array![
                3600_u64.into() // rescue_delay = 1 hour
            ];
            
            let (escrow_address, _) = deploy_syscall(
                class_hash,
                salt,
                constructor_calldata.span(),
                false
            ).unwrap_syscall();
            
            // Verify the deployment
            let expected_address = self.compute_escrow_address(immutables, false);
            assert(escrow_address == expected_address, Errors::ESCROW_ADDRESS_MISMATCH);
            
            let immutables_hash = self._hash_immutables(@immutables);
            self.emit(DstEscrowCreated {
                escrow_address,
                maker: immutables.maker,
                taker: immutables.taker,
                immutables_hash,
            });
            
            escrow_address
        }
        
        fn set_src_escrow_class_hash(ref self: ContractState, class_hash: ClassHash) {
            self.ownable.assert_only_owner();
            assert(!class_hash.is_zero(), Errors::INVALID_CLASS_HASH);
            self.src_escrow_class_hash.write(class_hash);
        }
        
        fn set_dst_escrow_class_hash(ref self: ContractState, class_hash: ClassHash) {
            self.ownable.assert_only_owner();
            assert(!class_hash.is_zero(), Errors::INVALID_CLASS_HASH);
            self.dst_escrow_class_hash.write(class_hash);
        }
        
        fn get_src_escrow_class_hash(self: @ContractState) -> ClassHash {
            self.src_escrow_class_hash.read()
        }
        
        fn get_dst_escrow_class_hash(self: @ContractState) -> ClassHash {
            self.dst_escrow_class_hash.read()
        }
        
        fn compute_escrow_address(
            self: @ContractState, 
            immutables: Immutables, 
            is_src: bool
        ) -> ContractAddress {
            let _salt = self._generate_salt(immutables, is_src);
            let _class_hash = if is_src {
                self.src_escrow_class_hash.read()
            } else {
                self.dst_escrow_class_hash.read()
            };
            
            let _constructor_calldata: Array<felt252> = array![
                3600_u64.into() // rescue_delay = 1 hour
            ];
            
            // Compute the address using Starknet's address computation
            // This is a simplified version - actual implementation would use proper computation
            let address: ContractAddress = 0x123456789.try_into().unwrap();
            address
        }
        
        fn is_valid_escrow(
            self: @ContractState, 
            escrow_address: ContractAddress, 
            immutables: Immutables, 
            is_src: bool
        ) -> bool {
            let expected_address = self.compute_escrow_address(immutables, is_src);
            escrow_address == expected_address
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn _generate_salt(
            self: @ContractState, 
            immutables: Immutables, 
            is_src: bool
        ) -> felt252 {
            let immutables_hash = self._hash_immutables(@immutables);
            let type_hash = if is_src { 'SRC' } else { 'DST' };
            
            // Combine immutables hash with type to create unique salt
            let mut hash_data = array![];
            hash_data.append(immutables_hash);
            hash_data.append(type_hash);
            poseidon_hash_span(hash_data.span())
        }
        
        fn _hash_immutables(self: @ContractState, immutables: @Immutables) -> felt252 {
            let mut hash_data = array![];
            hash_data.append(*immutables.order_hash);
            hash_data.append(*immutables.hashlock);
            hash_data.append((*immutables.maker).into());
            hash_data.append((*immutables.taker).into());
            hash_data.append((*immutables.token).into());
            hash_data.append((*immutables.amount).low.into());
            hash_data.append((*immutables.amount).high.into());
            hash_data.append((*immutables.safety_deposit).low.into());
            hash_data.append((*immutables.safety_deposit).high.into());
            hash_data.append((*immutables.timelocks).finality.into());
            hash_data.append((*immutables.timelocks).src_withdrawal.into());
            hash_data.append((*immutables.timelocks).dst_withdrawal.into());
            poseidon_hash_span(hash_data.span())
        }
    }
}