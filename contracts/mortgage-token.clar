;; MortPool - Mortgage Token Contract
;; Tokenization system for mortgage pool ownership shares

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INVALID-AMOUNT (err u201))
(define-constant ERR-INSUFFICIENT-BALANCE (err u202))
(define-constant ERR-POOL-NOT-FOUND (err u203))
(define-constant ERR-TOKEN-TRANSFER-FAILED (err u204))
(define-constant ERR-INVALID-RECIPIENT (err u205))
(define-constant ERR-TOKEN-ALREADY-EXISTS (err u206))
(define-constant ERR-MINT-FAILED (err u207))
(define-constant ERR-BURN-FAILED (err u208))

;; Token constants
(define-constant TOKEN-NAME "MortPool Token")
(define-constant TOKEN-SYMBOL "MORT")
(define-constant TOKEN-DECIMALS u6)
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-SUPPLY u1000000000000) ;; 1M tokens max per pool

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var contract-paused bool false)
(define-data-var next-token-id uint u0)
(define-data-var total-pools-tokenized uint u0)

;; Pool token metadata
(define-map pool-tokens
    uint ;; pool-id
    {
        total-supply: uint,
        pool-value: uint,
        created-at: uint,
        is-active: bool
    }
)

;; Token balances per pool per user
(define-map token-balances
    { pool-id: uint, owner: principal }
    uint
)

;; Token allowances for spending
(define-map token-allowances
    { pool-id: uint, owner: principal, spender: principal }
    uint
)

;; Authorized minters (pool contracts)
(define-map authorized-minters
    principal
    bool
)

;; Token transfer history
(define-map transfer-history
    uint ;; transfer-id
    {
        pool-id: uint,
        from: principal,
        to: principal,
        amount: uint,
        timestamp: uint
    }
)

(define-data-var transfer-nonce uint u0)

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

(define-public (authorize-minter (minter principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set authorized-minters minter true)
        (ok true)
    )
)

(define-public (revoke-minter (minter principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set authorized-minters minter false)
        (ok true)
    )
)

;; Private helper functions
(define-private (is-authorized-minter (minter principal))
    (default-to false (map-get? authorized-minters minter))
)

(define-private (get-next-transfer-id)
    (let ((current-nonce (var-get transfer-nonce)))
        (var-set transfer-nonce (+ current-nonce u1))
        current-nonce
    )
)

(define-private (record-transfer (pool-id uint) (from principal) (to principal) (amount uint))
    (let ((transfer-id (get-next-transfer-id)))
        (map-set transfer-history transfer-id {
            pool-id: pool-id,
            from: from,
            to: to,
            amount: amount,
            timestamp: stacks-block-height
        })
        transfer-id
    )
)

;; Token creation for new pools
(define-public (create-pool-token (pool-id uint) (pool-value uint))
    (begin
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (is-authorized-minter tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> pool-value u0) ERR-INVALID-AMOUNT)
        (asserts! (is-none (map-get? pool-tokens pool-id)) ERR-TOKEN-ALREADY-EXISTS)
        
        (map-set pool-tokens pool-id {
            total-supply: u0,
            pool-value: pool-value,
            created-at: stacks-block-height,
            is-active: true
        })
        
        (var-set total-pools-tokenized (+ (var-get total-pools-tokenized) u1))
        (print { event: "pool-token-created", pool-id: pool-id, pool-value: pool-value })
        (ok pool-id)
    )
)

;; Mint tokens for contributors
(define-public (mint-tokens (pool-id uint) (recipient principal) (amount uint))
    (let (
        (pool-token (unwrap! (map-get? pool-tokens pool-id) ERR-POOL-NOT-FOUND))
        (current-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: recipient })))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (is-authorized-minter tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (is-eq recipient recipient) ERR-INVALID-RECIPIENT)
        (asserts! (<= (+ (get total-supply pool-token) amount) MAX-SUPPLY) ERR-INVALID-AMOUNT)
        
        ;; Update recipient balance
        (map-set token-balances 
            { pool-id: pool-id, owner: recipient } 
            (+ current-balance amount)
        )
        
        ;; Update pool token supply
        (map-set pool-tokens pool-id (merge pool-token {
            total-supply: (+ (get total-supply pool-token) amount)
        }))
        
        ;; Update global supply
        (var-set total-supply (+ (var-get total-supply) amount))
        
        ;; Record transfer (mint)
        (record-transfer pool-id tx-sender recipient amount)
        
        (print { event: "tokens-minted", pool-id: pool-id, recipient: recipient, amount: amount })
        (ok true)
    )
)

