;; title: batch-verification
;; version: 1.0.0
;; summary: Batch Verification Contract for supply chain tracking and authenticity validation
;; description: A comprehensive system for tracking drug batches through the supply chain,
;;              enabling consumer verification and providing anti-counterfeiting protection

;; traits
;;

;; token definitions
;;

;; constants
;;

;; Error constants
(define-constant ERR_UNAUTHORIZED u200)
(define-constant ERR_BATCH_NOT_FOUND u201)
(define-constant ERR_VERIFICATION_NOT_FOUND u202)
(define-constant ERR_INVALID_PARAMETERS u203)
(define-constant ERR_ALREADY_VERIFIED u204)
(define-constant ERR_VERIFICATION_EXPIRED u205)
(define-constant ERR_SUSPICIOUS_ACTIVITY u206)
(define-constant ERR_BATCH_RECALLED u207)
(define-constant ERR_CHAIN_EVENT_EXISTS u208)
(define-constant ERR_INVALID_VERIFIER u209)
(define-constant ERR_RATE_LIMITED u210)

;; Application constants
(define-constant MAX_VERIFICATIONS_PER_BATCH u1000)
(define-constant MAX_CHAIN_EVENTS_PER_BATCH u50)
(define-constant VERIFICATION_VALIDITY_PERIOD u1440) ;; blocks (~1 day)
(define-constant SUSPICIOUS_VERIFICATION_THRESHOLD u10) ;; max verifications per address per day
(define-constant MAX_ALERT_MESSAGE_LENGTH u300)

;; Supply chain event types
(define-constant EVENT_MANUFACTURED u1)
(define-constant EVENT_QUALITY_TESTED u2)
(define-constant EVENT_SHIPPED u3)
(define-constant EVENT_RECEIVED u4)
(define-constant EVENT_DISTRIBUTED u5)
(define-constant EVENT_DISPENSED u6)
(define-constant EVENT_RECALLED u7)

;; Verification status constants
(define-constant VERIFICATION_PENDING u1)
(define-constant VERIFICATION_CONFIRMED u2)
(define-constant VERIFICATION_FAILED u3)
(define-constant VERIFICATION_SUSPICIOUS u4)

;; Alert severity levels
(define-constant ALERT_LOW u1)
(define-constant ALERT_MEDIUM u2)
(define-constant ALERT_HIGH u3)
(define-constant ALERT_CRITICAL u4)

;; data vars
;;
(define-data-var total-verifications uint u0)
(define-data-var total-supply-chain-events uint u0)
(define-data-var total-alerts uint u0)
(define-data-var contract-admin principal tx-sender)

;; data maps
;;

;; Supply chain tracking for each batch
(define-map supply-chain-events
  { batch-id: (string-ascii 50), event-id: uint }
  {
    event-type: uint,
    timestamp: uint,
    location: (string-ascii 200),
    handler-address: principal,
    handler-name: (string-ascii 100),
    handler-license: (string-ascii 50),
    temperature-log: (string-ascii 100), ;; for cold chain tracking
    notes: (string-ascii 300),
    verified: bool
  }
)

;; Consumer/healthcare provider verification requests
(define-map batch-verifications
  { verification-id: uint }
  {
    batch-id: (string-ascii 50),
    verifier-address: principal,
    verification-timestamp: uint,
    verification-method: (string-ascii 30), ;; QR, NFC, manual, etc.
    location: (string-ascii 200),
    device-info: (string-ascii 100),
    verification-status: uint,
    authenticity-score: uint, ;; 0-100
    risk-factors: (string-ascii 300)
  }
)

;; Anti-counterfeiting alerts and suspicious activities
(define-map security-alerts
  { alert-id: uint }
  {
    batch-id: (string-ascii 50),
    alert-type: (string-ascii 50),
    severity: uint,
    description: (string-ascii 300),
    reporter-address: principal,
    timestamp: uint,
    investigation-status: (string-ascii 50),
    resolved: bool
  }
)

;; Batch verification statistics
(define-map batch-verification-stats
  { batch-id: (string-ascii 50) }
  {
    total-verifications: uint,
    successful-verifications: uint,
    failed-verifications: uint,
    suspicious-verifications: uint,
    last-verification-timestamp: uint,
    average-authenticity-score: uint
  }
)

;; Supply chain participant registry
(define-map supply-chain-participants
  { participant-address: principal }
  {
    name: (string-ascii 100),
    participant-type: (string-ascii 30), ;; manufacturer, distributor, pharmacy, hospital
    license-number: (string-ascii 50),
    license-authority: (string-ascii 100),
    registration-date: uint,
    verified: bool,
    reputation-score: uint
  }
)

;; Rate limiting for verification requests
(define-map verification-rate-limits
  { verifier-address: principal, date: uint }
  { verification-count: uint }
)

