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

(define-fungible-token gift-token)

(define-data-var next-gift-id uint u1)
(define-data-var total-gifts-created uint u0)
(define-data-var total-gifts-claimed uint u0)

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