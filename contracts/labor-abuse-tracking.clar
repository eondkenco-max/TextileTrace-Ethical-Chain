;; labor-abuse-tracking
;; Report and track sweatshop conditions or worker rights violations in textile factories

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_EXISTS (err u302))
(define-constant ERR_INVALID_STATUS (err u303))
(define-constant ERR_INVALID_PRIORITY (err u304))
(define-constant ERR_REPORT_CLOSED (err u305))

;; Report status constants
(define-constant STATUS_OPEN u1)
(define-constant STATUS_INVESTIGATING u2)
(define-constant STATUS_RESOLVED u3)
(define-constant STATUS_CLOSED u4)

;; Priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_CRITICAL u4)

;; data vars
(define-data-var next-report-id uint u1)
(define-data-var next-investigation-id uint u1)
(define-data-var anonymous-protection-enabled bool true)

;; data maps
;; Abuse reports
(define-map abuse-reports
  { report-id: uint }
  {
    facility-id: uint,
    reporter: (optional principal),
    anonymous: bool,
    report-type: (string-ascii 50),
    description: (string-ascii 500),
    severity-level: uint,
    priority: uint,
    status: uint,
    submission-date: uint,
    location-details: (string-ascii 200),
    evidence-hash: (optional (string-ascii 64)),
    affected-workers: uint,
    is-verified: bool
  }
)

;; Factory blacklist
(define-map factory-blacklist
  { facility-id: uint }
  {
    blacklisted: bool,
    blacklist-date: uint,
    reason: (string-ascii 200),
    violation-count: uint,
    can-appeal: bool,
    blacklisted-by: principal
  }
)

;; Investigations
(define-map investigations
  { investigation-id: uint }
  {
    report-id: uint,
    investigator: principal,
    start-date: uint,
    end-date: (optional uint),
    findings: (string-ascii 500),
    evidence-collected: uint,
    recommendations: (string-ascii 300),
    status: uint
  }
)

;; Whistleblower protection
(define-map whistleblower-protection
  { reporter: principal }
  {
    protection-active: bool,
    reports-count: uint,
    last-report-date: uint,
    retaliation-reported: bool,
    support-provided: bool
  }
)

;; Compliance monitoring
(define-map compliance-monitoring
  { facility-id: uint }
  {
    monitoring-active: bool,
    last-inspection-date: uint,
    next-inspection-due: uint,
    inspector-assigned: (optional principal),
    compliance-score: uint,
    violations-count: uint,
    improvement-plan: (string-ascii 300)
  }
)

;; Legal documentation
(define-map legal-documentation
  { report-id: uint }
  {
    legal-case-opened: bool,
    case-number: (optional (string-ascii 50)),
    law-enforcement-notified: bool,
    legal-representative: (optional principal),
    court-filings: (list 5 (string-ascii 100)),
    settlement-amount: uint,
    case-status: (string-ascii 50)
  }
)

;; Authorized investigators
(define-map authorized-investigators
  { investigator: principal }
  {
    is-authorized: bool,
    specialization: (string-ascii 100),
    cases-handled: uint,
    success-rate: uint
  }
)

;; public functions
;; Submit abuse report (anonymous or identified)
(define-public (submit-abuse-report
  (facility-id uint)
  (anonymous bool)
  (report-type (string-ascii 50))
  (description (string-ascii 500))
  (severity-level uint)
  (location-details (string-ascii 200))
  (affected-workers uint))
  (let 
    (
      (report-id (var-get next-report-id))
      (priority (calculate-priority severity-level affected-workers))
    )
    (asserts! (<= severity-level u10) ERR_INVALID_STATUS)
    (asserts! (> (len description) u0) ERR_INVALID_STATUS)
    
    (map-set abuse-reports
      { report-id: report-id }
      {
        facility-id: facility-id,
        reporter: (if anonymous none (some tx-sender)),
        anonymous: anonymous,
        report-type: report-type,
        description: description,
        severity-level: severity-level,
        priority: priority,
        status: STATUS_OPEN,
        submission-date: burn-block-height,
        location-details: location-details,
        evidence-hash: none,
        affected-workers: affected-workers,
        is-verified: false
      }
    )
    
    ;; Update whistleblower protection if not anonymous
    (if (not anonymous)
      (update-whistleblower-protection tx-sender)
      true
    )
    
    ;; Auto-trigger investigation for critical reports
    (if (is-eq priority PRIORITY_CRITICAL)
      (begin
        (try! (initiate-investigation report-id CONTRACT_OWNER))
        (try! (update-facility-monitoring facility-id))
      )
      true
    )
    
    (var-set next-report-id (+ report-id u1))
    (ok report-id)
  )
)

