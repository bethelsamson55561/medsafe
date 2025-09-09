;; title: drug-registry
;; version: 1.0.0
;; summary: Drug Registry Contract for pharmaceutical batch registration and manufacturer verification
;; description: A comprehensive system for registering drug manufacturers, creating verified batches,
;;              and managing pharmaceutical supply chain data to prevent counterfeiting

;; traits
;;

;; token definitions
;;

;; constants
;;

;; Error constants
(define-constant ERR_UNAUTHORIZED u100)
(define-constant ERR_MANUFACTURER_NOT_FOUND u101)
(define-constant ERR_MANUFACTURER_ALREADY_EXISTS u102)
(define-constant ERR_BATCH_NOT_FOUND u103)
(define-constant ERR_BATCH_ALREADY_EXISTS u104)
(define-constant ERR_INVALID_PARAMETERS u105)
(define-constant ERR_BATCH_EXPIRED u106)
(define-constant ERR_BATCH_RECALLED u107)
(define-constant ERR_INSUFFICIENT_PRIVILEGES u108)
(define-constant ERR_INVALID_LICENSE u109)

;; Application constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_BATCH_ID_LENGTH u50)
(define-constant MAX_NAME_LENGTH u100)
(define-constant MAX_DESCRIPTION_LENGTH u500)
(define-constant MIN_EXPIRATION_DAYS u30) ;; Minimum 30 days from now
(define-constant SECONDS_PER_DAY u86400)

;; Batch status constants
(define-constant BATCH_STATUS_ACTIVE u1)
(define-constant BATCH_STATUS_EXPIRED u2) 
(define-constant BATCH_STATUS_RECALLED u3)
(define-constant BATCH_STATUS_DISTRIBUTED u4)
(define-constant BATCH_STATUS_DISPENSED u5)

;; Manufacturer status constants
(define-constant MANUFACTURER_ACTIVE u1)
(define-constant MANUFACTURER_SUSPENDED u2)
(define-constant MANUFACTURER_REVOKED u3)

;; data vars
;;
(define-data-var total-manufacturers uint u0)
(define-data-var total-batches uint u0)
(define-data-var contract-admin principal tx-sender)

;; data maps
;;

;; Manufacturer registry with comprehensive verification data
(define-map manufacturers
  { manufacturer-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    license-authority: (string-ascii 100),
    registration-date: uint,
    status: uint,
    contact-info: (string-ascii 200),
    facility-address: (string-ascii 300),
    quality-certifications: (string-ascii 500),
    registered-by: principal
  }
)

;; Drug batch registry with detailed tracking information
(define-map drug-batches
  { batch-id: (string-ascii 50) }
  {
    drug-name: (string-ascii 100),
    manufacturer-id: (string-ascii 50),
    manufacturing-date: uint,
    expiration-date: uint,
    quantity: uint,
    unit-type: (string-ascii 20), ;; tablets, capsules, ml, etc.
    dosage-strength: (string-ascii 50),
    lot-number: (string-ascii 30),
    facility-id: (string-ascii 30),
    quality-test-results: (string-ascii 200),
    ndc-number: (string-ascii 20), ;; National Drug Code
    status: uint,
    created-by: principal,
    creation-date: uint
  }
)

;; Batch quality control data
(define-map batch-quality-data
  { batch-id: (string-ascii 50) }
  {
    purity-percentage: uint, ;; 0-10000 (for 2 decimal places)
    potency-percentage: uint,
    contamination-test: bool, ;; true = passed, false = failed
    stability-test: bool,
    dissolution-test: bool,
    microbiological-test: bool,
    testing-lab: (string-ascii 100),
    test-date: uint,
    certificate-number: (string-ascii 50)
  }
)

;; Manufacturing facility information
(define-map manufacturing-facilities
  { facility-id: (string-ascii 30) }
  {
    name: (string-ascii 100),
    address: (string-ascii 300),
    license-number: (string-ascii 50),
    gmp-certified: bool, ;; Good Manufacturing Practice certification
    iso-certified: bool,
    last-inspection-date: uint,
    certification-expiry: uint
  }
)

;; Drug product master data
(define-map drug-products
  { drug-name: (string-ascii 100), dosage-strength: (string-ascii 50) }
  {
    generic-name: (string-ascii 100),
    therapeutic-class: (string-ascii 50),
    route-of-administration: (string-ascii 30),
    indication: (string-ascii 200),
    contraindications: (string-ascii 300),
    fda-approval-number: (string-ascii 30),
    approval-date: uint
  }
)

