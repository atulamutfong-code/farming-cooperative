;; Tokenized Community Farming Cooperative
;; A decentralized profit-sharing system for communal farming

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-farm-inactive (err u105))
(define-constant err-farm-active (err u106))
(define-constant err-no-stake (err u107))
(define-constant err-early-withdrawal (err u108))
(define-constant err-invalid-amount (err u109))
(define-constant err-calculation-error (err u110))
(define-constant err-unauthorized (err u111))
(define-constant err-farm-ended (err u112))
(define-constant err-invalid-parameters (err u113))

;; Penalty percentage for early withdrawal (10%)
(define-constant early-withdrawal-penalty u10)
(define-constant percentage-base u100)

;; Maximum values for safety
(define-constant max-profit-rate u1000)
(define-constant max-duration u52560000)

;; Data Variables
(define-data-var farm-nonce uint u0)
(define-data-var total-farms-created uint u0)
(define-data-var platform-fee-percentage uint u5)
(define-data-var accumulated-platform-fees uint u0)

;; Data Maps

;; Farm structure: stores all farm configuration and state
(define-map farms
    uint
    {
        creator: principal,
        name: (string-ascii 50),
        total-staked: uint,
        total-profit-distributed: uint,
        minimum-stake: uint,
        profit-rate: uint,
        start-block: uint,
        end-block: uint,
        active: bool,
        participant-count: uint,
        penalty-pool: uint
    }
)

;; Member stake in specific farm
(define-map member-stakes
    { farm-id: uint, member: principal }
    {
        amount: uint,
        stake-block: uint,
        last-claim-block: uint,
        total-claimed: uint,
        locked: bool
    }
)

;; Member profit tracking
(define-map member-profits
    { farm-id: uint, member: principal }
    uint
)

;; Farm profit pool tracking
(define-map farm-profit-pools
    uint
    uint
)

;; Member voting power
(define-map voting-power
    { farm-id: uint, member: principal }
    uint
)

;; Governance proposals
(define-map proposals
    { farm-id: uint, proposal-id: uint }
    {
        proposer: principal,
        description: (string-ascii 200),
        yes-votes: uint,
        no-votes: uint,
        end-block: uint,
        executed: bool
    }
)

;; Member votes on proposals
(define-map member-votes
    { farm-id: uint, proposal-id: uint, member: principal }
    bool
)

;; Read-only functions

(define-read-only (get-farm (farm-id uint))
    (map-get? farms farm-id)
)

(define-read-only (get-member-stake (farm-id uint) (member principal))
    (map-get? member-stakes { farm-id: farm-id, member: member })
)

(define-read-only (get-member-profit (farm-id uint) (member principal))
    (default-to u0 (map-get? member-profits { farm-id: farm-id, member: member }))
)

(define-read-only (get-farm-profit-pool (farm-id uint))
    (default-to u0 (map-get? farm-profit-pools farm-id))
)

(define-read-only (get-total-farms)
    (var-get total-farms-created)
)

(define-read-only (get-platform-fees)
    (var-get accumulated-platform-fees)
)

(define-read-only (get-voting-power (farm-id uint) (member principal))
    (default-to u0 (map-get? voting-power { farm-id: farm-id, member: member }))
)

(define-read-only (calculate-pending-rewards (farm-id uint) (member principal))
    (let
        (
            (stake-info (unwrap! (get-member-stake farm-id member) (err err-no-stake)))
            (farm-info (unwrap! (get-farm farm-id) (err err-not-found)))
            (stake-amount (get amount stake-info))
            (last-claim (get last-claim-block stake-info))
            (total-staked (get total-staked farm-info))
            (profit-pool (get-farm-profit-pool farm-id))
            (blocks-elapsed (- stacks-block-height last-claim))
        )
        (if (is-eq total-staked u0)
            (ok u0)
            (let
                (
                    (member-share (/ (* profit-pool stake-amount) total-staked))
                    (time-bonus (/ (* member-share blocks-elapsed) u1000))
                )
                (ok (+ member-share time-bonus))
            )
        )
    )
)

