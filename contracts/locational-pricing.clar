;; Locational Pricing Contract
;; Distribution-level LMP estimation and tariff mapping

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-price (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-location-exists (err u204))
(define-constant err-invalid-parameters (err u205))

;; Pricing constants
(define-constant base-price u100) ;; Base price per kWh in micro-units
(define-constant max-price u10000)
(define-constant min-price u10)
(define-constant congestion-multiplier u150) ;; 1.5x multiplier
(define-constant loss-factor u105) ;; 5% loss factor

;; Data Variables
(define-data-var total-locations uint u0)
(define-data-var global-base-price uint base-price)
(define-data-var pricing-update-counter uint u0)

;; Data Maps

;; Location definitions
(define-map locations
  { location-id: (string-ascii 64) }
  {
    name: (string-ascii 128),
    zone: (string-ascii 32),
    registered-at: uint,
    is-active: bool,
    distance-from-source: uint, ;; in meters
    capacity-rating: uint ;; in kW
  }
)

;; Current LMP for each location
(define-map location-prices
  { location-id: (string-ascii 64) }
  {
    base-lmp: uint,
    congestion-component: uint,
    loss-component: uint,
    final-lmp: uint,
    last-updated: uint,
    update-count: uint
  }
)

;; Time-of-use tariff structure
(define-map tariff-periods
  { period-id: uint }
  {
    name: (string-ascii 32),
    start-hour: uint,
    end-hour: uint,
    multiplier: uint, ;; percentage multiplier (100 = 1.0x)
    is-active: bool
  }
)

;; Historical price records
(define-map price-history
  { history-id: uint }
  {
    location-id: (string-ascii 64),
    timestamp: uint,
    price: uint,
    demand-level: uint
  }
)

;; Grid congestion levels
(define-map congestion-status
  { zone: (string-ascii 32) }
  {
    congestion-level: uint, ;; 0-100 scale
    demand: uint,
    capacity: uint,
    last-updated: uint
  }
)

;; Authorized price operators
(define-map price-operators
  { operator: principal }
  { is-authorized: bool }
)

;; Read-only functions

(define-read-only (get-location (location-id (string-ascii 64)))
  (map-get? locations { location-id: location-id })
)

(define-read-only (get-location-price (location-id (string-ascii 64)))
  (map-get? location-prices { location-id: location-id })
)

(define-read-only (get-tariff-period (period-id uint))
  (map-get? tariff-periods { period-id: period-id })
)

(define-read-only (get-congestion-status (zone (string-ascii 32)))
  (map-get? congestion-status { zone: zone })
)

(define-read-only (get-global-base-price)
  (var-get global-base-price)
)

(define-read-only (get-total-locations)
  (var-get total-locations)
)

(define-read-only (is-price-operator (operator principal))
  (default-to false (get is-authorized (map-get? price-operators { operator: operator })))
)

(define-read-only (get-price-history (history-id uint))
  (map-get? price-history { history-id: history-id })
)

(define-read-only (calculate-final-price (location-id (string-ascii 64)) (period-id uint))
  (match (map-get? location-prices { location-id: location-id })
    price-data
      (match (map-get? tariff-periods { period-id: period-id })
        tariff
          (let
            (
              (base-lmp (get final-lmp price-data))
              (multiplier (get multiplier tariff))
              (final-price (/ (* base-lmp multiplier) u100))
            )
            (ok final-price)
          )
        err-not-found
      )
    err-not-found
  )
)

;; Private functions

(define-private (calculate-loss-component (distance uint))
  ;; Loss increases with distance
  (let
    (
      (loss-per-km (/ distance u1000)) ;; Convert meters to km
      (loss-percentage (+ u100 loss-per-km)) ;; Add 1% per km
    )
    (/ (* (var-get global-base-price) loss-percentage) u100)
  )
)

(define-private (calculate-congestion-component (zone (string-ascii 32)))
  (match (map-get? congestion-status { zone: zone })
    status
      (let
        (
          (congestion-level (get congestion-level status))
          (congestion-factor (+ u100 congestion-level)) ;; Add congestion percentage
        )
        (/ (* (var-get global-base-price) congestion-factor) u100)
      )
    u0
  )
)