;; public functions
;;

;; Register a new pharmaceutical manufacturer
(define-public (register-manufacturer 
                (manufacturer-id (string-ascii 50))
                (name (string-ascii 100))
                (license-number (string-ascii 50))
                (license-authority (string-ascii 100))
                (contact-info (string-ascii 200))
                (facility-address (string-ascii 300))
                (quality-certifications (string-ascii 500)))
  (let (
    (existing-manufacturer (map-get? manufacturers { manufacturer-id: manufacturer-id }))
    (current-block burn-block-height)
  )
    ;; Check if manufacturer already exists
    (asserts! (is-none existing-manufacturer) (err ERR_MANUFACTURER_ALREADY_EXISTS))
    
    ;; Validate input parameters
    (asserts! (> (len manufacturer-id) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len name) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len license-number) u0) (err ERR_INVALID_LICENSE))
    (asserts! (> (len license-authority) u0) (err ERR_INVALID_LICENSE))
    
    ;; Register manufacturer
    (map-set manufacturers
      { manufacturer-id: manufacturer-id }
      {
        name: name,
        license-number: license-number,
        license-authority: license-authority,
        registration-date: current-block,
        status: MANUFACTURER_ACTIVE,
        contact-info: contact-info,
        facility-address: facility-address,
        quality-certifications: quality-certifications,
        registered-by: tx-sender
      }
    )
    
    ;; Increment total manufacturers count
    (var-set total-manufacturers (+ (var-get total-manufacturers) u1))
    
    (ok manufacturer-id)
  )
)

;; Create a new drug batch with comprehensive data
(define-public (create-batch 
                (batch-id (string-ascii 50))
                (drug-name (string-ascii 100))
                (manufacturer-id (string-ascii 50))
                (manufacturing-date uint)
                (expiration-date uint)
                (quantity uint)
                (unit-type (string-ascii 20))
                (dosage-strength (string-ascii 50))
                (lot-number (string-ascii 30))
                (facility-id (string-ascii 30))
                (ndc-number (string-ascii 20)))
  (let (
    (existing-batch (map-get? drug-batches { batch-id: batch-id }))
    (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: manufacturer-id }) (err ERR_MANUFACTURER_NOT_FOUND)))
    (current-block burn-block-height)
  )
    ;; Check if batch already exists
    (asserts! (is-none existing-batch) (err ERR_BATCH_ALREADY_EXISTS))
    
    ;; Verify manufacturer is active
    (asserts! (is-eq (get status manufacturer-data) MANUFACTURER_ACTIVE) (err ERR_UNAUTHORIZED))
    
    ;; Validate input parameters
    (asserts! (> (len batch-id) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> (len drug-name) u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> quantity u0) (err ERR_INVALID_PARAMETERS))
    (asserts! (> expiration-date manufacturing-date) (err ERR_INVALID_PARAMETERS))
    (asserts! (> expiration-date current-block) (err ERR_INVALID_PARAMETERS))
    
    ;; Create batch record
    (map-set drug-batches
      { batch-id: batch-id }
      {
        drug-name: drug-name,
        manufacturer-id: manufacturer-id,
        manufacturing-date: manufacturing-date,
        expiration-date: expiration-date,
        quantity: quantity,
        unit-type: unit-type,
        dosage-strength: dosage-strength,
        lot-number: lot-number,
        facility-id: facility-id,
        quality-test-results: "",
        ndc-number: ndc-number,
        status: BATCH_STATUS_ACTIVE,
        created-by: tx-sender,
        creation-date: current-block
      }
    )
    
    ;; Increment total batches count
    (var-set total-batches (+ (var-get total-batches) u1))
    
    (ok batch-id)
  )
)

;; Update batch status (for lifecycle management)
(define-public (update-batch-status (batch-id (string-ascii 50)) (new-status uint))
  (let (
    (batch-data (unwrap! (map-get? drug-batches { batch-id: batch-id }) (err ERR_BATCH_NOT_FOUND)))
    (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: (get manufacturer-id batch-data) }) (err ERR_MANUFACTURER_NOT_FOUND)))
  )
    ;; Only manufacturer or contract admin can update status
    (asserts! (or (is-eq tx-sender (get registered-by manufacturer-data))
                  (is-eq tx-sender (var-get contract-admin)))
              (err ERR_UNAUTHORIZED))
    
    ;; Validate status values
    (asserts! (and (>= new-status u1) (<= new-status u5)) (err ERR_INVALID_PARAMETERS))
    
    ;; Update batch status
    (map-set drug-batches
      { batch-id: batch-id }
      (merge batch-data { status: new-status })
    )
    
    (ok true)
  )
)

