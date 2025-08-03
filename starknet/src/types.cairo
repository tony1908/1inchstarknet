use starknet::ContractAddress;

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct Timelocks {
    pub finality: u64,
    pub src_withdrawal: u64,
    pub src_public_withdrawal: u64,
    pub src_cancellation: u64,
    pub src_public_cancellation: u64,
    pub dst_withdrawal: u64,
    pub dst_public_withdrawal: u64,
    pub dst_cancellation: u64,
}

#[derive(Drop, Copy, Serde, starknet::Store)]
pub struct Immutables {
    pub order_hash: felt252,
    pub hashlock: felt252,  // Hash of the secret
    pub maker: ContractAddress,
    pub taker: ContractAddress,
    pub token: ContractAddress,
    pub amount: u256,
    pub safety_deposit: u256,
    pub timelocks: Timelocks,
}

#[derive(Drop, Copy, Serde)]
pub struct CrossChainOrderData {
    pub src_chain_id: felt252,
    pub dst_chain_id: felt252,
    pub src_token: ContractAddress,
    pub dst_token: ContractAddress,
    pub src_amount: u256,
    pub dst_amount: u256,
    pub maker: ContractAddress,
    pub receiver: ContractAddress,
    pub nonce: felt252,
    pub deadline: u64,
}

#[derive(Drop, Copy, Serde)]
pub struct AuctionParams {
    pub start_timestamp: u64,
    pub auction_start_rate: u256,
    pub minimum_return_amount: u256,
    pub decrease_rate: u256,
    pub waiting_period: u64,
}

pub trait TimelocksLib {
    fn new(
        finality_delay: u64,
        withdrawal_delay: u64,
        public_withdrawal_delay: u64,
        cancellation_delay: u64,
        public_cancellation_delay: u64
    ) -> Timelocks;
    
    fn get_stage_time(self: @Timelocks, stage: TimeStage) -> u64;
}

#[derive(Drop, Copy)]
pub enum TimeStage {
    SrcWithdrawal,
    SrcPublicWithdrawal,
    SrcCancellation,
    SrcPublicCancellation,
    DstWithdrawal,
    DstPublicWithdrawal,
    DstCancellation,
}

impl TimelocksLibImpl of TimelocksLib {
    fn new(
        finality_delay: u64,
        withdrawal_delay: u64,
        public_withdrawal_delay: u64,
        cancellation_delay: u64,
        public_cancellation_delay: u64
    ) -> Timelocks {
        let base_time = starknet::get_block_timestamp();
        Timelocks {
            finality: base_time + finality_delay,
            src_withdrawal: base_time + finality_delay + withdrawal_delay,
            src_public_withdrawal: base_time + finality_delay + public_withdrawal_delay,
            src_cancellation: base_time + finality_delay + cancellation_delay,
            src_public_cancellation: base_time + finality_delay + public_cancellation_delay,
            dst_withdrawal: base_time + finality_delay + withdrawal_delay,
            dst_public_withdrawal: base_time + finality_delay + public_withdrawal_delay,
            dst_cancellation: base_time + finality_delay + cancellation_delay,
        }
    }
    
    fn get_stage_time(self: @Timelocks, stage: TimeStage) -> u64 {
        match stage {
            TimeStage::SrcWithdrawal => *self.src_withdrawal,
            TimeStage::SrcPublicWithdrawal => *self.src_public_withdrawal,
            TimeStage::SrcCancellation => *self.src_cancellation,
            TimeStage::SrcPublicCancellation => *self.src_public_cancellation,
            TimeStage::DstWithdrawal => *self.dst_withdrawal,
            TimeStage::DstPublicWithdrawal => *self.dst_public_withdrawal,
            TimeStage::DstCancellation => *self.dst_cancellation,
        }
    }
}