(define-read-only (get-member-stats (farm-id uint) (member principal))
    (let
        (
            (stake-info (get-member-stake farm-id member))
            (profit-amount (get-member-profit farm-id member))
            (vote-power (get-voting-power farm-id member))
        )
        (ok {
            stake: stake-info,
            profit: profit-amount,
            voting-power: vote-power
        })
    )
)

;; Private functions

(define-private (calculate-penalty (amount uint))
    (/ (* amount early-withdrawal-penalty) percentage-base)
)

(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) percentage-base)
)

(define-private (update-voting-power (farm-id uint) (member principal) (stake-amount uint))
    (begin
        (map-set voting-power
            { farm-id: farm-id, member: member }
            stake-amount
        )
        true
    )
)

;; Public functions

;; Create a new farm
(define-public (create-farm 
    (name (string-ascii 50))
    (minimum-stake uint)
    (profit-rate uint)
    (duration uint)
)
    (let
        (
            (farm-id (var-get farm-nonce))
            (end-block (+ stacks-block-height duration))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> minimum-stake u0) err-invalid-parameters)
        (asserts! (<= profit-rate max-profit-rate) err-invalid-parameters)
        (asserts! (and (> duration u0) (<= duration max-duration)) err-invalid-parameters)
        
        (map-set farms farm-id {
            creator: tx-sender,
            name: name,
            total-staked: u0,
            total-profit-distributed: u0,
            minimum-stake: minimum-stake,
            profit-rate: profit-rate,
            start-block: stacks-block-height,
            end-block: end-block,
            active: true,
            participant-count: u0,
            penalty-pool: u0
        })
        
        (map-set farm-profit-pools farm-id u0)
        (var-set farm-nonce (+ farm-id u1))
        (var-set total-farms-created (+ (var-get total-farms-created) u1))
        (ok farm-id)
    )
)

;; Stake tokens into a farm
(define-public (stake-to-farm (farm-id uint) (amount uint))
    (let
        (
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
            (existing-stake (get-member-stake farm-id tx-sender))
            (current-stake-amount (match existing-stake
                stake-data (get amount stake-data)
                u0
            ))
            (current-total-claimed (match existing-stake
                stake-data (get total-claimed stake-data)
                u0
            ))
            (new-stake-amount (+ current-stake-amount amount))
        )
        (asserts! (get active farm-info) err-farm-inactive)
        (asserts! (< stacks-block-height (get end-block farm-info)) err-farm-ended)
        (asserts! (>= amount (get minimum-stake farm-info)) err-insufficient-stake)
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Update or create stake
        (map-set member-stakes
            { farm-id: farm-id, member: tx-sender }
            {
                amount: new-stake-amount,
                stake-block: stacks-block-height,
                last-claim-block: stacks-block-height,
                total-claimed: current-total-claimed,
                locked: true
            }
        )
        
        ;; Update farm totals
        (map-set farms farm-id
            (merge farm-info {
                total-staked: (+ (get total-staked farm-info) amount),
                participant-count: (if (is-none existing-stake) 
                    (+ (get participant-count farm-info) u1)
                    (get participant-count farm-info)
                )
            })
        )
        
        ;; Update voting power
        (update-voting-power farm-id tx-sender new-stake-amount)
        
        (ok true)
    )
)

;; Add profit to farm pool
(define-public (add-profit-to-farm (farm-id uint) (amount uint))
    (let
        (
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
            (current-pool (get-farm-profit-pool farm-id))
            (platform-fee (calculate-platform-fee amount))
            (net-profit (- amount platform-fee))
        )
        (asserts! (is-eq tx-sender (get creator farm-info)) err-unauthorized)
        (asserts! (get active farm-info) err-farm-inactive)
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Add to profit pool
        (map-set farm-profit-pools farm-id (+ current-pool net-profit))
        
        ;; Accumulate platform fees
        (var-set accumulated-platform-fees (+ (var-get accumulated-platform-fees) platform-fee))
        
        (ok true)
    )
)

