;; Gift Template System
;; Allows users to create reusable gift templates for easy gifting

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_TEMPLATE_NOT_FOUND (err u201))
(define-constant ERR_INVALID_AMOUNT (err u202))
(define-constant ERR_INVALID_UNLOCK_PERIOD (err u203))
(define-constant ERR_TEMPLATE_NAME_TAKEN (err u204))
(define-constant ERR_TEMPLATE_NOT_PUBLIC (err u205))
(define-constant ERR_INSUFFICIENT_BALANCE (err u206))

;; Data variables
(define-data-var next-template-id uint u1)
(define-data-var total-templates-created uint u0)
(define-data-var total-template-uses uint u0)

;; Template storage
(define-map gift-templates
  { template-id: uint }
  {
    creator: principal,
    name: (string-ascii 50),
    description: (string-ascii 200),
    suggested-amount: uint,
    min-amount: uint,
    max-amount: uint,
    message-template: (string-ascii 280),
    gift-type: (string-ascii 20),
    unlock-period-blocks: uint,
    is-public: bool,
    created-at: uint,
    uses-count: uint,
    is-active: bool
  }
)

;; Template name uniqueness tracking
(define-map template-names
  { name: (string-ascii 50) }
  { template-id: uint, creator: principal }
)

;; User template stats
(define-map user-template-stats
  { user: principal }
  { created: uint, used: uint }
)

;; Template usage tracking
(define-map template-usage
  { template-id: uint, user: principal }
  { uses: uint, last-used: uint }
)

