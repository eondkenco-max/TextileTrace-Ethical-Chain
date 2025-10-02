;; textile-manufacturing-registry
;; Track fabric production processes and labor conditions from raw materials to finished textiles

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_STATUS (err u103))
(define-constant ERR_INVALID_SCORE (err u104))

;; data vars
(define-data-var next-facility-id uint u1)
(define-data-var next-material-id uint u1)
(define-data-var next-batch-id uint u1)

;; data maps
;; Manufacturing facilities registry
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    owner: principal,
    certification-level: uint,
    compliance-score: uint,
    is-active: bool,
    last-inspection: uint,
    worker-count: uint
  }
)

;; Raw materials tracking
(define-map raw-materials
  { material-id: uint }
  {
    material-type: (string-ascii 50),
    source-location: (string-ascii 100),
    supplier: principal,
    organic-certified: bool,
    sustainability-score: uint,
    batch-quantity: uint,
    received-date: uint
  }
)

;; Production batches
(define-map production-batches
  { batch-id: uint }
  {
    facility-id: uint,
    material-ids: (list 10 uint),
    production-date: uint,
    quantity-produced: uint,
    quality-grade: (string-ascii 20),
    environmental-impact-score: uint,
    labor-compliance-verified: bool
  }
)

;; Labor conditions tracking
(define-map labor-conditions
  { facility-id: uint }
  {
    working-hours-per-week: uint,
    minimum-wage-compliance: bool,
    safety-equipment-provided: bool,
    worker-satisfaction-score: uint,
    union-representation: bool,
    child-labor-free: bool,
    last-audit-date: uint
  }
)

;; Environmental assessments
(define-map environmental-assessments
  { facility-id: uint }
  {
    water-usage-per-unit: uint,
    energy-consumption: uint,
    waste-recycling-rate: uint,
    carbon-footprint: uint,
    renewable-energy-usage: uint,
    assessment-date: uint
  }
)

;; Authorized auditors
(define-map authorized-auditors
  { auditor: principal }
  { is-authorized: bool }
)

;; public functions
;; Register a new manufacturing facility
(define-public (register-facility 
  (name (string-ascii 100))
  (location (string-ascii 100))
  (worker-count uint))
  (let 
    (
      (facility-id (var-get next-facility-id))
    )
    (asserts! (> (len name) u0) ERR_INVALID_STATUS)
    (asserts! (> (len location) u0) ERR_INVALID_STATUS)
    
    (map-set facilities
      { facility-id: facility-id }
      {
        name: name,
        location: location,
        owner: tx-sender,
        certification-level: u0,
        compliance-score: u50,
        is-active: true,
        last-inspection: burn-block-height,
        worker-count: worker-count
      }
    )
    
    (var-set next-facility-id (+ facility-id u1))
    (ok facility-id)
  )
)

;; Register raw materials
(define-public (register-raw-material
  (material-type (string-ascii 50))
  (source-location (string-ascii 100))
  (organic-certified bool)
  (batch-quantity uint))
  (let 
    (
      (material-id (var-get next-material-id))
    )
    (asserts! (> (len material-type) u0) ERR_INVALID_STATUS)
    (asserts! (> batch-quantity u0) ERR_INVALID_STATUS)
    
    (map-set raw-materials
      { material-id: material-id }
      {
        material-type: material-type,
        source-location: source-location,
        supplier: tx-sender,
        organic-certified: organic-certified,
        sustainability-score: (if organic-certified u80 u40),
        batch-quantity: batch-quantity,
        received-date: burn-block-height
      }
    )
    
    (var-set next-material-id (+ material-id u1))
    (ok material-id)
  )
)

;; Create production batch
(define-public (create-production-batch
  (facility-id uint)
  (material-ids (list 10 uint))
  (quantity-produced uint)
  (quality-grade (string-ascii 20)))
  (let 
    (
      (batch-id (var-get next-batch-id))
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq (get owner facility) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active facility) ERR_INVALID_STATUS)
    (asserts! (> quantity-produced u0) ERR_INVALID_STATUS)
    
    (map-set production-batches
      { batch-id: batch-id }
      {
        facility-id: facility-id,
        material-ids: material-ids,
        production-date: burn-block-height,
        quantity-produced: quantity-produced,
        quality-grade: quality-grade,
        environmental-impact-score: u0,
        labor-compliance-verified: false
      }
    )
    
    (var-set next-batch-id (+ batch-id u1))
    (ok batch-id)
  )
)

