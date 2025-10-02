;; textile-manufacturing-registry
;; Track fabric production processes and labor conditions

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))

;; data vars
(define-data-var next-facility-id uint u1)

;; data maps
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    owner: principal,
    is-active: bool
  }
)

;; public functions
(define-public (register-facility (name (string-ascii 100)))
  (let ((facility-id (var-get next-facility-id)))
    (map-set facilities
      { facility-id: facility-id }
      {
        name: name,
        owner: tx-sender,
        is-active: true
      }
    )
    (var-set next-facility-id (+ facility-id u1))
    (ok facility-id)
  )
)

;; read only functions
(define-read-only (get-facility (facility-id uint))
  (map-get? facilities { facility-id: facility-id })
)