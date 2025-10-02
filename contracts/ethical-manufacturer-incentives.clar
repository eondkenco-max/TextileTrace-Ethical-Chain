;; ethical-manufacturer-incentives
;; Token rewards for manufacturers maintaining ethical labor standards and transparency

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_NOT_FOUND (err u401))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_INVALID_AMOUNT (err u403))
(define-constant ERR_ALREADY_CLAIMED (err u404))
(define-constant ERR_CERTIFICATION_EXPIRED (err u405))
(define-constant ERR_MINIMUM_SCORE_NOT_MET (err u406))

;; Token and reward constants
(define-constant TOKEN_SYMBOL "ETH-REWARD")
(define-constant TOKEN_DECIMALS u6)
(define-constant INITIAL_SUPPLY u100000000000) ;; 100M tokens with 6 decimals
(define-constant MINIMUM_ETHICAL_SCORE u70)
(define-constant CERTIFICATION_VALIDITY_PERIOD u52560) ;; ~1 year in blocks

;; Reward amounts (in micro-tokens)
(define-constant BASIC_CERTIFICATION_REWARD u1000000) ;; 1 token
(define-constant PREMIUM_CERTIFICATION_REWARD u5000000) ;; 5 tokens
(define-constant EXCELLENCE_CERTIFICATION_REWARD u10000000) ;; 10 tokens
(define-constant MONTHLY_COMPLIANCE_REWARD u2000000) ;; 2 tokens
(define-constant TRANSPARENCY_BONUS u500000) ;; 0.5 tokens

;; data vars
(define-data-var total-supply uint INITIAL_SUPPLY)
(define-data-var next-certification-id uint u1)
(define-data-var reward-pool-balance uint INITIAL_SUPPLY)
(define-data-var total-rewards-distributed uint u0)

;; data maps
;; Token balances
(define-map balances
  { owner: principal }
  { balance: uint }
)

;; Manufacturer certifications
(define-map manufacturer-certifications
  { manufacturer: principal }
  {
    certification-level: uint, ;; 1=Basic, 2=Premium, 3=Excellence
    ethical-score: uint,
    certification-date: uint,
    expiry-date: uint,
    certifying-authority: principal,
    facilities-count: uint,
    workers-impacted: uint,
    is-active: bool
  }
)

;; Performance tracking
(define-map performance-records
  { manufacturer: principal, period: uint }
  {
    compliance-score: uint,
    transparency-score: uint,
    worker-satisfaction: uint,
    environmental-score: uint,
    violations-count: uint,
    improvements-made: uint,
    total-score: uint
  }
)

;; Reward claims history
(define-map reward-claims
  { claim-id: uint }
  {
    manufacturer: principal,
    reward-type: (string-ascii 50),
    amount: uint,
    claim-date: uint,
    certification-level: uint,
    performance-period: uint,
    is-bonus: bool
  }
)

;; Certification programs
(define-map certification-programs
  { program-id: uint }
  {
    name: (string-ascii 100),
    requirements: (string-ascii 300),
    minimum-score: uint,
    reward-multiplier: uint,
    validity-period: uint,
    is-active: bool
  }
)

;; Manufacturer sustainability initiatives
(define-map sustainability-initiatives
  { manufacturer: principal, initiative-id: uint }
  {
    initiative-name: (string-ascii 100),
    description: (string-ascii 300),
    implementation-date: uint,
    impact-score: uint,
    verification-status: bool,
    reward-earned: uint
  }
)

;; Token allowances for transfers
(define-map allowances
  { owner: principal, spender: principal }
  { allowance: uint }
)

;; Authorized certifying bodies
(define-map authorized-certifiers
  { certifier: principal }
  {
    is-authorized: bool,
    specialization: (string-ascii 100),
    certifications-issued: uint,
    reputation-score: uint
  }
)

