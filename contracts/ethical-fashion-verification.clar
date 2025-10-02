;; ethical-fashion-verification
;; QR code verification system confirming ethical manufacturing at clothing retailers

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_QR (err u203))
(define-constant ERR_EXPIRED (err u204))
(define-constant ERR_NOT_VERIFIED (err u205))

;; data vars
(define-data-var next-garment-id uint u1)
(define-data-var next-verification-id uint u1)
(define-data-var verification-validity-period uint u52560) ;; ~1 year in blocks

;; data maps
;; Garment registry with QR codes
(define-map garments
  { garment-id: uint }
  {
    qr-code: (string-ascii 64),
    manufacturer: principal,
    facility-id: uint,
    batch-id: uint,
    garment-type: (string-ascii 50),
    production-date: uint,
    retail-price: uint,
    ethical-score: uint,
    is-verified: bool,
    verification-expiry: uint
  }
)

;; QR code to garment mapping
(define-map qr-to-garment
  { qr-code: (string-ascii 64) }
  { garment-id: uint }
)

;; Retailer registrations
(define-map retailers
  { retailer: principal }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    license-number: (string-ascii 50),
    is-authorized: bool,
    registration-date: uint,
    verification-count: uint
  }
)

;; Consumer verifications log
(define-map consumer-verifications
  { verification-id: uint }
  {
    garment-id: uint,
    consumer: (optional principal),
    retailer: principal,
    verification-timestamp: uint,
    location: (string-ascii 100),
    verification-method: (string-ascii 20)
  }
)

;; Brand reputation scores
(define-map brand-reputation
  { manufacturer: principal }
  {
    total-garments: uint,
    verified-garments: uint,
    average-ethical-score: uint,
    consumer-trust-rating: uint,
    last-updated: uint
  }
)

;; Compliance tracking
(define-map compliance-records
  { garment-id: uint }
  {
    labor-standards-met: bool,
    environmental-standards-met: bool,
    supply-chain-transparent: bool,
    third-party-verified: bool,
    compliance-date: uint,
    auditor: (optional principal)
  }
)

;; public functions
;; Register a new garment with QR code
(define-public (register-garment
  (qr-code (string-ascii 64))
  (facility-id uint)
  (batch-id uint)
  (garment-type (string-ascii 50))
  (retail-price uint))
  (let 
    (
      (garment-id (var-get next-garment-id))
      (current-block burn-burn-block-height)
      (expiry-block (+ current-block (var-get verification-validity-period)))
    )
    (asserts! (> (len qr-code) u0) ERR_INVALID_QR)
    (asserts! (is-none (map-get? qr-to-garment { qr-code: qr-code })) ERR_ALREADY_EXISTS)
    (asserts! (> retail-price u0) ERR_UNAUTHORIZED)
    
    ;; Register garment
    (map-set garments
      { garment-id: garment-id }
      {
        qr-code: qr-code,
        manufacturer: tx-sender,
        facility-id: facility-id,
        batch-id: batch-id,
        garment-type: garment-type,
        production-date: current-block,
        retail-price: retail-price,
        ethical-score: u0,
        is-verified: false,
        verification-expiry: expiry-block
      }
    )
    
    ;; Map QR code to garment
    (map-set qr-to-garment
      { qr-code: qr-code }
      { garment-id: garment-id }
    )
    
    (var-set next-garment-id (+ garment-id u1))
    (ok garment-id)
  )
)

;; Register retailer
(define-public (register-retailer
  (name (string-ascii 100))
  (location (string-ascii 100))
  (license-number (string-ascii 50)))
  (begin
    (asserts! (> (len name) u0) ERR_UNAUTHORIZED)
    (asserts! (> (len license-number) u0) ERR_UNAUTHORIZED)
    
    (map-set retailers
      { retailer: tx-sender }
      {
        name: name,
        location: location,
        license-number: license-number,
        is-authorized: false,
        registration-date: burn-block-height,
        verification-count: u0
      }
    )
    
    (ok true)
  )
)

