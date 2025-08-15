;; title: Giftnet
;; version: 1.0.0
;; summary: Digital gift token contract with unlock conditions
;; description: Create, send, and claim digital gifts with time-based and condition-based unlocking

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_GIFT_NOT_FOUND (err u101))
(define-constant ERR_GIFT_ALREADY_CLAIMED (err u102))
(define-constant ERR_UNLOCK_CONDITIONS_NOT_MET (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_INVALID_UNLOCK_HEIGHT (err u106))
(define-constant ERR_CANNOT_GIFT_SELF (err u107))
(define-constant ERR_SUBSCRIPTION_NOT_FOUND (err u108))
(define-constant ERR_SUBSCRIPTION_ALREADY_ACTIVE (err u109))
(define-constant ERR_SUBSCRIPTION_PAUSED (err u110))
(define-constant ERR_SUBSCRIPTION_EXPIRED (err u111))
(define-constant ERR_INVALID_INTERVAL (err u112))
(define-constant ERR_INSUFFICIENT_FUNDS_FOR_SUBSCRIPTION (err u113))
(define-constant ERR_SUBSCRIPTION_LIMIT_EXCEEDED (err u114))
(define-constant ERR_CANNOT_SUBSCRIBE_TO_SELF (err u115))
(define-constant ERR_POOL_NOT_FOUND (err u116))
(define-constant ERR_POOL_ALREADY_FUNDED (err u117))
(define-constant ERR_POOL_EXPIRED (err u118))
(define-constant ERR_POOL_NOT_EXPIRED (err u119))
(define-constant ERR_GOAL_ALREADY_REACHED (err u120))
(define-constant ERR_NO_CONTRIBUTION_FOUND (err u121))
(define-constant ERR_CANNOT_CREATE_POOL_FOR_SELF (err u122))
(define-constant ERR_INVALID_GOAL_AMOUNT (err u123))
(define-constant ERR_INVALID_DEADLINE (err u124))

(define-fungible-token gift-token)

(define-data-var next-gift-id uint u1)
(define-data-var total-gifts-created uint u0)
(define-data-var total-gifts-claimed uint u0)
(define-data-var next-subscription-id uint u1)
(define-data-var total-subscriptions-created uint u0)
(define-data-var total-subscription-payments uint u0)
(define-data-var next-pool-id uint u1)
(define-data-var total-pools-created uint u0)
(define-data-var total-pools-funded uint u0)

(define-map gifts
  { gift-id: uint }
  {
    sender: principal,
    recipient: principal,
    amount: uint,
    message: (string-ascii 280),
    unlock-height: uint,
    created-at: uint,
    claimed: bool,
    gift-type: (string-ascii 20)
  }
)

(define-map user-gift-count
  { user: principal }
  { sent: uint, received: uint, claimed: uint }
)

(define-map gift-secrets
  { gift-id: uint }
  { secret-hash: (buff 32), requires-secret: bool }
)

(define-map subscriptions
  { subscription-id: uint }
  {
    subscriber: principal,
    recipient: principal,
    amount: uint,
    interval-blocks: uint,
    total-payments: uint,
    payments-made: uint,
    next-payment-height: uint,
    created-at: uint,
    is-active: bool,
    is-paused: bool,
    subscription-type: (string-ascii 20),
    message: (string-ascii 280)
  }
)

(define-map subscription-balances
  { subscription-id: uint }
  { deposited-amount: uint, reserved-amount: uint }
)

(define-map user-subscription-count
  { user: principal }
  { created: uint, receiving: uint, active: uint }
)

;; Gift pools for collaborative gifting
(define-map gift-pools
  { pool-id: uint }
  {
    creator: principal,
    recipient: principal,
    goal-amount: uint,
    current-amount: uint,
    deadline: uint,
    created-at: uint,
    is-funded: bool,
    is-expired: bool,
    contributor-count: uint,
    pool-type: (string-ascii 20),
    message: (string-ascii 280)
  }
)

;; Track individual contributions to pools
(define-map pool-contributions
  { pool-id: uint, contributor: principal }
  { amount: uint, contributed-at: uint }
)

;; Track user pool participation
(define-map user-pool-count
  { user: principal }
  { created: uint, contributed: uint, received: uint }
)

(define-public (mint-tokens (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (ft-mint? gift-token amount recipient)
  )
)

(define-public (create-gift 
  (recipient principal) 
  (amount uint) 
  (message (string-ascii 280))
  (unlock-height uint)
  (gift-type (string-ascii 20))
)
  (let (
    (gift-id (var-get next-gift-id))
    (current-height stacks-block-height)
  )
    (asserts! (not (is-eq tx-sender recipient)) ERR_CANNOT_GIFT_SELF)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= unlock-height current-height) ERR_INVALID_UNLOCK_HEIGHT)
    (asserts! (>= (ft-get-balance gift-token tx-sender) amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (ft-transfer? gift-token amount tx-sender (as-contract tx-sender)))
    
    (map-set gifts
      { gift-id: gift-id }
      {
        sender: tx-sender,
        recipient: recipient,
        amount: amount,
        message: message,
        unlock-height: unlock-height,
        created-at: current-height,
        claimed: false,
        gift-type: gift-type
      }
    )
    
    (update-user-gift-count tx-sender true false)
    (update-user-gift-count recipient false false)
    
    (var-set next-gift-id (+ gift-id u1))
    (var-set total-gifts-created (+ (var-get total-gifts-created) u1))
    
    (ok gift-id)
  )
)

(define-public (create-secret-gift
  (recipient principal)
  (amount uint)
  (message (string-ascii 280))
  (unlock-height uint)
  (secret-hash (buff 32))
)
  (let (
    (gift-id (var-get next-gift-id))
    (current-height stacks-block-height)
  )
    (asserts! (not (is-eq tx-sender recipient)) ERR_CANNOT_GIFT_SELF)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= unlock-height current-height) ERR_INVALID_UNLOCK_HEIGHT)
    (asserts! (>= (ft-get-balance gift-token tx-sender) amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (ft-transfer? gift-token amount tx-sender (as-contract tx-sender)))
    
    (map-set gifts
      { gift-id: gift-id }
      {
        sender: tx-sender,
        recipient: recipient,
        amount: amount,
        message: message,
        unlock-height: unlock-height,
        created-at: current-height,
        claimed: false,
        gift-type: "secret"
      }
    )
    
    (map-set gift-secrets
      { gift-id: gift-id }
      { secret-hash: secret-hash, requires-secret: true }
    )
    
    (update-user-gift-count tx-sender true false)
    (update-user-gift-count recipient false false)
    
    (var-set next-gift-id (+ gift-id u1))
    (var-set total-gifts-created (+ (var-get total-gifts-created) u1))
    
    (ok gift-id)
  )
)

