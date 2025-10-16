;; MortPool - Tokenized Mortgage Pool Contract
;; A decentralized mortgage financing system enabling shared home financing through tokenized pools

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-POOL-NOT-FOUND (err u101))
(define-constant ERR-INSUFFICIENT-FUNDS (err u102))
(define-constant ERR-POOL-CLOSED (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-POOL-ALREADY-FUNDED (err u105))
(define-constant ERR-POOL-NOT-FUNDED (err u106))
(define-constant ERR-PAYMENT-OVERDUE (err u107))
(define-constant ERR-INVALID-PARAMETERS (err u108))

;; Pool status constants
(define-constant POOL-STATUS-PENDING u0)
(define-constant POOL-STATUS-ACTIVE u1)
(define-constant POOL-STATUS-COMPLETED u2)
(define-constant POOL-STATUS-DEFAULT u3)

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-POOL-AMOUNT u1000000) ;; 1 STX minimum
(define-constant MAX-POOL-AMOUNT u100000000000) ;; 100k STX maximum
(define-constant MIN-INTEREST-RATE u100) ;; 1% minimum (basis points)
(define-constant MAX-INTEREST-RATE u2000) ;; 20% maximum (basis points)

;; Data variables
(define-data-var pool-nonce uint u0)
(define-data-var contract-paused bool false)
(define-data-var total-pools-created uint u0)
(define-data-var total-funds-pooled uint u0)

;; Pool data structure
(define-map pools
    uint
    {
        borrower: principal,
        property-address: (string-ascii 256),
        loan-amount: uint,
        interest-rate: uint, ;; in basis points (100 = 1%)
        term-months: uint,
        monthly-payment: uint,
        funds-raised: uint,
        status: uint,
        created-at: uint,
        funded-at: (optional uint),
        last-payment-at: (optional uint),
        payments-made: uint,
        total-payments-due: uint
    }
)

;; Contributor balances per pool
(define-map pool-contributors
    { pool-id: uint, contributor: principal }
    { amount: uint, tokens-issued: uint }
)

;; Pool contributor lists
(define-map pool-contributor-list
    uint
    (list 100 principal)
)

;; Payment history
(define-map payment-history
    { pool-id: uint, payment-number: uint }
    { amount: uint, timestamp: uint, interest-portion: uint, principal-portion: uint }
)

