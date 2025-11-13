;; Metering Aggregator Contract
;; Smart meter and inverter telemetry ingestion with anomaly detection

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-reading (err u102))
(define-constant err-anomaly-detected (err u103))
(define-constant err-meter-exists (err u104))
(define-constant err-unauthorized (err u105))

;; Anomaly detection thresholds
(define-constant max-deviation-percent u50) ;; 50% deviation triggers anomaly
(define-constant min-reading u0)
(define-constant max-reading u1000000) ;; 1,000,000 Wh max per reading

;; Data Variables
(define-data-var reading-counter uint u0)
(define-data-var total-meters uint u0)
(define-data-var total-readings uint u0)

;; Data Maps

;; Meter registration
(define-map meters
  { meter-id: (string-ascii 64) }
  {
    owner: principal,
    location: (string-ascii 128),
    meter-type: (string-ascii 32), ;; "production" or "consumption"
    registered-at: uint,
    is-active: bool,
    last-reading: uint,
    reading-count: uint
  }
)

;; Meter readings
(define-map readings
  { reading-id: uint }
  {
    meter-id: (string-ascii 64),
    timestamp: uint,
    value: uint, ;; in Watt-hours
    is-validated: bool,
    validator: (optional principal),
    anomaly-score: uint
  }
)

;; Historical averages for anomaly detection
(define-map meter-averages
  { meter-id: (string-ascii 64) }
  {
    average-value: uint,
    sample-count: uint,
    last-updated: uint
  }
)

;; Authorized validators
(define-map validators
  { validator: principal }
  { is-authorized: bool }
)

;; Read-only functions

(define-read-only (get-meter (meter-id (string-ascii 64)))
  (map-get? meters { meter-id: meter-id })
)

(define-read-only (get-reading (reading-id uint))
  (map-get? readings { reading-id: reading-id })
)

(define-read-only (get-meter-average (meter-id (string-ascii 64)))
  (map-get? meter-averages { meter-id: meter-id })
)

(define-read-only (is-validator (validator principal))
  (default-to false (get is-authorized (map-get? validators { validator: validator })))
)

(define-read-only (get-reading-counter)
  (var-get reading-counter)
)

(define-read-only (get-total-meters)
  (var-get total-meters)
)

(define-read-only (get-total-readings)
  (var-get total-readings)
)

(define-read-only (get-meter-last-reading (meter-id (string-ascii 64)))
  (match (map-get? meters { meter-id: meter-id })
    meter (ok (get last-reading meter))
    err-not-found
  )
)

;; Private functions

(define-private (calculate-deviation (current-value uint) (average-value uint))
  (let
    (
      (diff (if (> current-value average-value)
               (- current-value average-value)
               (- average-value current-value)))
      (deviation-percent (if (> average-value u0)
                          (/ (* diff u100) average-value)
                          u0))
    )
    deviation-percent
  )
)

(define-private (is-anomaly (meter-id (string-ascii 64)) (value uint))
  (match (map-get? meter-averages { meter-id: meter-id })
    avg-data
      (let
        (
          (avg-value (get average-value avg-data))
          (deviation (calculate-deviation value avg-value))
        )
        (> deviation max-deviation-percent)
      )
    false ;; No baseline yet, not an anomaly
  )
)

(define-private (update-meter-average (meter-id (string-ascii 64)) (new-value uint))
  (match (map-get? meter-averages { meter-id: meter-id })
    avg-data
      (let
        (
          (old-avg (get average-value avg-data))
          (count (get sample-count avg-data))
          (new-count (+ count u1))
          (new-avg (/ (+ (* old-avg count) new-value) new-count))
        )
        (map-set meter-averages
          { meter-id: meter-id }
          {
            average-value: new-avg,
            sample-count: new-count,
            last-updated: stacks-block-height
          }
        )
      )
    ;; Initialize average
    (map-set meter-averages
      { meter-id: meter-id }
      {
        average-value: new-value,
        sample-count: u1,
        last-updated: stacks-block-height
      }
    )
  )
)

;; Public functions

(define-public (register-meter (meter-id (string-ascii 64)) (location (string-ascii 128)) (meter-type (string-ascii 32)))
  (let
    (
      (existing-meter (map-get? meters { meter-id: meter-id }))
    )
    (asserts! (is-none existing-meter) err-meter-exists)
    (map-set meters
      { meter-id: meter-id }
      {
        owner: tx-sender,
        location: location,
        meter-type: meter-type,
        registered-at: stacks-block-height,
        is-active: true,
        last-reading: u0,
        reading-count: u0
      }
    )
    (var-set total-meters (+ (var-get total-meters) u1))
    (ok true)
  )
)

(define-public (submit-reading (meter-id (string-ascii 64)) (value uint))
  (let
    (
      (meter-data (unwrap! (map-get? meters { meter-id: meter-id }) err-not-found))
      (reading-id (var-get reading-counter))
      (has-anomaly (is-anomaly meter-id value))
    )
    ;; Check meter ownership
    (asserts! (is-eq tx-sender (get owner meter-data)) err-unauthorized)
    
    ;; Validate reading range
    (asserts! (and (>= value min-reading) (<= value max-reading)) err-invalid-reading)
    
    ;; Store reading
    (map-set readings
      { reading-id: reading-id }
      {
        meter-id: meter-id,
        timestamp: stacks-block-height,
        value: value,
        is-validated: (not has-anomaly),
        validator: none,
        anomaly-score: (if has-anomaly u100 u0)
      }
    )
    
    ;; Update meter data
    (map-set meters
      { meter-id: meter-id }
      (merge meter-data {
        last-reading: value,
        reading-count: (+ (get reading-count meter-data) u1)
      })
    )
    
    ;; Update average if not an anomaly
    (if (not has-anomaly)
      (update-meter-average meter-id value)
      true
    )
    
    ;; Update counters
    (var-set reading-counter (+ reading-id u1))
    (var-set total-readings (+ (var-get total-readings) u1))
    
    (if has-anomaly
      err-anomaly-detected
      (ok reading-id)
    )
  )
)

(define-public (validate-reading (reading-id uint))
  (let
    (
      (reading-data (unwrap! (map-get? readings { reading-id: reading-id }) err-not-found))
    )
    (asserts! (is-validator tx-sender) err-unauthorized)
    (asserts! (not (get is-validated reading-data)) err-invalid-reading)
    
    (map-set readings
      { reading-id: reading-id }
      (merge reading-data {
        is-validated: true,
        validator: (some tx-sender),
        anomaly-score: u0
      })
    )
    
    ;; Update average with validated reading
    (update-meter-average (get meter-id reading-data) (get value reading-data))
    
    (ok true)
  )
)

(define-public (add-validator (validator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set validators { validator: validator } { is-authorized: true })
    (ok true)
  )
)

(define-public (remove-validator (validator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set validators { validator: validator } { is-authorized: false })
    (ok true)
  )
)

(define-public (deactivate-meter (meter-id (string-ascii 64)))
  (let
    (
      (meter-data (unwrap! (map-get? meters { meter-id: meter-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner meter-data)) err-unauthorized)
    (map-set meters
      { meter-id: meter-id }
      (merge meter-data { is-active: false })
    )
    (ok true)
  )
)

;; Initialize contract owner as first validator
(map-set validators { validator: contract-owner } { is-authorized: true })

;; title: metering-aggregator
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

