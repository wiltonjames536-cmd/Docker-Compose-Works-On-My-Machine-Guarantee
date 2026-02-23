;; title: environment-variable-misconfiguration-blast-radius
;; version: 1.0.0
;; summary: Maps cascade of failures from one missing .env entry
;; description: This contract tracks environment variable misconfigurations and maps
;; the blast radius of failures that cascade from missing or incorrect environment
;; variables across microservices and dependent systems.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-config (err u201))
(define-constant err-config-not-found (err u202))
(define-constant err-invalid-impact-level (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-duplicate-entry (err u205))
(define-constant err-invalid-service (err u206))

;; Impact levels for cascade failures
(define-constant impact-isolated u1)
(define-constant impact-localized u2)
(define-constant impact-distributed u3)
(define-constant impact-widespread u4)
(define-constant impact-total-system-failure u5)

;; Configuration error types
(define-constant error-missing u1)
(define-constant error-incorrect-value u2)
(define-constant error-type-mismatch u3)
(define-constant error-expired-credential u4)
(define-constant error-permission-denied u5)

;; Data Variables
(define-data-var config-error-counter uint u0)
(define-data-var total-affected-services uint u0)
(define-data-var total-blast-events uint u0)
(define-data-var system-stability-index uint u100)

;; Data Maps
;; Main configuration error tracking
(define-map config-errors
  { error-id: uint }
  {
    reporter: principal,
    variable-name: (string-ascii 100),
    error-type: uint,
    initial-service: (string-ascii 50),
    timestamp: uint,
    impact-level: uint,
    blast-radius-size: uint,
    is-resolved: bool,
    resolution-block: (optional uint)
  }
)

;; Track affected services in cascade
(define-map cascade-impact
  { 
    error-id: uint,
    service-name: (string-ascii 50)
  }
  {
    failure-timestamp: uint,
    dependency-chain-depth: uint,
    recovery-time: (optional uint),
    data-loss-occurred: bool
  }
)

;; Service dependency mapping
(define-map service-dependencies
  { service-name: (string-ascii 50) }
  {
    dependent-count: uint,
    total-failures: uint,
    average-recovery-time: uint,
    criticality-score: uint
  }
)

;; Environment variable criticality
(define-map variable-criticality
  { variable-name: (string-ascii 100) }
  {
    failure-count: uint,
    total-blast-radius: uint,
    max-impact-level: uint,
    last-failure-id: uint
  }
)

;; Historical blast radius analytics
(define-map blast-radius-history
  { time-period: uint }
  {
    total-events: uint,
    average-blast-size: uint,
    max-blast-size: uint,
    critical-failures: uint
  }
)

;; Public Functions

;; Report a new environment variable misconfiguration
(define-public (report-config-error
    (variable-name (string-ascii 100))
    (error-type uint)
    (initial-service (string-ascii 50))
    (impact-level uint)
    (blast-radius uint)
  )
  (let
    (
      (error-id (+ (var-get config-error-counter) u1))
      (current-block stacks-block-height)
    )
    ;; Validate impact level
    (asserts! (and (>= impact-level impact-isolated) (<= impact-level impact-total-system-failure)) err-invalid-impact-level)
    
    ;; Validate error type
    (asserts! (and (>= error-type error-missing) (<= error-type error-permission-denied)) err-invalid-config)
    
    ;; Store configuration error
    (map-set config-errors
      { error-id: error-id }
      {
        reporter: tx-sender,
        variable-name: variable-name,
        error-type: error-type,
        initial-service: initial-service,
        timestamp: current-block,
        impact-level: impact-level,
        blast-radius-size: blast-radius,
        is-resolved: false,
        resolution-block: none
      }
    )
    
    ;; Update counters
    (var-set config-error-counter error-id)
    (var-set total-blast-events (+ (var-get total-blast-events) u1))
    (var-set total-affected-services (+ (var-get total-affected-services) blast-radius))
    
    ;; Update variable criticality tracking
    (update-variable-criticality variable-name error-id impact-level blast-radius)
    
    ;; Update service dependency data
    (update-service-impact initial-service)
    
    ;; Update system stability
    (update-stability-index impact-level blast-radius)
    
    ;; Record historical data
    (update-blast-history current-block blast-radius impact-level)
    
    (ok error-id)
  )
)

;; Add affected service to cascade
(define-public (add-cascade-service
    (error-id uint)
    (service-name (string-ascii 50))
    (chain-depth uint)
    (data-loss bool)
  )
  (let
    (
      (error-data (unwrap! (map-get? config-errors { error-id: error-id }) err-config-not-found))
    )
    ;; Verify reporter or owner
    (asserts!
      (or
        (is-eq tx-sender (get reporter error-data))
        (is-eq tx-sender contract-owner)
      )
      err-unauthorized
    )
    
    ;; Record cascade impact
    (map-set cascade-impact
      {
        error-id: error-id,
        service-name: service-name
      }
      {
        failure-timestamp: stacks-block-height,
        dependency-chain-depth: chain-depth,
        recovery-time: none,
        data-loss-occurred: data-loss
      }
    )
    
    ;; Update service dependency tracking
    (update-service-impact service-name)
    
    (ok true)
  )
)

;; Mark configuration error as resolved
(define-public (resolve-config-error (error-id uint))
  (let
    (
      (error-data (unwrap! (map-get? config-errors { error-id: error-id }) err-config-not-found))
    )
    ;; Verify reporter or owner
    (asserts!
      (or
        (is-eq tx-sender (get reporter error-data))
        (is-eq tx-sender contract-owner)
      )
      err-unauthorized
    )
    
    ;; Update error record
    (map-set config-errors
      { error-id: error-id }
      (merge error-data {
        is-resolved: true,
        resolution-block: (some stacks-block-height)
      })
    )
    
    (ok true)
  )
)

;; Calculate total blast radius for a variable
(define-public (calculate-variable-blast-radius (variable-name (string-ascii 100)))
  (ok (get-variable-total-blast variable-name))
)

;; Read-only Functions

;; Get configuration error details
(define-read-only (get-config-error (error-id uint))
  (map-get? config-errors { error-id: error-id })
)

;; Get cascade impact for specific service in error
(define-read-only (get-cascade-impact
    (error-id uint)
    (service-name (string-ascii 50))
  )
  (map-get? cascade-impact {
    error-id: error-id,
    service-name: service-name
  })
)

;; Get total blast events
(define-read-only (get-total-blast-events)
  (var-get total-blast-events)
)

;; Get total affected services across all incidents
(define-read-only (get-total-affected-services)
  (var-get total-affected-services)
)

;; Get system stability index
(define-read-only (get-stability-index)
  (var-get system-stability-index)
)

;; Get service dependency data
(define-read-only (get-service-dependencies (service-name (string-ascii 50)))
  (map-get? service-dependencies { service-name: service-name })
)

;; Get variable criticality metrics
(define-read-only (get-variable-criticality (variable-name (string-ascii 100)))
  (map-get? variable-criticality { variable-name: variable-name })
)

;; Get blast radius history for time period
(define-read-only (get-blast-history (time-period uint))
  (map-get? blast-radius-history { time-period: time-period })
)

;; Private Functions

;; Update variable criticality tracking
(define-private (update-variable-criticality
    (variable-name (string-ascii 100))
    (error-id uint)
    (impact-level uint)
    (blast-radius uint)
  )
  (let
    (
      (current-data (default-to
        { failure-count: u0, total-blast-radius: u0, max-impact-level: u0, last-failure-id: u0 }
        (map-get? variable-criticality { variable-name: variable-name })
      ))
    )
    (map-set variable-criticality
      { variable-name: variable-name }
      {
        failure-count: (+ (get failure-count current-data) u1),
        total-blast-radius: (+ (get total-blast-radius current-data) blast-radius),
        max-impact-level: (if (> impact-level (get max-impact-level current-data))
                            impact-level
                            (get max-impact-level current-data)),
        last-failure-id: error-id
      }
    )
  )
)

;; Update service impact metrics
(define-private (update-service-impact (service-name (string-ascii 50)))
  (let
    (
      (current-data (default-to
        { dependent-count: u0, total-failures: u0, average-recovery-time: u0, criticality-score: u50 }
        (map-get? service-dependencies { service-name: service-name })
      ))
    )
    (map-set service-dependencies
      { service-name: service-name }
      {
        dependent-count: (get dependent-count current-data),
        total-failures: (+ (get total-failures current-data) u1),
        average-recovery-time: (get average-recovery-time current-data),
        criticality-score: (calculate-service-criticality (+ (get total-failures current-data) u1))
      }
    )
  )
)

;; Calculate service criticality score
(define-private (calculate-service-criticality (failure-count uint))
  (if (<= failure-count u5)
    u50
    (if (<= failure-count u10)
      u70
      (if (<= failure-count u20)
        u85
        u95
      )
    )
  )
)

;; Update system stability index
(define-private (update-stability-index (impact-level uint) (blast-radius uint))
  (let
    (
      (current-stability (var-get system-stability-index))
      (deduction (/ (* (+ impact-level blast-radius) u2) u1))
    )
    (var-set system-stability-index
      (if (>= current-stability deduction)
        (- current-stability deduction)
        u0
      )
    )
  )
)

;; Update blast radius historical analytics
(define-private (update-blast-history
    (current-block uint)
    (blast-size uint)
    (impact-level uint)
  )
  (let
    (
      (time-period (/ current-block u1000))
      (current-history (default-to
        { total-events: u0, average-blast-size: u0, max-blast-size: u0, critical-failures: u0 }
        (map-get? blast-radius-history { time-period: time-period })
      ))
      (new-total-events (+ (get total-events current-history) u1))
    )
    (map-set blast-radius-history
      { time-period: time-period }
      {
        total-events: new-total-events,
        average-blast-size: (/ (+ (* (get average-blast-size current-history) (get total-events current-history)) blast-size) new-total-events),
        max-blast-size: (if (> blast-size (get max-blast-size current-history))
                         blast-size
                         (get max-blast-size current-history)),
        critical-failures: (if (>= impact-level impact-widespread)
                             (+ (get critical-failures current-history) u1)
                             (get critical-failures current-history))
      }
    )
  )
)

;; Calculate total blast radius for a variable
(define-private (get-variable-total-blast (variable-name (string-ascii 100)))
  (let
    (
      (criticality-data (map-get? variable-criticality { variable-name: variable-name }))
    )
    (match criticality-data
      data (get total-blast-radius data)
      u0
    )
  )
)