(define-private (record-price-history (location-id (string-ascii 64)) (price uint) (demand uint))
  (let
    (
      (history-id (var-get pricing-update-counter))
    )
    (map-set price-history
      { history-id: history-id }
      {
        location-id: location-id,
        timestamp: stacks-block-height,
        price: price,
        demand-level: demand
      }
    )
    (var-set pricing-update-counter (+ history-id u1))
  )
)

;; Public functions

(define-public (register-location (location-id (string-ascii 64)) (name (string-ascii 128)) (zone (string-ascii 32)) (distance uint) (capacity uint))
  (let
    (
      (existing-location (map-get? locations { location-id: location-id }))
    )
    (asserts! (is-none existing-location) err-location-exists)
    (asserts! (> capacity u0) err-invalid-parameters)
    
    (map-set locations
      { location-id: location-id }
      {
        name: name,
        zone: zone,
        registered-at: stacks-block-height,
        is-active: true,
        distance-from-source: distance,
        capacity-rating: capacity
      }
    )
    
    ;; Initialize pricing
    (map-set location-prices
      { location-id: location-id }
      {
        base-lmp: (var-get global-base-price),
        congestion-component: u0,
        loss-component: (calculate-loss-component distance),
        final-lmp: (var-get global-base-price),
        last-updated: stacks-block-height,
        update-count: u0
      }
    )
    
    (var-set total-locations (+ (var-get total-locations) u1))
    (ok true)
  )
)

(define-public (update-location-price (location-id (string-ascii 64)))
  (let
    (
      (location-data (unwrap! (map-get? locations { location-id: location-id }) err-not-found))
      (zone (get zone location-data))
      (distance (get distance-from-source location-data))
      (base (var-get global-base-price))
      (loss-comp (calculate-loss-component distance))
      (congestion-comp (calculate-congestion-component zone))
      (final-price (+ base (+ loss-comp congestion-comp)))
      (price-data (unwrap! (map-get? location-prices { location-id: location-id }) err-not-found))
    )
    (asserts! (is-price-operator tx-sender) err-unauthorized)
    (asserts! (and (>= final-price min-price) (<= final-price max-price)) err-invalid-price)
    
    (map-set location-prices
      { location-id: location-id }
      {
        base-lmp: base,
        congestion-component: congestion-comp,
        loss-component: loss-comp,
        final-lmp: final-price,
        last-updated: stacks-block-height,
        update-count: (+ (get update-count price-data) u1)
      }
    )
    
    (record-price-history location-id final-price u0)
    (ok final-price)
  )
)

(define-public (update-congestion-status (zone (string-ascii 32)) (demand uint) (capacity uint))
  (let
    (
      (congestion-pct (if (> capacity u0)
                        (/ (* (- demand capacity) u100) capacity)
                        u0))
      (congestion-level (if (> congestion-pct u100) u100 congestion-pct))
    )
    (asserts! (is-price-operator tx-sender) err-unauthorized)
    
    (map-set congestion-status
      { zone: zone }
      {
        congestion-level: congestion-level,
        demand: demand,
        capacity: capacity,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (create-tariff-period (period-id uint) (name (string-ascii 32)) (start-hour uint) (end-hour uint) (multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (< start-hour u24) (< end-hour u24)) err-invalid-parameters)
    (asserts! (and (>= multiplier u50) (<= multiplier u300)) err-invalid-parameters)
    
    (map-set tariff-periods
      { period-id: period-id }
      {
        name: name,
        start-hour: start-hour,
        end-hour: end-hour,
        multiplier: multiplier,
        is-active: true
      }
    )
    (ok true)
  )
)

(define-public (update-global-base-price (new-price uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-price min-price) (<= new-price max-price)) err-invalid-price)
    (var-set global-base-price new-price)
    (ok true)
  )
)

(define-public (add-price-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set price-operators { operator: operator } { is-authorized: true })
    (ok true)
  )
)

(define-public (remove-price-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set price-operators { operator: operator } { is-authorized: false })
    (ok true)
  )
)

(define-public (deactivate-location (location-id (string-ascii 64)))
  (let
    (
      (location-data (unwrap! (map-get? locations { location-id: location-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set locations
      { location-id: location-id }
      (merge location-data { is-active: false })
    )
    (ok true)
  )
)

;; Initialize contract owner as first price operator
(map-set price-operators { operator: contract-owner } { is-authorized: true })

;; title: locational-pricing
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

