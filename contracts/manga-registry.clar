;; MangaNet - Manga Registry Contract
;; Handles manga registration, metadata storage, ownership management, and pricing

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_MANGA_NOT_FOUND (err u101))
(define-constant ERR_INVALID_ROYALTY_RATE (err u104))
(define-constant ERR_INVALID_MANGA_STATUS (err u106))
(define-constant ERR_INVALID_PRICE (err u107))
(define-constant ERR_ALREADY_EXISTS (err u108))
(define-constant ERR_INVALID_TITLE (err u109))

;; Maximum royalty rate (95%)
(define-constant MAX_ROYALTY_RATE u9500)
;; Maximum title length
(define-constant MAX_TITLE_LENGTH u100)
;; Maximum description length
(define-constant MAX_DESCRIPTION_LENGTH u500)

;; Data Variables
(define-data-var next-manga-id uint u1)
(define-data-var total-manga-count uint u0)
(define-data-var platform-fee-rate uint u1500) ;; 15% platform fee

;; Data Maps
;; Manga information storage
(define-map manga-info
  { id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    artist: principal,
    price: uint,
    royalty-rate: uint,
    status: (string-ascii 20),
    created-at: uint,
    updated-at: uint,
    total-sold: uint,
    total-revenue: uint,
    is-active: bool
  }
)

;; Artist's manga list
(define-map artist-manga-list
  { artist: principal }
  { manga-ids: (list 100 uint) }
)

;; Manga ownership tracking
(define-map manga-ownership
  { manga-id: uint, owner: principal }
  { purchased-at: uint, access-level: (string-ascii 20) }
)

;; User purchase history
(define-map user-purchases
  { user: principal }
  { manga-ids: (list 100 uint), total-spent: uint }
)

;; Platform statistics
(define-map platform-stats
  { key: (string-ascii 20) }
  { value: uint }
)

;; Private Functions

;; Validate manga title
(define-private (is-valid-title (title (string-ascii 100)))
  (and 
    (> (len title) u0)
    (<= (len title) MAX_TITLE_LENGTH)
  )
)

;; Validate manga description
(define-private (is-valid-description (description (string-ascii 500)))
  (<= (len description) MAX_DESCRIPTION_LENGTH)
)

;; Validate royalty rate (0-95%)
(define-private (is-valid-royalty-rate (rate uint))
  (<= rate MAX_ROYALTY_RATE)
)

;; Validate price (must be positive)
(define-private (is-valid-price (price uint))
  (> price u0)
)

;; Get current block height as timestamp
(define-private (get-current-timestamp)
  stacks-block-height
)

;; Add manga ID to artist's list
(define-private (add-manga-to-artist-list (artist principal) (manga-id uint))
  (let
    (
      (current-list (default-to 
        { manga-ids: (list) } 
        (map-get? artist-manga-list { artist: artist })
      ))
    )
    (match (as-max-len? (append (get manga-ids current-list) manga-id) u100)
      new-list (map-set artist-manga-list
        { artist: artist }
        { manga-ids: new-list }
      )
      false
    )
  )
)

;; Update platform statistics
(define-private (update-platform-stat (key (string-ascii 20)) (value uint))
  (map-set platform-stats
    { key: key }
    { value: value }
  )
)

;; Public Functions

;; Register a new manga
(define-public (register-manga 
  (title (string-ascii 100)) 
  (description (string-ascii 500)) 
  (price uint) 
  (royalty-rate uint)
)
  (let
    (
      (manga-id (var-get next-manga-id))
      (current-timestamp (get-current-timestamp))
    )
    ;; Validate inputs
    (asserts! (is-valid-title title) ERR_INVALID_TITLE)
    (asserts! (is-valid-description description) ERR_INVALID_TITLE)
    (asserts! (is-valid-price price) ERR_INVALID_PRICE)
    (asserts! (is-valid-royalty-rate royalty-rate) ERR_INVALID_ROYALTY_RATE)
    
    ;; Store manga information
    (map-set manga-info
      { id: manga-id }
      {
        title: title,
        description: description,
        artist: tx-sender,
        price: price,
        royalty-rate: royalty-rate,
        status: "active",
        created-at: current-timestamp,
        updated-at: current-timestamp,
        total-sold: u0,
        total-revenue: u0,
        is-active: true
      }
    )
    
    ;; Add to artist's manga list
    (add-manga-to-artist-list tx-sender manga-id)
    
    ;; Update counters
    (var-set next-manga-id (+ manga-id u1))
    (var-set total-manga-count (+ (var-get total-manga-count) u1))
    
    ;; Update platform stats
    (update-platform-stat "total-manga" (var-get total-manga-count))
    
    (ok manga-id)
  )
)

