#[starknet::contract]
pub mod EscrowFactory {
    use starknet::ContractAddress;
    use starknet::get_caller_address;
    use starknet::storage::{Map, StorageMapReadAccess, StorageMapWriteAccess, StoragePointerReadAccess, StoragePointerWriteAccess};
    use crate::types::{EscrowInitialization, Timelocks, Immutables, EscrowRanking};
    use crate::interfaces::IEscrowFactory;

    #[storage]
    struct Storage {
        owner: ContractAddress,
        src_escrow_class_hash: starknet::ClassHash,
        dst_escrow_class_hash: starknet::ClassHash,
        deployed_escrows: Map<felt252, ContractAddress>,
        escrow_counter: u256,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        EscrowDeployed: EscrowDeployed,
    }

    #[derive(Drop, starknet::Event)]
    pub struct EscrowDeployed {
        #[key]
        pub escrow_id: felt252,
        #[key]
        pub escrow_address: ContractAddress,
        pub escrow_type: felt252, // 'src' or 'dst'
    }

    #[constructor]
    fn constructor(
        ref self: ContractState,
        owner: ContractAddress,
        src_escrow_class_hash: starknet::ClassHash,
        dst_escrow_class_hash: starknet::ClassHash
    ) {
        self.owner.write(owner);
        self.src_escrow_class_hash.write(src_escrow_class_hash);
        self.dst_escrow_class_hash.write(dst_escrow_class_hash);
        self.escrow_counter.write(0);
    }

    #[abi(embed_v0)]
    impl EscrowFactoryImpl of IEscrowFactory<ContractState> {
        fn deploy_src_escrow(
            ref self: ContractState,
            initialization: EscrowInitialization
        ) -> ContractAddress {
            let escrow_id = self._generate_escrow_id();
            let class_hash = self.src_escrow_class_hash.read();
            
            // In a full implementation, this would deploy using syscalls
            // For now, we simulate deployment
            let mock_address: ContractAddress = (escrow_id.try_into().unwrap());
            
            self.deployed_escrows.write(escrow_id, mock_address);
            
            self.emit(EscrowDeployed {
                escrow_id,
                escrow_address: mock_address,
                escrow_type: 'src',
            });
            
            mock_address
        }

        fn deploy_dst_escrow(
            ref self: ContractState,
            initialization: EscrowInitialization
        ) -> ContractAddress {
            let escrow_id = self._generate_escrow_id();
            let class_hash = self.dst_escrow_class_hash.read();
            
            // In a full implementation, this would deploy using syscalls
            // For now, we simulate deployment
            let mock_address: ContractAddress = (escrow_id.try_into().unwrap());
            
            self.deployed_escrows.write(escrow_id, mock_address);
            
            self.emit(EscrowDeployed {
                escrow_id,
                escrow_address: mock_address,
                escrow_type: 'dst',
            });
            
            mock_address
        }

        fn get_escrow_address(self: @ContractState, escrow_id: felt252) -> ContractAddress {
            self.deployed_escrows.read(escrow_id)
        }

        fn get_src_escrow_class_hash(self: @ContractState) -> starknet::ClassHash {
            self.src_escrow_class_hash.read()
        }

        fn get_dst_escrow_class_hash(self: @ContractState) -> starknet::ClassHash {
            self.dst_escrow_class_hash.read()
        }

        fn get_owner(self: @ContractState) -> ContractAddress {
            self.owner.read()
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn _generate_escrow_id(ref self: ContractState) -> felt252 {
            let current_counter = self.escrow_counter.read();
            let new_counter = current_counter + 1;
            self.escrow_counter.write(new_counter);
            
            // Generate unique ID
            let hash_input = array![
                new_counter.low.into(),
                new_counter.high.into(),
                starknet::get_block_timestamp().into(),
                get_caller_address().into()
            ];
            
            core::poseidon::poseidon_hash_span(hash_input.span())
        }
    }
}