(define-public (claim-gift (gift-id uint))
  (let (
    (gift (unwrap! (map-get? gifts { gift-id: gift-id }) ERR_GIFT_NOT_FOUND))
    (current-height stacks-block-height)
  )
    (asserts! (is-eq tx-sender (get recipient gift)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (>= current-height (get unlock-height gift)) ERR_UNLOCK_CONDITIONS_NOT_MET)
    
    (try! (as-contract (ft-transfer? gift-token (get amount gift) tx-sender (get recipient gift))))
    
    (map-set gifts
      { gift-id: gift-id }
      (merge gift { claimed: true })
    )
    
    (update-user-gift-count (get recipient gift) false true)
    (var-set total-gifts-claimed (+ (var-get total-gifts-claimed) u1))
    
    (ok (get amount gift))
  )
)

(define-public (claim-secret-gift (gift-id uint) (secret (buff 32)))
  (let (
    (gift (unwrap! (map-get? gifts { gift-id: gift-id }) ERR_GIFT_NOT_FOUND))
    (gift-secret (unwrap! (map-get? gift-secrets { gift-id: gift-id }) ERR_GIFT_NOT_FOUND))
    (current-height stacks-block-height)
  )
    (asserts! (is-eq tx-sender (get recipient gift)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (>= current-height (get unlock-height gift)) ERR_UNLOCK_CONDITIONS_NOT_MET)
    (asserts! (is-eq (sha256 secret) (get secret-hash gift-secret)) ERR_UNLOCK_CONDITIONS_NOT_MET)
    
    (try! (as-contract (ft-transfer? gift-token (get amount gift) tx-sender (get recipient gift))))
    
    (map-set gifts
      { gift-id: gift-id }
      (merge gift { claimed: true })
    )
    
    (update-user-gift-count (get recipient gift) false true)
    (var-set total-gifts-claimed (+ (var-get total-gifts-claimed) u1))
    
    (ok (get amount gift))
  )
)

(define-public (cancel-gift (gift-id uint))
  (let (
    (gift (unwrap! (map-get? gifts { gift-id: gift-id }) ERR_GIFT_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get sender gift)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    
    (try! (as-contract (ft-transfer? gift-token (get amount gift) tx-sender (get sender gift))))
    
    (map-delete gifts { gift-id: gift-id })
    (map-delete gift-secrets { gift-id: gift-id })
    
    (ok (get amount gift))
  )
)

(define-public (create-subscription
  (recipient principal)
  (amount uint)
  (interval-blocks uint)
  (total-payments uint)
  (subscription-type (string-ascii 20))
  (message (string-ascii 280))
  (initial-deposit uint)
)
  (let (
    (subscription-id (var-get next-subscription-id))
    (current-height stacks-block-height)
    (required-deposit (* amount total-payments))
  )
    (asserts! (not (is-eq tx-sender recipient)) ERR_CANNOT_SUBSCRIBE_TO_SELF)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> interval-blocks u0) ERR_INVALID_INTERVAL)
    (asserts! (> total-payments u0) ERR_INVALID_AMOUNT)
    (asserts! (>= initial-deposit required-deposit) ERR_INSUFFICIENT_FUNDS_FOR_SUBSCRIPTION)
    (asserts! (>= (ft-get-balance gift-token tx-sender) initial-deposit) ERR_INSUFFICIENT_BALANCE)
    
    (try! (ft-transfer? gift-token initial-deposit tx-sender (as-contract tx-sender)))
    
    (map-set subscriptions
      { subscription-id: subscription-id }
      {
        subscriber: tx-sender,
        recipient: recipient,
        amount: amount,
        interval-blocks: interval-blocks,
        total-payments: total-payments,
        payments-made: u0,
        next-payment-height: (+ current-height interval-blocks),
        created-at: current-height,
        is-active: true,
        is-paused: false,
        subscription-type: subscription-type,
        message: message
      }
    )
    
    (map-set subscription-balances
      { subscription-id: subscription-id }
      { deposited-amount: initial-deposit, reserved-amount: required-deposit }
    )
    
    (update-user-subscription-count tx-sender true false)
    (update-user-subscription-count recipient false false)
    
    (var-set next-subscription-id (+ subscription-id u1))
    (var-set total-subscriptions-created (+ (var-get total-subscriptions-created) u1))
    
    (ok subscription-id)
  )
)

(define-public (execute-subscription-payment (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
    (balance-info (unwrap! (map-get? subscription-balances { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
    (current-height stacks-block-height)
  )
    (asserts! (get is-active subscription) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (not (get is-paused subscription)) ERR_SUBSCRIPTION_PAUSED)
    (asserts! (>= current-height (get next-payment-height subscription)) ERR_UNLOCK_CONDITIONS_NOT_MET)
    (asserts! (< (get payments-made subscription) (get total-payments subscription)) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (>= (get deposited-amount balance-info) (get amount subscription)) ERR_INSUFFICIENT_FUNDS_FOR_SUBSCRIPTION)
    
    (let (
      (new-payments-made (+ (get payments-made subscription) u1))
      (new-next-payment-height (+ (get next-payment-height subscription) (get interval-blocks subscription)))
      (new-deposited-amount (- (get deposited-amount balance-info) (get amount subscription)))
      (is-final-payment (is-eq new-payments-made (get total-payments subscription)))
    )
      (try! (as-contract (ft-transfer? gift-token (get amount subscription) tx-sender (get recipient subscription))))
      
      (map-set subscriptions
        { subscription-id: subscription-id }
        (merge subscription {
          payments-made: new-payments-made,
          next-payment-height: new-next-payment-height,
          is-active: (not is-final-payment)
        })
      )
      
      (map-set subscription-balances
        { subscription-id: subscription-id }
        (merge balance-info { deposited-amount: new-deposited-amount })
      )
      
      (var-set total-subscription-payments (+ (var-get total-subscription-payments) u1))
      
      (ok {
        payment-amount: (get amount subscription),
        payments-remaining: (- (get total-payments subscription) new-payments-made),
        subscription-completed: is-final-payment
      })
    )
  )
)

(define-public (pause-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active subscription) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (not (get is-paused subscription)) ERR_SUBSCRIPTION_PAUSED)
    
    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription { is-paused: true })
    )
    
    (ok true)
  )
)

(define-public (resume-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
    (current-height stacks-block-height)
  )
    (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active subscription) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (get is-paused subscription) ERR_SUBSCRIPTION_ALREADY_ACTIVE)
    
    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription {
        is-paused: false,
        next-payment-height: (+ current-height (get interval-blocks subscription))
      })
    )
    
    (ok true)
  )
)