;; Record quality control test results for a batch
(define-public (record-quality-data 
                (batch-id (string-ascii 50))
                (purity-percentage uint)
                (potency-percentage uint)
                (contamination-test bool)
                (stability-test bool)
                (dissolution-test bool)
                (microbiological-test bool)
                (testing-lab (string-ascii 100))
                (certificate-number (string-ascii 50)))
  (let (
    (batch-data (unwrap! (map-get? drug-batches { batch-id: batch-id }) (err ERR_BATCH_NOT_FOUND)))
    (manufacturer-data (unwrap! (map-get? manufacturers { manufacturer-id: (get manufacturer-id batch-data) }) (err ERR_MANUFACTURER_NOT_FOUND)))
    (current-block burn-block-height)
  )
    ;; Only manufacturer can record quality data
    (asserts! (is-eq tx-sender (get registered-by manufacturer-data)) (err ERR_UNAUTHORIZED))
    
    ;; Validate percentage values (0-10000 for 2 decimal places)
    (asserts! (<= purity-percentage u10000) (err ERR_INVALID_PARAMETERS))
    (asserts! (<= potency-percentage u10000) (err ERR_INVALID_PARAMETERS))
    
    ;; Record quality control data
    (map-set batch-quality-data
      { batch-id: batch-id }
      {
        purity-percentage: purity-percentage,
        potency-percentage: potency-percentage,
        contamination-test: contamination-test,
        stability-test: stability-test,
        dissolution-test: dissolution-test,
        microbiological-test: microbiological-test,
        testing-lab: testing-lab,
        test-date: current-block,
        certificate-number: certificate-number
      }
    )
    
    (ok true)
  )
)

;; read only functions
;;

;; Get manufacturer information
(define-read-only (get-manufacturer (manufacturer-id (string-ascii 50)))
  (map-get? manufacturers { manufacturer-id: manufacturer-id })
)

;; Get batch information
(define-read-only (get-batch (batch-id (string-ascii 50)))
  (map-get? drug-batches { batch-id: batch-id })
)

;; Get batch quality data
(define-read-only (get-batch-quality-data (batch-id (string-ascii 50)))
  (map-get? batch-quality-data { batch-id: batch-id })
)

;; Check if batch is valid (not expired or recalled)
(define-read-only (is-batch-valid (batch-id (string-ascii 50)))
  (let (
    (batch-data (map-get? drug-batches { batch-id: batch-id }))
  )
    (match batch-data
      batch-info 
        (let (
          (status (get status batch-info))
          (expiry (get expiration-date batch-info))
        )
          (and (is-eq status BATCH_STATUS_ACTIVE)
               (> expiry burn-block-height))
        )
      false
    )
  )
)

;; Get total number of registered manufacturers
(define-read-only (get-total-manufacturers)
  (var-get total-manufacturers)
)

;; Get total number of registered batches
(define-read-only (get-total-batches)
  (var-get total-batches)
)

;; Verify manufacturer authenticity
(define-read-only (verify-manufacturer (manufacturer-id (string-ascii 50)))
  (let (
    (manufacturer-data (map-get? manufacturers { manufacturer-id: manufacturer-id }))
  )
    (match manufacturer-data
      manufacturer-info (is-eq (get status manufacturer-info) MANUFACTURER_ACTIVE)
      false
    )
  )
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; private functions
;;

;; Private helper function to check if caller is authorized
(define-private (is-authorized-caller (manufacturer-id (string-ascii 50)))
  (let (
    (manufacturer-data (map-get? manufacturers { manufacturer-id: manufacturer-id }))
  )
    (match manufacturer-data
      manufacturer-info (is-eq tx-sender (get registered-by manufacturer-info))
      false
    )
  )
)

;; Private helper function to validate date ranges
(define-private (is-valid-date-range (start-date uint) (end-date uint))
  (and (> end-date start-date)
       (> end-date burn-block-height)
       (> (- end-date start-date) (* MIN_EXPIRATION_DAYS SECONDS_PER_DAY)))
)