;; Batch chain event counters
(define-map batch-event-counters
  { batch-id: (string-ascii 50) }
  { event-count: uint }
)

;; public functions
;;

;; Register a supply chain participant
(define-public (register-supply-chain-participant
                (name (string-ascii 100))
                (participant-type (string-ascii 30))
                (license-number (string-ascii 50))
                (license-authority (string-ascii 100)))
  (let (
    (current-block burn-block-height)
  )
    ;; Validate input parameters
    (asserts! (> (len name) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len participant-type) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len license-number) u0) (err ERR_INVALID_PARAMETERS))
    
    ;; Register participant
    (map-set supply-chain-participants
      { participant-address: tx-sender }
      {
        name: name,
        participant-type: participant-type,
        license-number: license-number,
        license-authority: license-authority,
        registration-date: current-block,
        verified: false,
        reputation-score: u50 ;; starting reputation score
      }
    )
    
    (ok tx-sender)
  )
)

;; Log a supply chain event for a batch
(define-public (log-supply-chain-event
                (batch-id (string-ascii 50))
                (event-type uint)
                (location (string-ascii 200))
                (handler-name (string-ascii 100))
                (handler-license (string-ascii 50))
                (temperature-log (string-ascii 100))
                (notes (string-ascii 300)))
  (let (
    (participant-data (map-get? supply-chain-participants { participant-address: tx-sender }))
    (current-block burn-block-height)
    (event-counter (default-to { event-count: u0 } (map-get? batch-event-counters { batch-id: batch-id })))
    (new-event-count (+ (get event-count event-counter) u1))
  )
    ;; Check if participant is registered
    (asserts! (is-some participant-data) (err ERR_INVALID_VERIFIER))
    
    ;; Validate event type
    (asserts! (and (>= event-type EVENT_MANUFACTURED) (<= event-type EVENT_RECALLED)) (err ERR_INVALID_PARAMETERS))
    
    ;; Check event count limit
    (asserts! (<= new-event-count MAX_CHAIN_EVENTS_PER_BATCH) (err ERR_INVALID_PARAMETERS))
    
    ;; Log supply chain event
    (map-set supply-chain-events
      { batch-id: batch-id, event-id: new-event-count }
      {
        event-type: event-type,
        timestamp: current-block,
        location: location,
        handler-address: tx-sender,
        handler-name: handler-name,
        handler-license: handler-license,
        temperature-log: temperature-log,
        notes: notes,
        verified: false
      }
    )
    
    ;; Update event counter
    (map-set batch-event-counters
      { batch-id: batch-id }
      { event-count: new-event-count }
    )
    
    ;; Increment total events
    (var-set total-supply-chain-events (+ (var-get total-supply-chain-events) u1))
    
    (ok new-event-count)
  )
)

;; Verify batch authenticity (consumer/healthcare provider)
(define-public (verify-batch-authenticity
                (batch-id (string-ascii 50))
                (verification-method (string-ascii 30))
                (location (string-ascii 200))
                (device-info (string-ascii 100)))
  (let (
    (current-block burn-block-height)
    (verification-id (+ (var-get total-verifications) u1))
    (current-stats (default-to 
                     { total-verifications: u0, successful-verifications: u0, failed-verifications: u0,
                       suspicious-verifications: u0, last-verification-timestamp: u0, average-authenticity-score: u0 }
                     (map-get? batch-verification-stats { batch-id: batch-id })))
    (rate-limit-key { verifier-address: tx-sender, date: (/ current-block u144) }) ;; daily rate limit
    (current-rate (default-to { verification-count: u0 } (map-get? verification-rate-limits rate-limit-key)))
  )
    ;; Check rate limiting
    (asserts! (< (get verification-count current-rate) SUSPICIOUS_VERIFICATION_THRESHOLD) (err ERR_RATE_LIMITED))
    
    ;; Validate parameters
    (asserts! (> (len batch-id) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len verification-method) u0) (err ERR_INVALID_PARAMETERS))
    
    ;; Calculate authenticity score (simplified algorithm)
    (let (
      (authenticity-score (calculate-authenticity-score batch-id))
      (verification-status (if (>= authenticity-score u70) VERIFICATION_CONFIRMED 
                              (if (>= authenticity-score u40) VERIFICATION_PENDING VERIFICATION_FAILED)))
    )
      ;; Record verification
      (map-set batch-verifications
        { verification-id: verification-id }
        {
          batch-id: batch-id,
          verifier-address: tx-sender,
          verification-timestamp: current-block,
          verification-method: verification-method,
          location: location,
          device-info: device-info,
          verification-status: verification-status,
          authenticity-score: authenticity-score,
          risk-factors: ""
        }
      )
      
      ;; Update statistics
      (let (
        (new-total (+ (get total-verifications current-stats) u1))
        (new-successful (if (is-eq verification-status VERIFICATION_CONFIRMED)
                           (+ (get successful-verifications current-stats) u1)
                           (get successful-verifications current-stats)))
        (new-failed (if (is-eq verification-status VERIFICATION_FAILED)
                       (+ (get failed-verifications current-stats) u1)
                       (get failed-verifications current-stats)))
        (new-avg-score (/ (+ (* (get average-authenticity-score current-stats) (get total-verifications current-stats))
                            authenticity-score) new-total))
      )
        (map-set batch-verification-stats
          { batch-id: batch-id }
          {
            total-verifications: new-total,
            successful-verifications: new-successful,
            failed-verifications: new-failed,
            suspicious-verifications: (get suspicious-verifications current-stats),
            last-verification-timestamp: current-block,
            average-authenticity-score: new-avg-score
          }
        )
      )
      
      ;; Update rate limiting
      (map-set verification-rate-limits
        rate-limit-key
        { verification-count: (+ (get verification-count current-rate) u1) }
      )
      
      ;; Increment total verifications
      (var-set total-verifications verification-id)
      
      (ok { verification-id: verification-id, 
           authenticity-score: authenticity-score, 
           status: verification-status })
    )
  )
)