;; Transfer tokens between users
(define-public (transfer-tokens (pool-id uint) (recipient principal) (amount uint) (memo (optional (buff 34))))
    (let (
        (sender-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: tx-sender })))
        (recipient-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: recipient })))
        (pool-token (unwrap! (map-get? pool-tokens pool-id) ERR-POOL-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq tx-sender recipient)) ERR-INVALID-RECIPIENT)
        (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (get is-active pool-token) ERR-POOL-NOT-FOUND)
        
        ;; Update balances
        (map-set token-balances 
            { pool-id: pool-id, owner: tx-sender } 
            (- sender-balance amount)
        )
        (map-set token-balances 
            { pool-id: pool-id, owner: recipient } 
            (+ recipient-balance amount)
        )
        
        ;; Record transfer
        (record-transfer pool-id tx-sender recipient amount)
        
        (print { event: "tokens-transferred", pool-id: pool-id, from: tx-sender, to: recipient, amount: amount, memo: memo })
        (ok true)
    )
)

;; Transfer from (with allowance)
(define-public (transfer-from (pool-id uint) (sender principal) (recipient principal) (amount uint))
    (let (
        (sender-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: sender })))
        (recipient-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: recipient })))
        (allowance (default-to u0 (map-get? token-allowances { pool-id: pool-id, owner: sender, spender: tx-sender })))
        (pool-token (unwrap! (map-get? pool-tokens pool-id) ERR-POOL-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq sender recipient)) ERR-INVALID-RECIPIENT)
        (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (>= allowance amount) ERR-UNAUTHORIZED)
        (asserts! (get is-active pool-token) ERR-POOL-NOT-FOUND)
        
        ;; Update balances
        (map-set token-balances 
            { pool-id: pool-id, owner: sender } 
            (- sender-balance amount)
        )
        (map-set token-balances 
            { pool-id: pool-id, owner: recipient } 
            (+ recipient-balance amount)
        )
        
        ;; Update allowance
        (map-set token-allowances 
            { pool-id: pool-id, owner: sender, spender: tx-sender } 
            (- allowance amount)
        )
        
        ;; Record transfer
        (record-transfer pool-id sender recipient amount)
        
        (print { event: "tokens-transferred-from", pool-id: pool-id, from: sender, to: recipient, amount: amount, spender: tx-sender })
        (ok true)
    )
)

;; Approve spending allowance
(define-public (approve (pool-id uint) (spender principal) (amount uint))
    (let (
        (pool-token (unwrap! (map-get? pool-tokens pool-id) ERR-POOL-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (not (is-eq tx-sender spender)) ERR-INVALID-RECIPIENT)
        (asserts! (get is-active pool-token) ERR-POOL-NOT-FOUND)
        
        (map-set token-allowances 
            { pool-id: pool-id, owner: tx-sender, spender: spender } 
            amount
        )
        
        (print { event: "approval-set", pool-id: pool-id, owner: tx-sender, spender: spender, amount: amount })
        (ok true)
    )
)

;; Burn tokens (reduce supply)
(define-public (burn-tokens (pool-id uint) (amount uint))
    (let (
        (current-balance (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: tx-sender })))
        (pool-token (unwrap! (map-get? pool-tokens pool-id) ERR-POOL-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) (err u999))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
        
        ;; Update balance
        (map-set token-balances 
            { pool-id: pool-id, owner: tx-sender } 
            (- current-balance amount)
        )
        
        ;; Update pool supply
        (map-set pool-tokens pool-id (merge pool-token {
            total-supply: (- (get total-supply pool-token) amount)
        }))
        
        ;; Update global supply
        (var-set total-supply (- (var-get total-supply) amount))
        
        ;; Record burn (as transfer to null)
        (record-transfer pool-id tx-sender tx-sender amount)
        
        (print { event: "tokens-burned", pool-id: pool-id, owner: tx-sender, amount: amount })
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-token-balance (pool-id uint) (owner principal))
    (default-to u0 (map-get? token-balances { pool-id: pool-id, owner: owner }))
)

(define-read-only (get-pool-token-info (pool-id uint))
    (map-get? pool-tokens pool-id)
)

(define-read-only (get-total-supply (pool-id uint))
    (match (map-get? pool-tokens pool-id)
        pool-token (get total-supply pool-token)
        u0
    )
)

(define-read-only (get-allowance (pool-id uint) (owner principal) (spender principal))
    (default-to u0 (map-get? token-allowances { pool-id: pool-id, owner: owner, spender: spender }))
)

(define-read-only (get-transfer-history (transfer-id uint))
    (map-get? transfer-history transfer-id)
)

(define-read-only (get-token-metadata)
    {
        name: TOKEN-NAME,
        symbol: TOKEN-SYMBOL,
        decimals: TOKEN-DECIMALS,
        total-supply: (var-get total-supply),
        total-pools: (var-get total-pools-tokenized)
    }
)

(define-read-only (is-minter-authorized (minter principal))
    (is-authorized-minter minter)
)

(define-read-only (get-contract-stats)
    {
        total-supply: (var-get total-supply),
        total-pools-tokenized: (var-get total-pools-tokenized),
        contract-paused: (var-get contract-paused)
    }
)