;; Create a new gift template
(define-public (create-template
  (name (string-ascii 50))
  (description (string-ascii 200))
  (suggested-amount uint)
  (min-amount uint)
  (max-amount uint)
  (message-template (string-ascii 280))
  (gift-type (string-ascii 20))
  (unlock-period-blocks uint)
  (is-public bool)
)
  (let (
    (template-id (var-get next-template-id))
    (current-height stacks-block-height)
  )
    ;; Validation
    (asserts! (> suggested-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (and (> min-amount u0) (<= min-amount suggested-amount)) ERR_INVALID_AMOUNT)
    (asserts! (>= max-amount suggested-amount) ERR_INVALID_AMOUNT)
    (asserts! (> unlock-period-blocks u0) ERR_INVALID_UNLOCK_PERIOD)
    (asserts! (is-none (map-get? template-names { name: name })) ERR_TEMPLATE_NAME_TAKEN)
    
    ;; Store template
    (map-set gift-templates
      { template-id: template-id }
      {
        creator: tx-sender,
        name: name,
        description: description,
        suggested-amount: suggested-amount,
        min-amount: min-amount,
        max-amount: max-amount,
        message-template: message-template,
        gift-type: gift-type,
        unlock-period-blocks: unlock-period-blocks,
        is-public: is-public,
        created-at: current-height,
        uses-count: u0,
        is-active: true
      }
    )
    
    ;; Reserve template name
    (map-set template-names
      { name: name }
      { template-id: template-id, creator: tx-sender }
    )
    
    ;; Update user stats
    (update-user-template-stats tx-sender true)
    
    ;; Update global counters
    (var-set next-template-id (+ template-id u1))
    (var-set total-templates-created (+ (var-get total-templates-created) u1))
    
    (ok template-id)
  )
)

;; Use a template to create a gift
(define-public (use-template
  (template-id uint)
  (recipient principal)
  (amount uint)
  (custom-message (optional (string-ascii 280)))
)
  (let (
    (template (unwrap! (map-get? gift-templates { template-id: template-id }) ERR_TEMPLATE_NOT_FOUND))
    (current-height stacks-block-height)
    (unlock-height (+ current-height (get unlock-period-blocks template)))
    (final-message (default-to (get message-template template) custom-message))
  )
    ;; Validation
    (asserts! (get is-active template) ERR_TEMPLATE_NOT_FOUND)
    (asserts! (or (get is-public template) (is-eq tx-sender (get creator template))) ERR_TEMPLATE_NOT_PUBLIC)
    (asserts! (and (>= amount (get min-amount template)) (<= amount (get max-amount template))) ERR_INVALID_AMOUNT)
    
    ;; Create gift using main Giftnet contract
    (let (
      (gift-result (try! (contract-call? .Giftnet create-gift
        recipient
        amount
        final-message
        unlock-height
        (get gift-type template)
      )))
    )
      ;; Update template usage stats
      (map-set gift-templates
        { template-id: template-id }
        (merge template { uses-count: (+ (get uses-count template) u1) })
      )
      
      ;; Track user usage
      (let (
        (current-usage (default-to { uses: u0, last-used: u0 } 
                                   (map-get? template-usage { template-id: template-id, user: tx-sender })))
      )
        (map-set template-usage
          { template-id: template-id, user: tx-sender }
          { uses: (+ (get uses current-usage) u1), last-used: current-height }
        )
      )
      
      ;; Update user stats
      (update-user-template-stats tx-sender false)
      
      ;; Update global counter
      (var-set total-template-uses (+ (var-get total-template-uses) u1))
      
      (ok { gift-id: gift-result, template-used: template-id })
    )
  )
)

;; Update template (only creator can modify)
(define-public (update-template
  (template-id uint)
  (description (string-ascii 200))
  (suggested-amount uint)
  (min-amount uint)
  (max-amount uint)
  (message-template (string-ascii 280))
  (unlock-period-blocks uint)
  (is-public bool)
)
  (let (
    (template (unwrap! (map-get? gift-templates { template-id: template-id }) ERR_TEMPLATE_NOT_FOUND))
  )
    ;; Authorization check
    (asserts! (is-eq tx-sender (get creator template)) ERR_NOT_AUTHORIZED)
    
    ;; Validation
    (asserts! (> suggested-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (and (> min-amount u0) (<= min-amount suggested-amount)) ERR_INVALID_AMOUNT)
    (asserts! (>= max-amount suggested-amount) ERR_INVALID_AMOUNT)
    (asserts! (> unlock-period-blocks u0) ERR_INVALID_UNLOCK_PERIOD)
    
    ;; Update template
    (map-set gift-templates
      { template-id: template-id }
      (merge template {
        description: description,
        suggested-amount: suggested-amount,
        min-amount: min-amount,
        max-amount: max-amount,
        message-template: message-template,
        unlock-period-blocks: unlock-period-blocks,
        is-public: is-public
      })
    )
    
    (ok true)
  )
)

;; Toggle template active status
(define-public (toggle-template-status (template-id uint))
  (let (
    (template (unwrap! (map-get? gift-templates { template-id: template-id }) ERR_TEMPLATE_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get creator template)) ERR_NOT_AUTHORIZED)
    
    (map-set gift-templates
      { template-id: template-id }
      (merge template { is-active: (not (get is-active template)) })
    )
    
    (ok (not (get is-active template)))
  )
)

;; Helper function to update user template statistics
(define-private (update-user-template-stats (user principal) (is-creating bool))
  (let (
    (current-stats (default-to { created: u0, used: u0 } 
                               (map-get? user-template-stats { user: user })))
  )
    (map-set user-template-stats
      { user: user }
      (if is-creating
        (merge current-stats { created: (+ (get created current-stats) u1) })
        (merge current-stats { used: (+ (get used current-stats) u1) })
      )
    )
  )
)

;; Read-only functions

(define-read-only (get-template (template-id uint))
  (map-get? gift-templates { template-id: template-id })
)

(define-read-only (get-template-by-name (name (string-ascii 50)))
  (match (map-get? template-names { name: name })
    name-info (map-get? gift-templates { template-id: (get template-id name-info) })
    none
  )
)

(define-read-only (get-user-template-stats (user principal))
  (default-to { created: u0, used: u0 } 
              (map-get? user-template-stats { user: user }))
)

(define-read-only (get-template-usage-by-user (template-id uint) (user principal))
  (default-to { uses: u0, last-used: u0 } 
              (map-get? template-usage { template-id: template-id, user: user }))
)

(define-read-only (get-global-template-stats)
  {
    total-templates-created: (var-get total-templates-created),
    total-template-uses: (var-get total-template-uses),
    next-template-id: (var-get next-template-id)
  }
)

(define-read-only (is-template-available (template-id uint))
  (match (map-get? gift-templates { template-id: template-id })
    template (and (get is-active template) (get is-public template))
    false
  )
)

(define-read-only (can-use-template (template-id uint) (user principal))
  (match (map-get? gift-templates { template-id: template-id })
    template (and 
               (get is-active template)
               (or (get is-public template) (is-eq user (get creator template))))
    false
  )
)

(define-read-only (get-template-preview (template-id uint))
  (match (map-get? gift-templates { template-id: template-id })
    template (some {
               name: (get name template),
               description: (get description template),
               suggested-amount: (get suggested-amount template),
               gift-type: (get gift-type template),
               unlock-period-blocks: (get unlock-period-blocks template),
               uses-count: (get uses-count template),
               creator: (get creator template),
               is-public: (get is-public template)
             })
    none
  )
)