;; public functions
;; Initialize manufacturer certification
(define-public (certify-manufacturer
  (manufacturer principal)
  (certification-level uint)
  (ethical-score uint)
  (facilities-count uint)
  (workers-impacted uint))
  (let 
    (
      (certification-id (var-get next-certification-id))
      (expiry-date (+ burn-block-height CERTIFICATION_VALIDITY_PERIOD))
      (certifier-auth (default-to { is-authorized: false, specialization: "", certifications-issued: u0, reputation-score: u0 }
        (map-get? authorized-certifiers { certifier: tx-sender })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (get is-authorized certifier-auth)) ERR_UNAUTHORIZED)
    (asserts! (and (>= certification-level u1) (<= certification-level u3)) ERR_UNAUTHORIZED)
    (asserts! (>= ethical-score MINIMUM_ETHICAL_SCORE) ERR_MINIMUM_SCORE_NOT_MET)
    
    ;; Set certification
    (map-set manufacturer-certifications
      { manufacturer: manufacturer }
      {
        certification-level: certification-level,
        ethical-score: ethical-score,
        certification-date: burn-block-height,
        expiry-date: expiry-date,
        certifying-authority: tx-sender,
        facilities-count: facilities-count,
        workers-impacted: workers-impacted,
        is-active: true
      }
    )
    
    ;; Award initial certification reward
    (try! (award-certification-reward manufacturer certification-level))
    
    ;; Update certifier stats
    (if (get is-authorized certifier-auth)
      (map-set authorized-certifiers
        { certifier: tx-sender }
        (merge certifier-auth { certifications-issued: (+ (get certifications-issued certifier-auth) u1) })
      )
      true
    )
    
    (var-set next-certification-id (+ certification-id u1))
    (ok certification-id)
  )
)

;; Record performance metrics
(define-public (record-performance-metrics
  (manufacturer principal)
  (period uint)
  (compliance-score uint)
  (transparency-score uint)
  (worker-satisfaction uint)
  (environmental-score uint)
  (violations-count uint)
  (improvements-made uint))
  (let 
    (
      (certification (unwrap! (map-get? manufacturer-certifications { manufacturer: manufacturer }) ERR_NOT_FOUND))
      (total-score (calculate-total-performance-score compliance-score transparency-score worker-satisfaction environmental-score violations-count))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get certifying-authority certification))) ERR_UNAUTHORIZED)
    (asserts! (< burn-block-height (get expiry-date certification)) ERR_CERTIFICATION_EXPIRED)
    
    ;; Record performance
    (map-set performance-records
      { manufacturer: manufacturer, period: period }
      {
        compliance-score: compliance-score,
        transparency-score: transparency-score,
        worker-satisfaction: worker-satisfaction,
        environmental-score: environmental-score,
        violations-count: violations-count,
        improvements-made: improvements-made,
        total-score: total-score
      }
    )
    
    ;; Award monthly compliance reward if eligible
    (if (>= total-score u80)
      (try! (award-monthly-compliance-reward manufacturer period))
      true
    )
    
    ;; Award transparency bonus if applicable
    (if (>= transparency-score u90)
      (try! (award-transparency-bonus manufacturer period))
      true
    )
    
    (ok total-score)
  )
)