;; Authorize retailer (only contract owner)
(define-public (authorize-retailer (retailer principal))
  (let 
    (
      (retailer-data (unwrap! (map-get? retailers { retailer: retailer }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set retailers
      { retailer: retailer }
      (merge retailer-data { is-authorized: true })
    )
    
    (ok true)
  )
)

;; Verify garment by QR code (retailers and consumers)
(define-public (verify-garment-by-qr
  (qr-code (string-ascii 64))
  (verification-location (string-ascii 100))
  (method (string-ascii 20)))
  (let 
    (
      (qr-mapping (unwrap! (map-get? qr-to-garment { qr-code: qr-code }) ERR_NOT_FOUND))
      (garment-id (get garment-id qr-mapping))
      (garment (unwrap! (map-get? garments { garment-id: garment-id }) ERR_NOT_FOUND))
      (verification-id (var-get next-verification-id))
      (retailer-data (map-get? retailers { retailer: tx-sender }))
    )
    (asserts! (< burn-block-height (get verification-expiry garment)) ERR_EXPIRED)
    
    ;; Log verification
    (map-set consumer-verifications
      { verification-id: verification-id }
      {
        garment-id: garment-id,
        consumer: (if (is-some retailer-data) none (some tx-sender)),
        retailer: (if (is-some retailer-data) tx-sender CONTRACT_OWNER),
        verification-timestamp: burn-block-height,
        location: verification-location,
        verification-method: method
      }
    )
    
    ;; Update retailer verification count if applicable
    (match retailer-data
      some-retailer (map-set retailers
        { retailer: tx-sender }
        (merge some-retailer { verification-count: (+ (get verification-count some-retailer) u1) })
      )
      true
    )
    
    (var-set next-verification-id (+ verification-id u1))
    (ok garment-id)
  )
)

;; Update garment ethical score (only manufacturer or auditor)
(define-public (update-ethical-score (garment-id uint) (score uint))
  (let 
    (
      (garment (unwrap! (map-get? garments { garment-id: garment-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get manufacturer garment)) ERR_UNAUTHORIZED)
    (asserts! (<= score u100) ERR_UNAUTHORIZED)
    
    (map-set garments
      { garment-id: garment-id }
      (merge garment { ethical-score: score, is-verified: (>= score u70) })
    )
    
    ;; Update brand reputation
    (try! (update-brand-reputation (get manufacturer garment)))
    
    (ok true)
  )
)

;; Set compliance record
(define-public (set-compliance-record
  (garment-id uint)
  (labor-standards bool)
  (environmental-standards bool)
  (supply-chain-transparent bool)
  (third-party-verified bool))
  (let 
    (
      (garment (unwrap! (map-get? garments { garment-id: garment-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get manufacturer garment)) ERR_UNAUTHORIZED)
    
    (map-set compliance-records
      { garment-id: garment-id }
      {
        labor-standards-met: labor-standards,
        environmental-standards-met: environmental-standards,
        supply-chain-transparent: supply-chain-transparent,
        third-party-verified: third-party-verified,
        compliance-date: burn-block-height,
        auditor: (some tx-sender)
      }
    )
    
    (ok true)
  )
)

;; Update brand reputation (internal)
(define-public (update-brand-reputation (manufacturer principal))
  (let 
    (
      (current-reputation (default-to
        {
          total-garments: u0,
          verified-garments: u0,
          average-ethical-score: u0,
          consumer-trust-rating: u50,
          last-updated: u0
        }
        (map-get? brand-reputation { manufacturer: manufacturer })
      ))
    )
    ;; This is a simplified update - in practice would aggregate all garments
    (map-set brand-reputation
      { manufacturer: manufacturer }
      (merge current-reputation { last-updated: burn-block-height })
    )
    
    (ok true)
  )
)

;; read only functions
;; Get garment by ID
(define-read-only (get-garment (garment-id uint))
  (map-get? garments { garment-id: garment-id })
)

;; Get garment by QR code
(define-read-only (get-garment-by-qr (qr-code (string-ascii 64)))
  (match (map-get? qr-to-garment { qr-code: qr-code })
    some-mapping (map-get? garments { garment-id: (get garment-id some-mapping) })
    none
  )
)

;; Get retailer info
(define-read-only (get-retailer (retailer principal))
  (map-get? retailers { retailer: retailer })
)

;; Get verification record
(define-read-only (get-verification (verification-id uint))
  (map-get? consumer-verifications { verification-id: verification-id })
)

;; Get compliance record
(define-read-only (get-compliance-record (garment-id uint))
  (map-get? compliance-records { garment-id: garment-id })
)

;; Get brand reputation
(define-read-only (get-brand-reputation (manufacturer principal))
  (map-get? brand-reputation { manufacturer: manufacturer })
)

;; Verify garment authenticity and ethics (public verification)
(define-read-only (verify-garment-authenticity (qr-code (string-ascii 64)))
  (match (map-get? qr-to-garment { qr-code: qr-code })
    some-mapping 
      (let 
        (
          (garment-id (get garment-id some-mapping))
          (garment (unwrap-panic (map-get? garments { garment-id: garment-id })))
          (compliance (map-get? compliance-records { garment-id: garment-id }))
        )
        (ok {
          authentic: true,
          verified: (get is-verified garment),
          ethical-score: (get ethical-score garment),
          manufacturer: (get manufacturer garment),
          production-date: (get production-date garment),
          expires: (get verification-expiry garment),
          compliance-verified: (match compliance
            some-comp (and 
              (get labor-standards-met some-comp)
              (get environmental-standards-met some-comp)
            )
            false
          )
        })
      )
    ERR_NOT_FOUND
  )
)

;; Check if QR code is valid and not expired
(define-read-only (is-qr-valid (qr-code (string-ascii 64)))
  (match (map-get? qr-to-garment { qr-code: qr-code })
    some-mapping 
      (let 
        (
          (garment (unwrap-panic (map-get? garments { garment-id: (get garment-id some-mapping) })))
        )
        (< burn-block-height (get verification-expiry garment))
      )
    false
  )
)

;; Get next IDs
(define-read-only (get-next-garment-id) (var-get next-garment-id))
(define-read-only (get-next-verification-id) (var-get next-verification-id))

;; private functions
;; Generate compliance score
(define-private (calculate-compliance-score (garment-id uint))
  (let 
    (
      (compliance (unwrap-panic (map-get? compliance-records { garment-id: garment-id })))
    )
    (+ 
      (if (get labor-standards-met compliance) u25 u0)
      (if (get environmental-standards-met compliance) u25 u0)
      (if (get supply-chain-transparent compliance) u25 u0)
      (if (get third-party-verified compliance) u25 u0)
    )
  )
)

;; Validate QR code format (simplified)
(define-private (is-valid-qr-format (qr-code (string-ascii 64)))
  (and 
    (>= (len qr-code) u8)
    (<= (len qr-code) u64)
  )
)

