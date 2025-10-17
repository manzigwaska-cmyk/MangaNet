;; MangaNet - Royalty Distributor Contract
;; Handles payment processing, royalty distribution, and purchase management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_MANGA_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u102))
(define-constant ERR_ALREADY_PURCHASED (err u103))
(define-constant ERR_TRANSFER_FAILED (err u105))
(define-constant ERR_INVALID_MANGA_STATUS (err u106))
(define-constant ERR_PAYMENT_FAILED (err u110))
(define-constant ERR_INVALID_AMOUNT (err u111))
(define-constant ERR_REFUND_FAILED (err u112))

;; Minimum payment amount (0.01 STX)
(define-constant MIN_PAYMENT_AMOUNT u10000)
;; Maximum refund window (blocks)
(define-constant REFUND_WINDOW u1008) ;; ~7 days

;; Data Variables
(define-data-var total-payments uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-revenue uint u0)
(define-data-var total-artist-earnings uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
;; Payment records
(define-map payment-records
  { payment-id: uint }
  {
    manga-id: uint,
    buyer: principal,
    artist: principal,
    amount: uint,
    artist-share: uint,
    platform-share: uint,
    timestamp: uint,
    status: (string-ascii 20),
    tx-hash: (optional (buff 32))
  }
)

;; Payment ID counter
(define-data-var next-payment-id uint u1)

;; User payment history
(define-map user-payment-history
  { user: principal }
  { payment-ids: (list 100 uint), total-spent: uint, purchase-count: uint }
)

;; Artist earnings tracking
(define-map artist-earnings
  { artist: principal }
  { total-earned: uint, payment-count: uint, last-payment: uint }
)

;; Refund requests
(define-map refund-requests
  { payment-id: uint }
  { requested-at: uint, reason: (string-ascii 200), status: (string-ascii 20) }
)

;; Revenue sharing splits for collaborations
(define-map revenue-splits
  { manga-id: uint }
  { collaborators: (list 10 principal), shares: (list 10 uint) }
)

;; Private Functions

;; Calculate royalty distribution
(define-private (calculate-royalty-split (amount uint) (royalty-rate uint) (platform-fee-rate uint))
  (let
    (
      (artist-share (/ (* amount royalty-rate) u10000))
      (platform-share (/ (* amount platform-fee-rate) u10000))
    )
    {
      artist-share: artist-share,
      platform-share: platform-share,
      total-distributed: (+ artist-share platform-share)
    }
  )
)

;; Get current timestamp
(define-private (get-current-timestamp)
  stacks-block-height
)

;; Update artist earnings
(define-private (update-artist-earnings (artist principal) (amount uint))
  (let
    (
      (current-earnings (default-to 
        { total-earned: u0, payment-count: u0, last-payment: u0 }
        (map-get? artist-earnings { artist: artist })
      ))
    )
    (map-set artist-earnings
      { artist: artist }
      {
        total-earned: (+ (get total-earned current-earnings) amount),
        payment-count: (+ (get payment-count current-earnings) u1),
        last-payment: (get-current-timestamp)
      }
    )
  )
)

;; Update user payment history
(define-private (update-user-payment-history (user principal) (payment-id uint) (amount uint))
  (let
    (
      (current-history (default-to 
        { payment-ids: (list), total-spent: u0, purchase-count: u0 }
        (map-get? user-payment-history { user: user })
      ))
    )
    (match (as-max-len? (append (get payment-ids current-history) payment-id) u100)
      new-list (map-set user-payment-history
        { user: user }
        {
          payment-ids: new-list,
          total-spent: (+ (get total-spent current-history) amount),
          purchase-count: (+ (get purchase-count current-history) u1)
        }
      )
      false
    )
  )
)

;; Process STX transfer
(define-private (transfer-stx (amount uint) (recipient principal))
  (stx-transfer? amount tx-sender recipient)
)

;; Validate payment amount
(define-private (is-valid-payment-amount (amount uint))
  (>= amount MIN_PAYMENT_AMOUNT)
)

;; Check if purchase is within refund window
(define-private (is-refundable (purchase-timestamp uint))
  (<= (- (get-current-timestamp) purchase-timestamp) REFUND_WINDOW)
)

;; Public Functions

;; Purchase manga with STX payment
(define-public (purchase-manga (manga-id uint) (payment-amount uint))
  (let
    (
      (manga-info (unwrap! (contract-call? .manga-registry get-manga-info manga-id) ERR_MANGA_NOT_FOUND))
      (manga-price (get price manga-info))
      (artist (get artist manga-info))
      (royalty-rate (get royalty-rate manga-info))
      (platform-fee-rate (contract-call? .manga-registry get-platform-fee-rate))
      (payment-id (var-get next-payment-id))
      (current-timestamp (get-current-timestamp))
      (royalty-split (calculate-royalty-split payment-amount royalty-rate platform-fee-rate))
    )
    ;; Validate contract not paused
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    
    ;; Validate manga is active
    (asserts! (contract-call? .manga-registry is-manga-active manga-id) ERR_INVALID_MANGA_STATUS)
    
    ;; Validate payment amount
    (asserts! (>= payment-amount manga-price) ERR_INSUFFICIENT_PAYMENT)
    (asserts! (is-valid-payment-amount payment-amount) ERR_INVALID_AMOUNT)
    
    ;; Check if already purchased
    (asserts! (not (contract-call? .manga-registry owns-manga manga-id tx-sender)) ERR_ALREADY_PURCHASED)
    
    ;; Transfer artist share
    (try! (transfer-stx (get artist-share royalty-split) artist))
    
    ;; Transfer platform share to contract owner
    (try! (transfer-stx (get platform-share royalty-split) CONTRACT_OWNER))
    
    ;; Record payment
    (map-set payment-records
      { payment-id: payment-id }
      {
        manga-id: manga-id,
        buyer: tx-sender,
        artist: artist,
        amount: payment-amount,
        artist-share: (get artist-share royalty-split),
        platform-share: (get platform-share royalty-split),
        timestamp: current-timestamp,
        status: "completed",
        tx-hash: none
      }
    )
    
    ;; Update counters and statistics
    (var-set next-payment-id (+ payment-id u1))
    (var-set total-payments (+ (var-get total-payments) u1))
    (var-set total-volume (+ (var-get total-volume) payment-amount))
    (var-set platform-revenue (+ (var-get platform-revenue) (get platform-share royalty-split)))
    (var-set total-artist-earnings (+ (var-get total-artist-earnings) (get artist-share royalty-split)))
    
    ;; Update artist earnings
    (update-artist-earnings artist (get artist-share royalty-split))
    
    ;; Update user payment history
    (update-user-payment-history tx-sender payment-id payment-amount)
    
    ;; Record sale in manga registry
    (try! (contract-call? .manga-registry record-sale manga-id tx-sender payment-amount))
    
    (ok payment-id)
  )
)

;; Request refund for recent purchase
(define-public (request-refund (payment-id uint) (reason (string-ascii 200)))
  (let
    (
      (payment (unwrap! (map-get? payment-records { payment-id: payment-id }) ERR_MANGA_NOT_FOUND))
    )
    ;; Validate buyer authorization
    (asserts! (is-eq tx-sender (get buyer payment)) ERR_UNAUTHORIZED)
    
    ;; Check refund window
    (asserts! (is-refundable (get timestamp payment)) ERR_REFUND_FAILED)
    
    ;; Check payment status
    (asserts! (is-eq (get status payment) "completed") ERR_REFUND_FAILED)
    
    ;; Record refund request
    (map-set refund-requests
      { payment-id: payment-id }
      {
        requested-at: (get-current-timestamp),
        reason: reason,
        status: "pending"
      }
    )
    
    ;; Update payment status
    (map-set payment-records
      { payment-id: payment-id }
      (merge payment { status: "refund-requested" })
    )
    
    (ok true)
  )
)

;; Process refund (admin only)
(define-public (process-refund (payment-id uint) (approve bool))
  (let
    (
      (payment (unwrap! (map-get? payment-records { payment-id: payment-id }) ERR_MANGA_NOT_FOUND))
      (refund-request (unwrap! (map-get? refund-requests { payment-id: payment-id }) ERR_MANGA_NOT_FOUND))
    )
    ;; Admin authorization
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Check refund request status
    (asserts! (is-eq (get status refund-request) "pending") ERR_REFUND_FAILED)
    
    (if approve
      (begin
        ;; Process refund - return money to buyer
        (try! (stx-transfer? (get amount payment) CONTRACT_OWNER (get buyer payment)))
        
        ;; Update payment status
        (map-set payment-records
          { payment-id: payment-id }
          (merge payment { status: "refunded" })
        )
        
        ;; Update refund request status
        (map-set refund-requests
          { payment-id: payment-id }
          (merge refund-request { status: "approved" })
        )
        
        ;; Update statistics
        (var-set total-volume (- (var-get total-volume) (get amount payment)))
        (var-set platform-revenue (- (var-get platform-revenue) (get platform-share payment)))
        (var-set total-artist-earnings (- (var-get total-artist-earnings) (get artist-share payment)))
        
        (ok true)
      )
      (begin
        ;; Reject refund
        (map-set refund-requests
          { payment-id: payment-id }
          (merge refund-request { status: "rejected" })
        )
        
        ;; Restore payment status
        (map-set payment-records
          { payment-id: payment-id }
          (merge payment { status: "completed" })
        )
        
        (ok false)
      )
    )
  )
)

;; Emergency pause/unpause contract
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Set up revenue split for collaborative works
(define-public (setup-revenue-split 
  (manga-id uint) 
  (collaborators (list 10 principal)) 
  (shares (list 10 uint))
)
  (let
    (
      (manga-info (unwrap! (contract-call? .manga-registry get-manga-info manga-id) ERR_MANGA_NOT_FOUND))
    )
    ;; Validate artist authorization
    (asserts! (is-eq tx-sender (get artist manga-info)) ERR_UNAUTHORIZED)
    
    ;; Store revenue split configuration
    (map-set revenue-splits
      { manga-id: manga-id }
      { collaborators: collaborators, shares: shares }
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get payment record
(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records { payment-id: payment-id })
)

;; Get user payment history
(define-read-only (get-user-payment-history (user principal))
  (map-get? user-payment-history { user: user })
)

;; Get artist earnings
(define-read-only (get-artist-earnings (artist principal))
  (map-get? artist-earnings { artist: artist })
)

;; Get platform statistics
(define-read-only (get-platform-statistics)
  {
    total-payments: (var-get total-payments),
    total-volume: (var-get total-volume),
    platform-revenue: (var-get platform-revenue),
    total-artist-earnings: (var-get total-artist-earnings),
    contract-paused: (var-get contract-paused),
    next-payment-id: (var-get next-payment-id)
  }
)

;; Get refund request
(define-read-only (get-refund-request (payment-id uint))
  (map-get? refund-requests { payment-id: payment-id })
)

;; Get revenue split configuration
(define-read-only (get-revenue-split (manga-id uint))
  (map-get? revenue-splits { manga-id: manga-id })
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

;; Calculate purchase price with fees
(define-read-only (calculate-purchase-breakdown (manga-id uint))
  (match (contract-call? .manga-registry get-manga-info manga-id)
    manga-info
    (let
      (
        (price (get price manga-info))
        (royalty-rate (get royalty-rate manga-info))
        (platform-fee-rate (contract-call? .manga-registry get-platform-fee-rate))
        (split (calculate-royalty-split price royalty-rate platform-fee-rate))
      )
      (some {
        total-price: price,
        artist-share: (get artist-share split),
        platform-share: (get platform-share split),
        royalty-rate: royalty-rate,
        platform-fee-rate: platform-fee-rate
      })
    )
    none
  )
)

;; Get total payments count
(define-read-only (get-total-payments)
  (var-get total-payments)
)

;; Get total volume
(define-read-only (get-total-volume)
  (var-get total-volume)
)

;; title: royalty-distributor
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