;; Initiate investigation
(define-public (initiate-investigation (report-id uint) (investigator principal))
  (let 
    (
      (report (unwrap! (map-get? abuse-reports { report-id: report-id }) ERR_NOT_FOUND))
      (investigation-id (var-get next-investigation-id))
      (investigator-auth (default-to { is-authorized: false, specialization: "", cases-handled: u0, success-rate: u0 }
        (map-get? authorized-investigators { investigator: investigator })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (get is-authorized investigator-auth)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq (get status report) STATUS_CLOSED)) ERR_REPORT_CLOSED)
    
    ;; Update report status
    (map-set abuse-reports
      { report-id: report-id }
      (merge report { status: STATUS_INVESTIGATING })
    )
    
    ;; Create investigation record
    (map-set investigations
      { investigation-id: investigation-id }
      {
        report-id: report-id,
        investigator: investigator,
        start-date: burn-block-height,
        end-date: none,
        findings: "",
        evidence-collected: u0,
        recommendations: "",
        status: STATUS_OPEN
      }
    )
    
    (var-set next-investigation-id (+ investigation-id u1))
    (ok investigation-id)
  )
)

;; Update investigation findings
(define-public (update-investigation-findings
  (investigation-id uint)
  (findings (string-ascii 500))
  (recommendations (string-ascii 300))
  (evidence-count uint))
  (let 
    (
      (investigation (unwrap! (map-get? investigations { investigation-id: investigation-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get investigator investigation)) ERR_UNAUTHORIZED)
    
    (map-set investigations
      { investigation-id: investigation-id }
      (merge investigation {
        findings: findings,
        recommendations: recommendations,
        evidence-collected: evidence-count
      })
    )
    
    (ok true)
  )
)

;; Close investigation and update report
(define-public (close-investigation
  (investigation-id uint)
  (verified bool)
  (final-status uint))
  (let 
    (
      (investigation (unwrap! (map-get? investigations { investigation-id: investigation-id }) ERR_NOT_FOUND))
      (report (unwrap! (map-get? abuse-reports { report-id: (get report-id investigation) }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get investigator investigation)) ERR_UNAUTHORIZED)
    (asserts! (or (is-eq final-status STATUS_RESOLVED) (is-eq final-status STATUS_CLOSED)) ERR_INVALID_STATUS)
    
    ;; Close investigation
    (map-set investigations
      { investigation-id: investigation-id }
      (merge investigation { 
        end-date: (some burn-block-height), 
        status: final-status 
      })
    )
    
    ;; Update report
    (map-set abuse-reports
      { report-id: (get report-id investigation) }
      (merge report { 
        status: final-status, 
        is-verified: verified 
      })
    )
    
    ;; If verified and severe, consider blacklisting
    (if (and verified (>= (get severity-level report) u7))
      (try! (consider-facility-blacklist (get facility-id report)))
      true
    )
    
    (ok true)
  )
)

;; Blacklist facility
(define-public (blacklist-facility
  (facility-id uint)
  (reason (string-ascii 200)))
  (let 
    (
      (current-blacklist (map-get? factory-blacklist { facility-id: facility-id }))
      (violation-count (match current-blacklist
        some-blacklist (+ (get violation-count some-blacklist) u1)
        u1
      ))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set factory-blacklist
      { facility-id: facility-id }
      {
        blacklisted: true,
        blacklist-date: burn-block-height,
        reason: reason,
        violation-count: violation-count,
        can-appeal: true,
        blacklisted-by: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Submit appeal for blacklisted facility
(define-public (submit-blacklist-appeal
  (facility-id uint)
  (appeal-reason (string-ascii 300)))
  (let 
    (
      (blacklist (unwrap! (map-get? factory-blacklist { facility-id: facility-id }) ERR_NOT_FOUND))
    )
    (asserts! (get blacklisted blacklist) ERR_NOT_FOUND)
    (asserts! (get can-appeal blacklist) ERR_UNAUTHORIZED)
    
    ;; In a full implementation, this would create an appeal record
    ;; For now, we'll allow immediate appeals to be processed
    (ok true)
  )
)

;; Authorize investigator
(define-public (authorize-investigator
  (investigator principal)
  (specialization (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set authorized-investigators
      { investigator: investigator }
      {
        is-authorized: true,
        specialization: specialization,
        cases-handled: u0,
        success-rate: u100
      }
    )
    
    (ok true)
  )
)

;; Create legal documentation
(define-public (create-legal-documentation
  (report-id uint)
  (case-number (string-ascii 50))
  (notify-law-enforcement bool))
  (let 
    (
      (report (unwrap! (map-get? abuse-reports { report-id: report-id }) ERR_NOT_FOUND))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (get is-verified report)) ERR_UNAUTHORIZED)
    
    (map-set legal-documentation
      { report-id: report-id }
      {
        legal-case-opened: true,
        case-number: (some case-number),
        law-enforcement-notified: notify-law-enforcement,
        legal-representative: (some tx-sender),
        court-filings: (list),
        settlement-amount: u0,
        case-status: "pending"
      }
    )
    
    (ok true)
  )
)

;; read only functions
;; Get abuse report
(define-read-only (get-abuse-report (report-id uint))
  (map-get? abuse-reports { report-id: report-id })
)

;; Get investigation
(define-read-only (get-investigation (investigation-id uint))
  (map-get? investigations { investigation-id: investigation-id })
)

;; Check if facility is blacklisted
(define-read-only (is-facility-blacklisted (facility-id uint))
  (match (map-get? factory-blacklist { facility-id: facility-id })
    some-blacklist (get blacklisted some-blacklist)
    false
  )
)

;; Get facility blacklist info
(define-read-only (get-facility-blacklist (facility-id uint))
  (map-get? factory-blacklist { facility-id: facility-id })
)

;; Get compliance monitoring
(define-read-only (get-compliance-monitoring (facility-id uint))
  (map-get? compliance-monitoring { facility-id: facility-id })
)

;; Get legal documentation
(define-read-only (get-legal-documentation (report-id uint))
  (map-get? legal-documentation { report-id: report-id })
)

;; Get whistleblower protection status
(define-read-only (get-whistleblower-protection (reporter principal))
  (map-get? whistleblower-protection { reporter: reporter })
)

;; Get facility risk assessment
(define-read-only (get-facility-risk-assessment (facility-id uint))
  (let 
    (
      (blacklist (map-get? factory-blacklist { facility-id: facility-id }))
      (monitoring (map-get? compliance-monitoring { facility-id: facility-id }))
    )
    (ok {
      blacklisted: (match blacklist some-bl (get blacklisted some-bl) false),
      violation-count: (match blacklist some-bl (get violation-count some-bl) u0),
      compliance-score: (match monitoring some-mon (get compliance-score some-mon) u50),
      risk-level: (calculate-risk-level facility-id)
    })
  )
)

;; Get next IDs
(define-read-only (get-next-report-id) (var-get next-report-id))
(define-read-only (get-next-investigation-id) (var-get next-investigation-id))

;; private functions
;; Calculate priority based on severity and affected workers
(define-private (calculate-priority (severity uint) (affected-workers uint))
  (if (or (>= severity u8) (>= affected-workers u100))
    PRIORITY_CRITICAL
    (if (or (>= severity u6) (>= affected-workers u50))
      PRIORITY_HIGH
      (if (>= severity u4)
        PRIORITY_MEDIUM
        PRIORITY_LOW
      )
    )
  )
)

;; Update whistleblower protection
(define-private (update-whistleblower-protection (reporter principal))
  (let 
    (
      (current-protection (default-to
        {
          protection-active: false,
          reports-count: u0,
          last-report-date: u0,
          retaliation-reported: false,
          support-provided: false
        }
        (map-get? whistleblower-protection { reporter: reporter })
      ))
    )
    (map-set whistleblower-protection
      { reporter: reporter }
      {
        protection-active: true,
        reports-count: (+ (get reports-count current-protection) u1),
        last-report-date: burn-block-height,
        retaliation-reported: (get retaliation-reported current-protection),
        support-provided: true
      }
    )
    true
  )
)

;; Consider facility for blacklisting
(define-private (consider-facility-blacklist (facility-id uint))
  (let 
    (
      (current-blacklist (map-get? factory-blacklist { facility-id: facility-id }))
      (violation-count (match current-blacklist
        some-blacklist (get violation-count some-blacklist)
        u0
      ))
    )
    ;; Auto-blacklist if 3 or more verified violations
    (if (>= violation-count u3)
      (blacklist-facility facility-id "Multiple verified violations")
      (ok false)
    )
  )
)

;; Update facility monitoring
(define-private (update-facility-monitoring (facility-id uint))
  (let 
    (
      (current-monitoring (default-to
        {
          monitoring-active: false,
          last-inspection-date: u0,
          next-inspection-due: u0,
          inspector-assigned: none,
          compliance-score: u50,
          violations-count: u0,
          improvement-plan: ""
        }
        (map-get? compliance-monitoring { facility-id: facility-id })
      ))
    )
    (map-set compliance-monitoring
      { facility-id: facility-id }
      (merge current-monitoring {
        monitoring-active: true,
        next-inspection-due: (+ burn-block-height u5040), ;; ~1 month
        violations-count: (+ (get violations-count current-monitoring) u1)
      })
    )
    (ok true)
  )
)

;; Calculate risk level
(define-private (calculate-risk-level (facility-id uint))
  (let 
    (
      (blacklist (map-get? factory-blacklist { facility-id: facility-id }))
      (monitoring (map-get? compliance-monitoring { facility-id: facility-id }))
    )
    (if (match blacklist some-bl (get blacklisted some-bl) false)
      u4 ;; Critical risk
      (match monitoring
        some-mon (if (<= (get compliance-score some-mon) u30)
          u3 ;; High risk
          (if (<= (get compliance-score some-mon) u60)
            u2 ;; Medium risk
            u1 ;; Low risk
          )
        )
        u2 ;; Medium risk (unknown)
      )
    )
  )
)