;; Admin functions
(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

(define-public (unpause-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (var-set contract-paused false)
        (ok true)
    )
)

;; Private helper functions
(define-private (is-valid-pool-params (loan-amount uint) (interest-rate uint) (term-months uint))
    (and
        (>= loan-amount MIN-POOL-AMOUNT)
        (<= loan-amount MAX-POOL-AMOUNT)
        (>= interest-rate MIN-INTEREST-RATE)
        (<= interest-rate MAX-INTEREST-RATE)
        (> term-months u0)
        (<= term-months u360) ;; max 30 years
    )
)

(define-private (calculate-monthly-payment (principal uint) (annual-rate uint) (months uint))
    (let (
        (monthly-rate (/ annual-rate u1200)) ;; convert basis points to monthly decimal
        (rate-factor (+ u10000 monthly-rate))
        (compound-factor (pow rate-factor months))
    )
        (if (> monthly-rate u0)
            (/ (* principal (* monthly-rate compound-factor)) (- compound-factor u10000))
            (/ principal months)
        )
    )
)

(define-private (get-next-pool-id)
    (let ((current-nonce (var-get pool-nonce)))
        (var-set pool-nonce (+ current-nonce u1))
        current-nonce
    )
)

(define-private (add-contributor-to-list (pool-id uint) (contributor principal))
    (let (
        (current-list (default-to (list) (map-get? pool-contributor-list pool-id)))
    )
        (map-set pool-contributor-list pool-id (unwrap! (as-max-len? (append current-list contributor) u100) (err u999)))
        (ok true)
    )
)

;; Public functions for pool creation and management
(define-public (create-mortgage-pool 
    (property-address (string-ascii 256))
    (loan-amount uint)
    (interest-rate uint)
    (term-months uint)
)
    (let (
        (pool-id (get-next-pool-id))
        (monthly-payment (calculate-monthly-payment loan-amount interest-rate term-months))
        (current-height stacks-block-height)
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (is-valid-pool-params loan-amount interest-rate term-months) ERR-INVALID-PARAMETERS)
        
        (map-set pools pool-id {
            borrower: tx-sender,
            property-address: property-address,
            loan-amount: loan-amount,
            interest-rate: interest-rate,
            term-months: term-months,
            monthly-payment: monthly-payment,
            funds-raised: u0,
            status: POOL-STATUS-PENDING,
            created-at: current-height,
            funded-at: none,
            last-payment-at: none,
            payments-made: u0,
            total-payments-due: term-months
        })
        
        (var-set total-pools-created (+ (var-get total-pools-created) u1))
        (print { event: "pool-created", pool-id: pool-id, borrower: tx-sender, loan-amount: loan-amount })
        (ok pool-id)
    )
)

(define-public (contribute-to-pool (pool-id uint) (amount uint))
    (let (
        (pool (unwrap! (map-get? pools pool-id) ERR-POOL-NOT-FOUND))
        (existing-contribution (default-to { amount: u0, tokens-issued: u0 } 
                                (map-get? pool-contributors { pool-id: pool-id, contributor: tx-sender })))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (is-eq (get status pool) POOL-STATUS-PENDING) ERR-POOL-CLOSED)
        (asserts! (<= (+ (get funds-raised pool) amount) (get loan-amount pool)) ERR-INVALID-AMOUNT)
        
        ;; Transfer STX from contributor to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update pool funds
        (let (
            (new-funds-raised (+ (get funds-raised pool) amount))
            (updated-pool (merge pool { funds-raised: new-funds-raised }))
        )
            (map-set pools pool-id updated-pool)
            
            ;; Update contributor balance
            (map-set pool-contributors 
                { pool-id: pool-id, contributor: tx-sender }
                { amount: (+ (get amount existing-contribution) amount), tokens-issued: u0 }
            )
            
            ;; Add to contributor list if first contribution
            (if (is-eq (get amount existing-contribution) u0)
                (try! (add-contributor-to-list pool-id tx-sender))
                true
            )
            
            ;; Check if pool is now fully funded
            (if (>= new-funds-raised (get loan-amount pool))
                (begin
                    (map-set pools pool-id (merge updated-pool {
                        status: POOL-STATUS-ACTIVE,
                        funded-at: (some stacks-block-height)
                    }))
                    (var-set total-funds-pooled (+ (var-get total-funds-pooled) new-funds-raised))
                    (print { event: "pool-funded", pool-id: pool-id, total-amount: new-funds-raised })
                    true
                )
                true
            )
            
            (print { event: "contribution-made", pool-id: pool-id, contributor: tx-sender, amount: amount })
            (ok true)
        )
    )
)

(define-public (disburse-loan (pool-id uint))
    (let (
        (pool (unwrap! (map-get? pools pool-id) ERR-POOL-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (is-eq tx-sender (get borrower pool)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status pool) POOL-STATUS-ACTIVE) ERR-POOL-NOT-FUNDED)
        (asserts! (>= (get funds-raised pool) (get loan-amount pool)) ERR-POOL-NOT-FUNDED)
        
        ;; Transfer loan amount to borrower
        (try! (as-contract (stx-transfer? (get loan-amount pool) tx-sender (get borrower pool))))
        
        (print { event: "loan-disbursed", pool-id: pool-id, borrower: (get borrower pool), amount: (get loan-amount pool) })
        (ok true)
    )
)

(define-public (make-payment (pool-id uint) (payment-amount uint))
    (let (
        (pool (unwrap! (map-get? pools pool-id) ERR-POOL-NOT-FOUND))
        (payment-number (+ (get payments-made pool) u1))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (is-eq tx-sender (get borrower pool)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status pool) POOL-STATUS-ACTIVE) ERR-POOL-CLOSED)
        (asserts! (>= payment-amount (get monthly-payment pool)) ERR-INVALID-AMOUNT)
        (asserts! (< (get payments-made pool) (get total-payments-due pool)) ERR-POOL-CLOSED)
        
        ;; Transfer payment to contract
        (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
        
        ;; Calculate interest and principal portions
        (let (
            (remaining-balance (get loan-amount pool)) ;; Simplified calculation
            (interest-portion (/ (* remaining-balance (get interest-rate pool)) u1200))
            (principal-portion (- payment-amount interest-portion))
            (new-payments-made (+ (get payments-made pool) u1))
        )
            ;; Record payment
            (map-set payment-history 
                { pool-id: pool-id, payment-number: payment-number }
                { amount: payment-amount, timestamp: stacks-block-height,
                  interest-portion: interest-portion, principal-portion: principal-portion }
            )
            
            ;; Update pool
            (let (
                (updated-pool (merge pool {
                    payments-made: new-payments-made,
                    last-payment-at: (some stacks-block-height),
                    status: (if (>= new-payments-made (get total-payments-due pool)) POOL-STATUS-COMPLETED POOL-STATUS-ACTIVE)
                }))
            )
                (map-set pools pool-id updated-pool)
                
                (print { event: "payment-made", pool-id: pool-id, payment-number: payment-number, amount: payment-amount })
                (ok true)
            )
        )
    )
)

;; Read-only functions
(define-read-only (get-pool-info (pool-id uint))
    (map-get? pools pool-id)
)

(define-read-only (get-contributor-balance (pool-id uint) (contributor principal))
    (map-get? pool-contributors { pool-id: pool-id, contributor: contributor })
)

(define-read-only (get-pool-status (pool-id uint))
    (match (map-get? pools pool-id)
        pool (ok (get status pool))
        ERR-POOL-NOT-FOUND
    )
)

(define-read-only (get-pool-contributors (pool-id uint))
    (map-get? pool-contributor-list pool-id)
)

(define-read-only (get-payment-history (pool-id uint) (payment-number uint))
    (map-get? payment-history { pool-id: pool-id, payment-number: payment-number })
)

(define-read-only (get-contract-stats)
    {
        total-pools: (var-get total-pools-created),
        total-funds: (var-get total-funds-pooled),
        contract-paused: (var-get contract-paused)
    }
)

(define-read-only (is-pool-fully-funded (pool-id uint))
    (match (map-get? pools pool-id)
        pool (>= (get funds-raised pool) (get loan-amount pool))
        false
    )
)