;; Report suspicious activity or counterfeit batch
(define-public (report-suspicious-activity
                (batch-id (string-ascii 50))
                (alert-type (string-ascii 50))
                (severity uint)
                (description (string-ascii 300)))
  (let (
    (current-block burn-block-height)
    (alert-id (+ (var-get total-alerts) u1))
  )
    ;; Validate parameters
    (asserts! (> (len batch-id) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len alert-type) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (and (>= severity ALERT_LOW) (<= severity ALERT_CRITICAL)) (err ERR_INVALID_PARAMETERS))
    
    ;; Create alert
    (map-set security-alerts
      { alert-id: alert-id }
      {
        batch-id: batch-id,
        alert-type: alert-type,
        severity: severity,
        description: description,
        reporter-address: tx-sender,
        timestamp: current-block,
        investigation-status: "pending",
        resolved: false
      }
    )
    
    ;; Increment total alerts
    (var-set total-alerts alert-id)
    
    (ok alert-id)
  )
)

;; read only functions
;;

;; Get supply chain events for a batch
(define-read-only (get-supply-chain-events (batch-id (string-ascii 50)) (event-id uint))
  (map-get? supply-chain-events { batch-id: batch-id, event-id: event-id })
)

;; Get verification details
(define-read-only (get-verification-details (verification-id uint))
  (map-get? batch-verifications { verification-id: verification-id })
)

;; Get batch verification statistics
(define-read-only (get-batch-verification-stats (batch-id (string-ascii 50)))
  (map-get? batch-verification-stats { batch-id: batch-id })
)

;; Get security alert details
(define-read-only (get-security-alert (alert-id uint))
  (map-get? security-alerts { alert-id: alert-id })
)

;; Get supply chain participant info
(define-read-only (get-supply-chain-participant (participant-address principal))
  (map-get? supply-chain-participants { participant-address: participant-address })
)

;; Get total verifications count
(define-read-only (get-total-verifications)
  (var-get total-verifications)
)

;; Get total supply chain events count
(define-read-only (get-total-supply-chain-events)
  (var-get total-supply-chain-events)
)

;; Get total alerts count
(define-read-only (get-total-alerts)
  (var-get total-alerts)
)

;; Check if batch has suspicious activity
(define-read-only (has-suspicious-activity (batch-id (string-ascii 50)))
  (let (
    (stats (map-get? batch-verification-stats { batch-id: batch-id }))
  )
    (match stats
      stat-data (> (get suspicious-verifications stat-data) u0)
      false
    )
  )
)

;; private functions
;;

;; Calculate authenticity score based on various factors
(define-private (calculate-authenticity-score (batch-id (string-ascii 50)))
  (let (
    (base-score u80) ;; base authenticity score
    (stats (map-get? batch-verification-stats { batch-id: batch-id }))
  )
    ;; Simplified scoring algorithm - in production this would be more sophisticated
    (match stats
      stat-data 
        (let (
          (failure-rate (if (> (get total-verifications stat-data) u0)
                           (/ (* (get failed-verifications stat-data) u100) (get total-verifications stat-data))
                           u0))
          (score-reduction (/ failure-rate u2))
        )
          (if (>= base-score score-reduction) (- base-score score-reduction) u0)
        )
      base-score
    )
  )
)

;; Validate supply chain event type
(define-private (is-valid-event-type (event-type uint))
  (and (>= event-type EVENT_MANUFACTURED) (<= event-type EVENT_RECALLED))
)