;; Claim certification reward
(define-public (claim-certification-reward (certification-level uint))
  (let 
    (
      (certification (unwrap! (map-get? manufacturer-certifications { manufacturer: tx-sender }) ERR_NOT_FOUND))
      (reward-amount (get-certification-reward-amount certification-level))
    )
    (asserts! (get is-active certification) ERR_CERTIFICATION_EXPIRED)
    (asserts! (< burn-block-height (get expiry-date certification)) ERR_CERTIFICATION_EXPIRED)
    (asserts! (is-eq (get certification-level certification) certification-level) ERR_UNAUTHORIZED)
    (asserts! (<= reward-amount (var-get reward-pool-balance)) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer tokens
    (try! (mint-tokens tx-sender reward-amount))
    
    ;; Update reward pool
    (var-set reward-pool-balance (- (var-get reward-pool-balance) reward-amount))
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
    
    ;; Log claim
    (try! (log-reward-claim tx-sender "certification" reward-amount certification-level u0 false))
    
    (ok reward-amount)
  )
)

;; Submit sustainability initiative
(define-public (submit-sustainability-initiative
  (initiative-id uint)
  (initiative-name (string-ascii 100))
  (description (string-ascii 300))
  (impact-score uint))
  (let 
    (
      (certification (unwrap! (map-get? manufacturer-certifications { manufacturer: tx-sender }) ERR_NOT_FOUND))
    )
    (asserts! (get is-active certification) ERR_CERTIFICATION_EXPIRED)
    (asserts! (<= impact-score u100) ERR_INVALID_AMOUNT)
    
    (map-set sustainability-initiatives
      { manufacturer: tx-sender, initiative-id: initiative-id }
      {
        initiative-name: initiative-name,
        description: description,
        implementation-date: burn-block-height,
        impact-score: impact-score,
        verification-status: false,
        reward-earned: u0
      }
    )
    
    (ok true)
  )
)

;; Verify and reward sustainability initiative
(define-public (verify-sustainability-initiative
  (manufacturer principal)
  (initiative-id uint)
  (verified bool)
  (bonus-reward uint))
  (let 
    (
      (initiative (unwrap! (map-get? sustainability-initiatives { manufacturer: manufacturer, initiative-id: initiative-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set sustainability-initiatives
      { manufacturer: manufacturer, initiative-id: initiative-id }
      (merge initiative {
        verification-status: verified,
        reward-earned: (if verified bonus-reward u0)
      })
    )
    
    ;; Award bonus if verified
    (if verified
      (begin
        (try! (mint-tokens manufacturer bonus-reward))
        (try! (log-reward-claim manufacturer "sustainability" bonus-reward u0 u0 true))
      )
      true
    )
    
    (ok verified)
  )
)

;; Authorize certifying body
(define-public (authorize-certifier
  (certifier principal)
  (specialization (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set authorized-certifiers
      { certifier: certifier }
      {
        is-authorized: true,
        specialization: specialization,
        certifications-issued: u0,
        reputation-score: u100
      }
    )
    
    (ok true)
  )
)

;; Transfer tokens between accounts
(define-public (transfer (recipient principal) (amount uint))
  (let 
    (
      (sender-balance (get-balance tx-sender))
    )
    (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update balances
    (try! (set-balance tx-sender (- sender-balance amount)))
    (try! (set-balance recipient (+ (get-balance recipient) amount)))
    
    (ok true)
  )
)

;; Renew certification
(define-public (renew-certification
  (manufacturer principal)
  (new-ethical-score uint))
  (let 
    (
      (certification (unwrap! (map-get? manufacturer-certifications { manufacturer: manufacturer }) ERR_NOT_FOUND))
      (certifier-auth (default-to { is-authorized: false, specialization: "", certifications-issued: u0, reputation-score: u0 }
        (map-get? authorized-certifiers { certifier: tx-sender })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (get is-authorized certifier-auth)) ERR_UNAUTHORIZED)
    (asserts! (>= new-ethical-score MINIMUM_ETHICAL_SCORE) ERR_MINIMUM_SCORE_NOT_MET)
    
    (map-set manufacturer-certifications
      { manufacturer: manufacturer }
      (merge certification {
        ethical-score: new-ethical-score,
        certification-date: burn-block-height,
        expiry-date: (+ burn-block-height CERTIFICATION_VALIDITY_PERIOD),
        certifying-authority: tx-sender
      })
    )
    
    (ok true)
  )
)

;; read only functions
;; Get token balance
(define-read-only (get-balance (owner principal))
  (default-to u0 (get balance (map-get? balances { owner: owner })))
)

;; Get total supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Get manufacturer certification
(define-read-only (get-manufacturer-certification (manufacturer principal))
  (map-get? manufacturer-certifications { manufacturer: manufacturer })
)

;; Get performance record
(define-read-only (get-performance-record (manufacturer principal) (period uint))
  (map-get? performance-records { manufacturer: manufacturer, period: period })
)

;; Get sustainability initiative
(define-read-only (get-sustainability-initiative (manufacturer principal) (initiative-id uint))
  (map-get? sustainability-initiatives { manufacturer: manufacturer, initiative-id: initiative-id })
)

;; Get reward claim
(define-read-only (get-reward-claim (claim-id uint))
  (map-get? reward-claims { claim-id: claim-id })
)

;; Check if manufacturer is eligible for rewards
(define-read-only (check-reward-eligibility (manufacturer principal))
  (match (map-get? manufacturer-certifications { manufacturer: manufacturer })
    some-cert
      (ok {
        is-certified: (get is-active some-cert),
        certification-level: (get certification-level some-cert),
        ethical-score: (get ethical-score some-cert),
        expires: (get expiry-date some-cert),
        eligible: (and (get is-active some-cert) (< burn-block-height (get expiry-date some-cert)))
      })
    ERR_NOT_FOUND
  )
)

;; Get reward pool status
(define-read-only (get-reward-pool-status)
  (ok {
    total-pool: INITIAL_SUPPLY,
    remaining-balance: (var-get reward-pool-balance),
    total-distributed: (var-get total-rewards-distributed),
    distribution-rate: (/ (var-get total-rewards-distributed) (max (var-get next-certification-id) u1))
  })
)

;; Get certification reward amount
(define-read-only (get-certification-reward-amount (certification-level uint))
  (if (is-eq certification-level u3)
    EXCELLENCE_CERTIFICATION_REWARD
    (if (is-eq certification-level u2)
      PREMIUM_CERTIFICATION_REWARD
      BASIC_CERTIFICATION_REWARD
    )
  )
)

;; private functions
;; Award certification reward (internal)
(define-private (award-certification-reward (manufacturer principal) (certification-level uint))
  (let 
    (
      (reward-amount (get-certification-reward-amount certification-level))
    )
    (asserts! (<= reward-amount (var-get reward-pool-balance)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (mint-tokens manufacturer reward-amount))
    (var-set reward-pool-balance (- (var-get reward-pool-balance) reward-amount))
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
    
    (ok reward-amount)
  )
)

;; Award monthly compliance reward
(define-private (award-monthly-compliance-reward (manufacturer principal) (period uint))
  (let 
    (
      (reward-amount MONTHLY_COMPLIANCE_REWARD)
    )
    (asserts! (<= reward-amount (var-get reward-pool-balance)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (mint-tokens manufacturer reward-amount))
    (var-set reward-pool-balance (- (var-get reward-pool-balance) reward-amount))
    (try! (log-reward-claim manufacturer "monthly-compliance" reward-amount u0 period false))
    
    (ok reward-amount)
  )
)

;; Award transparency bonus
(define-private (award-transparency-bonus (manufacturer principal) (period uint))
  (let 
    (
      (bonus-amount TRANSPARENCY_BONUS)
    )
    (asserts! (<= bonus-amount (var-get reward-pool-balance)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (mint-tokens manufacturer bonus-amount))
    (var-set reward-pool-balance (- (var-get reward-pool-balance) bonus-amount))
    (try! (log-reward-claim manufacturer "transparency-bonus" bonus-amount u0 period true))
    
    (ok bonus-amount)
  )
)

;; Mint tokens to recipient
(define-private (mint-tokens (recipient principal) (amount uint))
  (let 
    (
      (current-balance (get-balance recipient))
    )
    (set-balance recipient (+ current-balance amount))
  )
)

;; Set token balance
(define-private (set-balance (owner principal) (balance uint))
  (begin
    (map-set balances { owner: owner } { balance: balance })
    (ok true)
  )
)

;; Log reward claim
(define-private (log-reward-claim
  (manufacturer principal)
  (reward-type (string-ascii 50))
  (amount uint)
  (certification-level uint)
  (period uint)
  (is-bonus bool))
  (let 
    (
      (claim-id (var-get next-certification-id))
    )
    (map-set reward-claims
      { claim-id: claim-id }
      {
        manufacturer: manufacturer,
        reward-type: reward-type,
        amount: amount,
        claim-date: burn-block-height,
        certification-level: certification-level,
        performance-period: period,
        is-bonus: is-bonus
      }
    )
    (ok claim-id)
  )
)

;; Calculate total performance score
(define-private (calculate-total-performance-score
  (compliance uint)
  (transparency uint)
  (worker-satisfaction uint)
  (environmental uint)
  (violations-count uint))
  (let 
    (
      (base-score (/ (+ compliance transparency worker-satisfaction environmental) u4))
      (penalty (if (> (* violations-count u5) u30) u30 (* violations-count u5))) ;; Max 30 point penalty
    )
    (if (> base-score penalty) (- base-score penalty) u0)
  )
)