;; Claim accumulated profits
(define-public (claim-profits (farm-id uint))
    (let
        (
            (stake-info (unwrap! (get-member-stake farm-id tx-sender) err-no-stake))
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
            (pending-rewards (unwrap! (calculate-pending-rewards farm-id tx-sender) err-calculation-error))
            (current-profit (get-member-profit farm-id tx-sender))
        )
        (asserts! (> pending-rewards u0) err-invalid-amount)
        
        ;; Update claim block
        (map-set member-stakes
            { farm-id: farm-id, member: tx-sender }
            (merge stake-info {
                last-claim-block: stacks-block-height,
                total-claimed: (+ (get total-claimed stake-info) pending-rewards)
            })
        )
        
        ;; Update member profit tracking
        (map-set member-profits
            { farm-id: farm-id, member: tx-sender }
            (+ current-profit pending-rewards)
        )
        
        ;; Update farm profit pool
        (map-set farm-profit-pools farm-id 
            (- (get-farm-profit-pool farm-id) pending-rewards)
        )
        
        ;; Update farm stats
        (map-set farms farm-id
            (merge farm-info {
                total-profit-distributed: (+ (get total-profit-distributed farm-info) pending-rewards)
            })
        )
        
        (ok pending-rewards)
    )
)

;; Unstake tokens from farm
(define-public (unstake-from-farm (farm-id uint) (amount uint))
    (let
        (
            (stake-info (unwrap! (get-member-stake farm-id tx-sender) err-no-stake))
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
            (stake-amount (get amount stake-info))
            (is-early (< stacks-block-height (get end-block farm-info)))
            (penalty (if is-early (calculate-penalty amount) u0))
            (withdraw-amount (- amount penalty))
            (new-stake (- stake-amount amount))
        )
        (asserts! (>= stake-amount amount) err-insufficient-stake)
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Update or remove stake
        (if (is-eq new-stake u0)
            (map-delete member-stakes { farm-id: farm-id, member: tx-sender })
            (map-set member-stakes
                { farm-id: farm-id, member: tx-sender }
                (merge stake-info { amount: new-stake })
            )
        )
        
        ;; Update farm totals
        (map-set farms farm-id
            (merge farm-info {
                total-staked: (- (get total-staked farm-info) amount),
                penalty-pool: (+ (get penalty-pool farm-info) penalty),
                participant-count: (if (is-eq new-stake u0)
                    (- (get participant-count farm-info) u1)
                    (get participant-count farm-info)
                )
            })
        )
        
        ;; Update voting power
        (update-voting-power farm-id tx-sender new-stake)
        
        (ok withdraw-amount)
    )
)

;; Deactivate a farm
(define-public (deactivate-farm (farm-id uint))
    (let
        (
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get active farm-info) err-farm-inactive)
        
        (map-set farms farm-id
            (merge farm-info { active: false })
        )
        
        (ok true)
    )
)

;; Reactivate a farm
(define-public (reactivate-farm (farm-id uint))
    (let
        (
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (get active farm-info)) err-farm-active)
        (asserts! (< stacks-block-height (get end-block farm-info)) err-farm-ended)
        
        (map-set farms farm-id
            (merge farm-info { active: true })
        )
        
        (ok true)
    )
)

;; Distribute penalty pool to remaining stakers
(define-public (distribute-penalty-pool (farm-id uint))
    (let
        (
            (farm-info (unwrap! (get-farm farm-id) err-not-found))
            (penalty-amount (get penalty-pool farm-info))
        )
        (asserts! (is-eq tx-sender (get creator farm-info)) err-unauthorized)
        (asserts! (> penalty-amount u0) err-invalid-amount)
        
        ;; Add penalty pool to profit pool
        (map-set farm-profit-pools farm-id 
            (+ (get-farm-profit-pool farm-id) penalty-amount)
        )
        
        ;; Reset penalty pool
        (map-set farms farm-id
            (merge farm-info { penalty-pool: u0 })
        )
        
        (ok true)
    )
)

;; Withdraw platform fees (owner only)
(define-public (withdraw-platform-fees)
    (let
        (
            (fee-amount (var-get accumulated-platform-fees))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> fee-amount u0) err-invalid-amount)
        
        (var-set accumulated-platform-fees u0)
        (ok fee-amount)
    )
)

;; Update platform fee percentage (owner only)
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u20) err-invalid-parameters)
        (var-set platform-fee-percentage new-fee)
        (ok true)
    )
)

;; title: cooperative-farm
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

