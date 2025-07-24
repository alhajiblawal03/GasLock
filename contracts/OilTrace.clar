;; OilTrace - Carbon Footprint Tracking for Oil Extraction and Refining
;; Tokenized Carbon Credits System

;; Define the fungible token
(define-fungible-token oil-trace-carbon-credits)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-principal (err u105))
(define-constant err-invalid-string (err u106))

;; Data Variables
(define-data-var token-name (string-ascii 32) "OilTrace Carbon Credits")
(define-data-var token-symbol (string-ascii 10) "OTCC")
(define-data-var token-decimals uint u6)

;; Data Maps
(define-map oil-processes 
  uint 
  {
    operator: principal,
    process-type: (string-ascii 50),
    location: (string-ascii 100),
    carbon-footprint: uint,
    timestamp: uint,
    verified: bool
  }
)

(define-map carbon-credits
  uint
  {
    process-id: uint,
    credits-issued: uint,
    credits-retired: uint,
    price-per-credit: uint,
    issuer: principal
  }
)

(define-map operator-certifications principal bool)
(define-data-var next-process-id uint u1)
(define-data-var next-credit-id uint u1)

;; Private Functions
(define-private (get-balance-uint (account principal))
  (ft-get-balance oil-trace-carbon-credits account)
)

(define-private (is-valid-string (str (string-ascii 100)))
  (> (len str) u0)
)

(define-private (is-valid-principal (account principal))
  (not (is-eq account 'SP000000000000000000002Q6VF78))
)

;; Public Functions - Token Standard (SIP-010)
(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) err-unauthorized)
    (asserts! (>= (get-balance-uint from) amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (is-valid-principal from) err-invalid-principal)
    (asserts! (is-valid-principal to) err-invalid-principal)
    (asserts! (not (is-eq from to)) err-invalid-principal)

    (try! (ft-transfer? oil-trace-carbon-credits amount from to))
    (ok true)
  )
)

(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-balance (account principal))
  (ok (get-balance-uint account))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply oil-trace-carbon-credits))
)

(define-read-only (get-token-uri)
  (ok none)
)

;; Oil Process Management
(define-public (register-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-principal operator) err-invalid-principal)
    (asserts! (not (is-eq operator contract-owner)) err-invalid-principal)
    (map-set operator-certifications operator true)
    (ok true)
  )
)

(define-public (record-oil-process 
  (process-type (string-ascii 50))
  (location (string-ascii 100))
  (carbon-footprint uint)
)
  (let
    (
      (process-id (var-get next-process-id))
    )
    (asserts! (default-to false (map-get? operator-certifications tx-sender)) err-unauthorized)
    (asserts! (> carbon-footprint u0) err-invalid-amount)
    (asserts! (is-valid-string process-type) err-invalid-string)
    (asserts! (is-valid-string location) err-invalid-string)

    (map-set oil-processes process-id
      {
        operator: tx-sender,
        process-type: process-type,
        location: location,
        carbon-footprint: carbon-footprint,
        timestamp: block-height,
        verified: false
      }
    )
    (var-set next-process-id (+ process-id u1))
    (ok process-id)
  )
)

(define-public (verify-process (process-id uint))
  (let
    (
      (process (unwrap! (map-get? oil-processes process-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> process-id u0) err-invalid-amount)
    (asserts! (< process-id (var-get next-process-id)) err-not-found)
    (asserts! (not (get verified process)) err-invalid-amount)

    (map-set oil-processes process-id (merge process {verified: true}))
    (ok true)
  )
)

;; Carbon Credit Management
(define-public (issue-carbon-credits 
  (process-id uint)
  (credits-amount uint)
  (price-per-credit uint)
)
  (let
    (
      (process (unwrap! (map-get? oil-processes process-id) err-not-found))
      (credit-id (var-get next-credit-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get verified process) err-unauthorized)
    (asserts! (> credits-amount u0) err-invalid-amount)
    (asserts! (> process-id u0) err-invalid-amount)
    (asserts! (< process-id (var-get next-process-id)) err-not-found)
    (asserts! (>= price-per-credit u0) err-invalid-amount)

    (map-set carbon-credits credit-id
      {
        process-id: process-id,
        credits-issued: credits-amount,
        credits-retired: u0,
        price-per-credit: price-per-credit,
        issuer: (get operator process)
      }
    )

    ;; Mint tokens to operator
    (try! (ft-mint? oil-trace-carbon-credits credits-amount (get operator process)))
    (var-set next-credit-id (+ credit-id u1))
    (ok credit-id)
  )
)

(define-public (retire-carbon-credits (credit-id uint) (amount uint))
  (let
    (
      (credit (unwrap! (map-get? carbon-credits credit-id) err-not-found))
      (available-credits (- (get credits-issued credit) (get credits-retired credit)))
    )
    (asserts! (>= available-credits amount) err-insufficient-balance)
    (asserts! (>= (get-balance-uint tx-sender) amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> credit-id u0) err-invalid-amount)
    (asserts! (< credit-id (var-get next-credit-id)) err-not-found)

    ;; Burn tokens
    (try! (ft-burn? oil-trace-carbon-credits amount tx-sender))

    ;; Update retired credits
    (map-set carbon-credits credit-id 
      (merge credit {credits-retired: (+ (get credits-retired credit) amount)}))
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-oil-process (process-id uint))
  (map-get? oil-processes process-id)
)

(define-read-only (get-carbon-credit (credit-id uint))
  (map-get? carbon-credits credit-id)
)

(define-read-only (is-certified-operator (operator principal))
  (default-to false (map-get? operator-certifications operator))
)

(define-read-only (get-next-process-id)
  (var-get next-process-id)
)

(define-read-only (get-next-credit-id)
  (var-get next-credit-id)
)