;; Update labor conditions
(define-public (update-labor-conditions
  (facility-id uint)
  (working-hours uint)
  (wage-compliance bool)
  (safety-equipment bool)
  (satisfaction-score uint)
  (union-rep bool)
  (child-labor-free bool))
  (let 
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq (get owner facility) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= satisfaction-score u100) ERR_INVALID_SCORE)
    
    (map-set labor-conditions
      { facility-id: facility-id }
      {
        working-hours-per-week: working-hours,
        minimum-wage-compliance: wage-compliance,
        safety-equipment-provided: safety-equipment,
        worker-satisfaction-score: satisfaction-score,
        union-representation: union-rep,
        child-labor-free: child-labor-free,
        last-audit-date: burn-block-height
      }
    )
    
    (ok true)
  )
)

;; Update environmental assessment
(define-public (update-environmental-assessment
  (facility-id uint)
  (water-usage uint)
  (energy-consumption uint)
  (recycling-rate uint)
  (carbon-footprint uint)
  (renewable-energy uint))
  (let 
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq (get owner facility) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= recycling-rate u100) ERR_INVALID_SCORE)
    (asserts! (<= renewable-energy u100) ERR_INVALID_SCORE)
    
    (map-set environmental-assessments
      { facility-id: facility-id }
      {
        water-usage-per-unit: water-usage,
        energy-consumption: energy-consumption,
        waste-recycling-rate: recycling-rate,
        carbon-footprint: carbon-footprint,
        renewable-energy-usage: renewable-energy,
        assessment-date: burn-block-height
      }
    )
    
    (ok true)
  )
)

;; Authorize auditor
(define-public (authorize-auditor (auditor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-auditors { auditor: auditor } { is-authorized: true })
    (ok true)
  )
)

;; Update facility compliance score (only auditors)
(define-public (update-compliance-score (facility-id uint) (score uint))
  (let 
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_NOT_FOUND))
      (auditor-status (default-to { is-authorized: false } (map-get? authorized-auditors { auditor: tx-sender })))
    )
    (asserts! (get is-authorized auditor-status) ERR_UNAUTHORIZED)
    (asserts! (<= score u100) ERR_INVALID_SCORE)
    
    (map-set facilities
      { facility-id: facility-id }
      (merge facility { compliance-score: score, last-inspection: burn-block-height })
    )
    
    (ok true)
  )
)

;; read only functions
;; Get facility information
(define-read-only (get-facility (facility-id uint))
  (map-get? facilities { facility-id: facility-id })
)

;; Get raw material information
(define-read-only (get-raw-material (material-id uint))
  (map-get? raw-materials { material-id: material-id })
)

;; Get production batch information
(define-read-only (get-production-batch (batch-id uint))
  (map-get? production-batches { batch-id: batch-id })
)

;; Get labor conditions
(define-read-only (get-labor-conditions (facility-id uint))
  (map-get? labor-conditions { facility-id: facility-id })
)

;; Get environmental assessment
(define-read-only (get-environmental-assessment (facility-id uint))
  (map-get? environmental-assessments { facility-id: facility-id })
)

;; Check if facility meets ethical standards
(define-read-only (check-ethical-compliance (facility-id uint))
  (let 
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_NOT_FOUND))
      (labor (map-get? labor-conditions { facility-id: facility-id }))
      (environmental (map-get? environmental-assessments { facility-id: facility-id }))
    )
    (ok {
      facility-compliant: (>= (get compliance-score facility) u70),
      labor-compliant: (match labor 
        some-labor (and (get child-labor-free some-labor) (get minimum-wage-compliance some-labor))
        false),
      environmental-compliant: (match environmental
        some-env (>= (get waste-recycling-rate some-env) u50)
        false)
    })
  )
)

;; Get next IDs
(define-read-only (get-next-facility-id) (var-get next-facility-id))
(define-read-only (get-next-material-id) (var-get next-material-id))
(define-read-only (get-next-batch-id) (var-get next-batch-id))

;; private functions
;; Calculate overall sustainability score
(define-private (calculate-sustainability-score (facility-id uint))
  (let 
    (
      (facility (unwrap-panic (map-get? facilities { facility-id: facility-id })))
      (labor (map-get? labor-conditions { facility-id: facility-id }))
      (environmental (map-get? environmental-assessments { facility-id: facility-id }))
    )
    (+ 
      (get compliance-score facility)
      (match labor
        some-labor (/ (+ 
          (if (get child-labor-free some-labor) u20 u0)
          (if (get minimum-wage-compliance some-labor) u15 u0)
          (if (get safety-equipment-provided some-labor) u10 u0)
          (/ (get worker-satisfaction-score some-labor) u5)
        ) u4)
        u0
      )
      (match environmental
        some-env (/ (+ 
          (/ (get waste-recycling-rate some-env) u2)
          (/ (get renewable-energy-usage some-env) u2)
        ) u2)
        u0
      )
    )
  )
)