;; Update manga price (only by artist)
(define-public (update-price (manga-id uint) (new-price uint))
  (let
    (
      (manga (unwrap! (map-get? manga-info { id: manga-id }) ERR_MANGA_NOT_FOUND))
    )
    ;; Check authorization
    (asserts! (is-eq tx-sender (get artist manga)) ERR_UNAUTHORIZED)
    ;; Validate new price
    (asserts! (is-valid-price new-price) ERR_INVALID_PRICE)
    
    ;; Update manga info
    (map-set manga-info
      { id: manga-id }
      (merge manga { 
        price: new-price,
        updated-at: (get-current-timestamp)
      })
    )
    
    (ok true)
  )
)

;; Update manga status (active/inactive)
(define-public (update-status (manga-id uint) (new-status (string-ascii 20)))
  (let
    (
      (manga (unwrap! (map-get? manga-info { id: manga-id }) ERR_MANGA_NOT_FOUND))
    )
    ;; Check authorization
    (asserts! (is-eq tx-sender (get artist manga)) ERR_UNAUTHORIZED)
    ;; Validate status
    (asserts! (or (is-eq new-status "active") (is-eq new-status "inactive")) ERR_INVALID_MANGA_STATUS)
    
    ;; Update manga info
    (map-set manga-info
      { id: manga-id }
      (merge manga { 
        status: new-status,
        is-active: (is-eq new-status "active"),
        updated-at: (get-current-timestamp)
      })
    )
    
    (ok true)
  )
)

;; Update manga metadata
(define-public (update-metadata 
  (manga-id uint) 
  (new-title (string-ascii 100)) 
  (new-description (string-ascii 500))
)
  (let
    (
      (manga (unwrap! (map-get? manga-info { id: manga-id }) ERR_MANGA_NOT_FOUND))
    )
    ;; Check authorization
    (asserts! (is-eq tx-sender (get artist manga)) ERR_UNAUTHORIZED)
    ;; Validate inputs
    (asserts! (is-valid-title new-title) ERR_INVALID_TITLE)
    (asserts! (is-valid-description new-description) ERR_INVALID_TITLE)
    
    ;; Update manga info
    (map-set manga-info
      { id: manga-id }
      (merge manga { 
        title: new-title,
        description: new-description,
        updated-at: (get-current-timestamp)
      })
    )
    
    (ok true)
  )
)

;; Record a manga sale (called by royalty distributor)
(define-public (record-sale (manga-id uint) (buyer principal) (amount uint))
  (let
    (
      (manga (unwrap! (map-get? manga-info { id: manga-id }) ERR_MANGA_NOT_FOUND))
      (current-timestamp (get-current-timestamp))
    )
    ;; Update manga sales data
    (map-set manga-info
      { id: manga-id }
      (merge manga { 
        total-sold: (+ (get total-sold manga) u1),
        total-revenue: (+ (get total-revenue manga) amount),
        updated-at: current-timestamp
      })
    )
    
    ;; Record ownership
    (map-set manga-ownership
      { manga-id: manga-id, owner: buyer }
      { purchased-at: current-timestamp, access-level: "full" }
    )
    
    ;; Update buyer's purchase history
    (let
      (
        (current-purchases (default-to 
          { manga-ids: (list), total-spent: u0 } 
          (map-get? user-purchases { user: buyer })
        ))
      )
      (match (as-max-len? (append (get manga-ids current-purchases) manga-id) u100)
        new-list (map-set user-purchases
          { user: buyer }
          {
            manga-ids: new-list,
            total-spent: (+ (get total-spent current-purchases) amount)
          }
        )
        false
      )
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get manga information
(define-read-only (get-manga-info (manga-id uint))
  (map-get? manga-info { id: manga-id })
)

;; Get manga by artist
(define-read-only (get-artist-manga (artist principal))
  (map-get? artist-manga-list { artist: artist })
)

;; Check if user owns manga
(define-read-only (owns-manga (manga-id uint) (user principal))
  (is-some (map-get? manga-ownership { manga-id: manga-id, owner: user }))
)

;; Get user's purchases
(define-read-only (get-user-purchases (user principal))
  (map-get? user-purchases { user: user })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-manga: (var-get total-manga-count),
    next-id: (var-get next-manga-id),
    platform-fee-rate: (var-get platform-fee-rate)
  }
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Check if manga is active
(define-read-only (is-manga-active (manga-id uint))
  (match (map-get? manga-info { id: manga-id })
    manga (get is-active manga)
    false
  )
)

;; Get total manga count
(define-read-only (get-total-manga-count)
  (var-get total-manga-count)
)

;; Administrative functions (contract owner only)

;; Update platform fee rate
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-rate u5000) ERR_INVALID_ROYALTY_RATE) ;; Max 50% platform fee
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; title: manga-registry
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