(define-public (cancel-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
    (balance-info (unwrap! (map-get? subscription-balances { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active subscription) ERR_SUBSCRIPTION_EXPIRED)
    
    (let (
      (refund-amount (get deposited-amount balance-info))
    )
      (if (> refund-amount u0)
        (try! (as-contract (ft-transfer? gift-token refund-amount tx-sender (get subscriber subscription))))
        true
      )
      
      (map-set subscriptions
        { subscription-id: subscription-id }
        (merge subscription { is-active: false })
      )
      
      (map-set subscription-balances
        { subscription-id: subscription-id }
        (merge balance-info { deposited-amount: u0 })
      )
      
      (ok refund-amount)
    )
  )
)

(define-public (top-up-subscription (subscription-id uint) (additional-amount uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
    (balance-info (unwrap! (map-get? subscription-balances { subscription-id: subscription-id }) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active subscription) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (> additional-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (ft-get-balance gift-token tx-sender) additional-amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (ft-transfer? gift-token additional-amount tx-sender (as-contract tx-sender)))
    
    (map-set subscription-balances
      { subscription-id: subscription-id }
      (merge balance-info { deposited-amount: (+ (get deposited-amount balance-info) additional-amount) })
    )
    
    (ok (+ (get deposited-amount balance-info) additional-amount))
  )
)

(define-private (update-user-subscription-count (user principal) (is-subscriber bool) (is-activating bool))
  (let (
    (current-count (default-to { created: u0, receiving: u0, active: u0 } 
                               (map-get? user-subscription-count { user: user })))
  )
    (map-set user-subscription-count
      { user: user }
      (if is-subscriber
        (merge current-count { created: (+ (get created current-count) u1) })
        (merge current-count { receiving: (+ (get receiving current-count) u1) })
      )
    )
  )
)

;; Gift pool functions for collaborative gifting
(define-public (create-gift-pool
  (recipient principal)
  (goal-amount uint)
  (deadline uint)
  (pool-type (string-ascii 20))
  (message (string-ascii 280))
)
  (let (
    (pool-id (var-get next-pool-id))
    (current-height stacks-block-height)
  )
    ;; Validation checks
    (asserts! (not (is-eq tx-sender recipient)) ERR_CANNOT_CREATE_POOL_FOR_SELF)
    (asserts! (> goal-amount u0) ERR_INVALID_GOAL_AMOUNT)
    (asserts! (> deadline current-height) ERR_INVALID_DEADLINE)
    
    ;; Create the gift pool
    (map-set gift-pools
      { pool-id: pool-id }
      {
        creator: tx-sender,
        recipient: recipient,
        goal-amount: goal-amount,
        current-amount: u0,
        deadline: deadline,
        created-at: current-height,
        is-funded: false,
        is-expired: false,
        contributor-count: u0,
        pool-type: pool-type,
        message: message
      }
    )
    
    ;; Update user pool counts
    (update-user-pool-count tx-sender true false false)
    (update-user-pool-count recipient false false true)
    
    ;; Update global counters
    (var-set next-pool-id (+ pool-id u1))
    (var-set total-pools-created (+ (var-get total-pools-created) u1))
    
    (ok pool-id)
  )
)

(define-public (contribute-to-pool (pool-id uint) (amount uint))
  (let (
    (pool (unwrap! (map-get? gift-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (current-height stacks-block-height)
    (existing-contribution (map-get? pool-contributions { pool-id: pool-id, contributor: tx-sender }))
  )
    ;; Validation checks
    (asserts! (not (get is-funded pool)) ERR_POOL_ALREADY_FUNDED)
    (asserts! (not (get is-expired pool)) ERR_POOL_EXPIRED)
    (asserts! (< current-height (get deadline pool)) ERR_POOL_EXPIRED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (ft-get-balance gift-token tx-sender) amount) ERR_INSUFFICIENT_BALANCE)
    
    (let (
      (new-current-amount (+ (get current-amount pool) amount))
      (previous-contribution (match existing-contribution some-contribution (get amount some-contribution) u0))
      (is-first-contribution (is-eq previous-contribution u0))
      (goal-reached (>= new-current-amount (get goal-amount pool)))
    )
      ;; Transfer tokens to contract
      (try! (ft-transfer? gift-token amount tx-sender (as-contract tx-sender)))
      
      ;; Update contribution record
      (map-set pool-contributions
        { pool-id: pool-id, contributor: tx-sender }
        { amount: (+ previous-contribution amount), contributed-at: current-height }
      )
      
      ;; Update pool with new amount and potentially funded status
      (map-set gift-pools
        { pool-id: pool-id }
        (merge pool {
          current-amount: new-current-amount,
          is-funded: goal-reached,
          contributor-count: (if is-first-contribution (+ (get contributor-count pool) u1) (get contributor-count pool))
        })
      )
      
      ;; Update user pool counts if first contribution
      (if is-first-contribution
        (update-user-pool-count tx-sender false true false)
        true
      )
      
      ;; If goal reached, transfer to recipient and update stats
      (if goal-reached
        (begin
          (try! (as-contract (ft-transfer? gift-token new-current-amount tx-sender (get recipient pool))))
          (var-set total-pools-funded (+ (var-get total-pools-funded) u1))
        )
        true
      )
      
      (ok { contributed-amount: amount, pool-funded: goal-reached, total-raised: new-current-amount })
    )
  )
)

(define-public (claim-pool-refund (pool-id uint))
  (let (
    (pool (unwrap! (map-get? gift-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (contribution (unwrap! (map-get? pool-contributions { pool-id: pool-id, contributor: tx-sender }) ERR_NO_CONTRIBUTION_FOUND))
    (current-height stacks-block-height)
  )
    ;; Validation checks
    (asserts! (not (get is-funded pool)) ERR_GOAL_ALREADY_REACHED)
    (asserts! (>= current-height (get deadline pool)) ERR_POOL_NOT_EXPIRED)
    (asserts! (> (get amount contribution) u0) ERR_NO_CONTRIBUTION_FOUND)
    
    (let (
      (refund-amount (get amount contribution))
    )
      ;; Transfer refund to contributor
      (try! (as-contract (ft-transfer? gift-token refund-amount tx-sender tx-sender)))
      
      ;; Remove contribution record
      (map-delete pool-contributions { pool-id: pool-id, contributor: tx-sender })
      
      ;; Update pool to mark as expired if not already
      (if (not (get is-expired pool))
        (map-set gift-pools
          { pool-id: pool-id }
          (merge pool { is-expired: true })
        )
        true
      )
      
      (ok refund-amount)
    )
  )
)

(define-public (close-expired-pool (pool-id uint))
  (let (
    (pool (unwrap! (map-get? gift-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (current-height stacks-block-height)
  )
    ;; Validation checks
    (asserts! (not (get is-funded pool)) ERR_GOAL_ALREADY_REACHED)
    (asserts! (>= current-height (get deadline pool)) ERR_POOL_NOT_EXPIRED)
    
    ;; Mark pool as expired
    (map-set gift-pools
      { pool-id: pool-id }
      (merge pool { is-expired: true })
    )
    
    (ok true)
  )
)

;; Helper function to update user pool counts
(define-private (update-user-pool-count (user principal) (is-creator bool) (is-contributor bool) (is-recipient bool))
  (let (
    (current-count (default-to { created: u0, contributed: u0, received: u0 } 
                               (map-get? user-pool-count { user: user })))
  )
    (map-set user-pool-count
      { user: user }
      (if is-creator
        (merge current-count { created: (+ (get created current-count) u1) })
        (if is-contributor
          (merge current-count { contributed: (+ (get contributed current-count) u1) })
          (if is-recipient
            (merge current-count { received: (+ (get received current-count) u1) })
            current-count
          )
        )
      )
    )
  )
)

(define-private (update-user-gift-count (user principal) (is-sender bool) (is-claim bool))
  (let (
    (current-count (default-to { sent: u0, received: u0, claimed: u0 } 
                               (map-get? user-gift-count { user: user })))
  )
    (map-set user-gift-count
      { user: user }
      (if is-sender
        (merge current-count { sent: (+ (get sent current-count) u1) })
        (if is-claim
          (merge current-count { claimed: (+ (get claimed current-count) u1) })
          (merge current-count { received: (+ (get received current-count) u1) })
        )
      )
    )
  )
)

(define-read-only (get-gift (gift-id uint))
  (map-get? gifts { gift-id: gift-id })
)

(define-read-only (get-gift-secret-info (gift-id uint))
  (map-get? gift-secrets { gift-id: gift-id })
)

(define-read-only (get-user-stats (user principal))
  (default-to { sent: u0, received: u0, claimed: u0 } 
              (map-get? user-gift-count { user: user }))
)

(define-read-only (get-contract-stats)
  {
    total-gifts-created: (var-get total-gifts-created),
    total-gifts-claimed: (var-get total-gifts-claimed),
    next-gift-id: (var-get next-gift-id)
  }
)

(define-read-only (get-balance (user principal))
  (ft-get-balance gift-token user)
)

(define-read-only (get-total-supply)
  (ft-get-supply gift-token)
)

(define-read-only (can-claim-gift (gift-id uint))
  (match (map-get? gifts { gift-id: gift-id })
    gift (and 
           (not (get claimed gift))
           (>= stacks-block-height (get unlock-height gift)))
    false
  )
)

(define-read-only (get-gifts-by-recipient (recipient principal))
  (get-user-stats recipient)
)

(define-read-only (get-gifts-by-sender (sender principal))
  (get-user-stats sender)
)

(define-read-only (is-gift-claimable (gift-id uint) (claimer principal))
  (match (map-get? gifts { gift-id: gift-id })
    gift (and
           (is-eq claimer (get recipient gift))
           (not (get claimed gift))
           (>= stacks-block-height (get unlock-height gift)))
    false
  )
)

(define-read-only (get-subscription (subscription-id uint))
  (map-get? subscriptions { subscription-id: subscription-id })
)

(define-read-only (get-subscription-balance (subscription-id uint))
  (map-get? subscription-balances { subscription-id: subscription-id })
)

(define-read-only (get-user-subscription-stats (user principal))
  (default-to { created: u0, receiving: u0, active: u0 } 
              (map-get? user-subscription-count { user: user }))
)

(define-read-only (get-subscription-stats)
  {
    total-subscriptions-created: (var-get total-subscriptions-created),
    total-subscription-payments: (var-get total-subscription-payments),
    next-subscription-id: (var-get next-subscription-id)
  }
)

(define-read-only (is-subscription-payment-due (subscription-id uint))
  (match (map-get? subscriptions { subscription-id: subscription-id })
    subscription (and
                   (get is-active subscription)
                   (not (get is-paused subscription))
                   (>= stacks-block-height (get next-payment-height subscription))
                   (< (get payments-made subscription) (get total-payments subscription)))
    false
  )
)

(define-read-only (get-subscription-payment-info (subscription-id uint))
  (match (map-get? subscriptions { subscription-id: subscription-id })
    subscription (some {
                   next-payment-height: (get next-payment-height subscription),
                   payments-remaining: (- (get total-payments subscription) (get payments-made subscription)),
                   amount-per-payment: (get amount subscription),
                   is-active: (get is-active subscription),
                   is-paused: (get is-paused subscription)
                 })
    none
  )
)

(define-read-only (can-execute-subscription-payment (subscription-id uint))
  (match (map-get? subscriptions { subscription-id: subscription-id })
    subscription (match (map-get? subscription-balances { subscription-id: subscription-id })
                   balance-info (and
                                 (get is-active subscription)
                                 (not (get is-paused subscription))
                                 (>= stacks-block-height (get next-payment-height subscription))
                                 (< (get payments-made subscription) (get total-payments subscription))
                                 (>= (get deposited-amount balance-info) (get amount subscription)))
                   false)
    false
  )
)

;; Gift pool read-only functions
(define-read-only (get-gift-pool (pool-id uint))
  (map-get? gift-pools { pool-id: pool-id })
)

(define-read-only (get-pool-contribution (pool-id uint) (contributor principal))
  (map-get? pool-contributions { pool-id: pool-id, contributor: contributor })
)

(define-read-only (get-user-pool-stats (user principal))
  (default-to { created: u0, contributed: u0, received: u0 } 
              (map-get? user-pool-count { user: user }))
)

(define-read-only (get-pool-stats)
  {
    total-pools-created: (var-get total-pools-created),
    total-pools-funded: (var-get total-pools-funded),
    next-pool-id: (var-get next-pool-id)
  }
)

(define-read-only (is-pool-active (pool-id uint))
  (match (map-get? gift-pools { pool-id: pool-id })
    pool (and
           (not (get is-funded pool))
           (not (get is-expired pool))
           (< stacks-block-height (get deadline pool)))
    false
  )
)

(define-read-only (get-pool-progress (pool-id uint))
  (match (map-get? gift-pools { pool-id: pool-id })
    pool (some {
           current-amount: (get current-amount pool),
           goal-amount: (get goal-amount pool),
           progress-percentage: (/ (* (get current-amount pool) u100) (get goal-amount pool)),
           remaining-amount: (- (get goal-amount pool) (get current-amount pool)),
           contributor-count: (get contributor-count pool),
           deadline: (get deadline pool),
           blocks-remaining: (if (> (get deadline pool) stacks-block-height) (- (get deadline pool) stacks-block-height) u0)
         })
    none
  )
)

(define-read-only (can-contribute-to-pool (pool-id uint))
  (match (map-get? gift-pools { pool-id: pool-id })
    pool (and
           (not (get is-funded pool))
           (not (get is-expired pool))
           (< stacks-block-height (get deadline pool)))
    false
  )
)

(define-read-only (can-claim-refund (pool-id uint) (contributor principal))
  (match (map-get? gift-pools { pool-id: pool-id })
    pool (match (map-get? pool-contributions { pool-id: pool-id, contributor: contributor })
           contribution (and
                          (not (get is-funded pool))
                          (>= stacks-block-height (get deadline pool))
                          (> (get amount contribution) u0))
           false)
    false
  )
)




