;; title: localhost-to-production-surprise-factor
;; version: 1.0.0
;; summary: Quantifies environmental differences discovered at worst possible moment
;; description: This contract tracks and measures the surprise factor when localhost 
;; deployments encounter production realities. It records incidents, calculates severity,
;; and maintains a historical database of deployment disasters.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-incident (err u101))
(define-constant err-incident-not-found (err u102))
(define-constant err-invalid-severity (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-already-resolved (err u105))
(define-constant err-invalid-status (err u106))

;; Severity levels for surprise factors
(define-constant severity-minor u1)
(define-constant severity-moderate u2)
(define-constant severity-major u3)
(define-constant severity-critical u4)
(define-constant severity-catastrophic u5)

;; Incident status types
(define-constant status-open u1)
(define-constant status-investigating u2)
(define-constant status-resolved u3)
(define-constant status-recurring u4)

;; Data Variables
(define-data-var incident-counter uint u0)
(define-data-var total-incidents uint u0)
(define-data-var critical-incidents uint u0)
(define-data-var platform-health-score uint u100)

;; Data Maps
;; Main incident tracking map
(define-map incidents
  { incident-id: uint }
  {
    reporter: principal,
    environment-source: (string-ascii 50),
    environment-target: (string-ascii 50),
    surprise-severity: uint,
    impact-score: uint,
    description: (string-utf8 500),
    timestamp: uint,
    status: uint,
    resolution-time: (optional uint),
    affected-services: uint
  }
)

;; Track incident categories
(define-map incident-categories
  { category: (string-ascii 50) }
  { count: uint, total-impact: uint }
)

;; User reputation tracking
(define-map reporter-stats
  { reporter: principal }
  { 
    total-reports: uint,
    critical-reports: uint,
    resolved-count: uint,
    reputation-score: uint
  }
)

;; Environmental mismatch tracking
(define-map environment-mismatches
  { 
    source-env: (string-ascii 50),
    target-env: (string-ascii 50)
  }
  {
    total-incidents: uint,
    average-severity: uint,
    last-incident-id: uint
  }
)

;; Public Functions

;; Report a new deployment surprise incident
(define-public (report-incident 
    (source-env (string-ascii 50))
    (target-env (string-ascii 50))
    (severity uint)
    (impact uint)
    (description (string-utf8 500))
    (affected-services uint)
  )
  (let
    (
      (incident-id (+ (var-get incident-counter) u1))
      (current-block stacks-block-height)
    )
    ;; Validate severity level
    (asserts! (and (>= severity severity-minor) (<= severity severity-catastrophic)) err-invalid-severity)
    
    ;; Store incident
    (map-set incidents
      { incident-id: incident-id }
      {
        reporter: tx-sender,
        environment-source: source-env,
        environment-target: target-env,
        surprise-severity: severity,
        impact-score: impact,
        description: description,
        timestamp: current-block,
        status: status-open,
        resolution-time: none,
        affected-services: affected-services
      }
    )
    
    ;; Update counters
    (var-set incident-counter incident-id)
    (var-set total-incidents (+ (var-get total-incidents) u1))
    
    ;; Track critical incidents
    (if (>= severity severity-critical)
      (var-set critical-incidents (+ (var-get critical-incidents) u1))
      true
    )
    
    ;; Update reporter stats
    (update-reporter-stats tx-sender severity)
    
    ;; Update environment mismatch tracking
    (update-environment-mismatch source-env target-env incident-id severity)
    
    ;; Update platform health score
    (update-health-score severity)
    
    (ok incident-id)
  )
)

;; Update incident status
(define-public (update-incident-status (incident-id uint) (new-status uint))
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-incident-not-found))
    )
    ;; Verify reporter or owner
    (asserts! 
      (or 
        (is-eq tx-sender (get reporter incident))
        (is-eq tx-sender contract-owner)
      )
      err-unauthorized
    )
    
    ;; Validate status
    (asserts! (and (>= new-status status-open) (<= new-status status-recurring)) err-invalid-status)
    
    ;; Update incident
    (map-set incidents
      { incident-id: incident-id }
      (merge incident { 
        status: new-status,
        resolution-time: (if (is-eq new-status status-resolved) 
                           (some stacks-block-height) 
                           (get resolution-time incident))
      })
    )
    
    (ok true)
  )
)

;; Calculate and retrieve surprise factor score for environment pair
(define-public (calculate-surprise-factor 
    (source-env (string-ascii 50))
    (target-env (string-ascii 50))
  )
  (ok (get-environment-surprise-factor source-env target-env))
)

;; Read-only Functions

;; Get incident details
(define-read-only (get-incident (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

;; Get total incident count
(define-read-only (get-total-incidents)
  (var-get total-incidents)
)

;; Get critical incident count
(define-read-only (get-critical-incidents)
  (var-get critical-incidents)
)

;; Get platform health score
(define-read-only (get-platform-health)
  (var-get platform-health-score)
)

;; Get reporter statistics
(define-read-only (get-reporter-stats (reporter principal))
  (map-get? reporter-stats { reporter: reporter })
)

;; Get environment mismatch data
(define-read-only (get-environment-mismatch 
    (source-env (string-ascii 50))
    (target-env (string-ascii 50))
  )
  (map-get? environment-mismatches { 
    source-env: source-env,
    target-env: target-env
  })
)

;; Private Functions

;; Update reporter statistics
(define-private (update-reporter-stats (reporter principal) (severity uint))
  (let
    (
      (current-stats (default-to 
        { total-reports: u0, critical-reports: u0, resolved-count: u0, reputation-score: u50 }
        (map-get? reporter-stats { reporter: reporter })
      ))
    )
    (map-set reporter-stats
      { reporter: reporter }
      {
        total-reports: (+ (get total-reports current-stats) u1),
        critical-reports: (if (>= severity severity-critical)
                            (+ (get critical-reports current-stats) u1)
                            (get critical-reports current-stats)),
        resolved-count: (get resolved-count current-stats),
        reputation-score: (calculate-reputation-score 
                            (+ (get total-reports current-stats) u1)
                            (get resolved-count current-stats))
      }
    )
  )
)

;; Calculate reputation score
(define-private (calculate-reputation-score (total uint) (resolved uint))
  (if (is-eq total u0)
    u50
    (/ (* resolved u100) total)
  )
)

;; Update environment mismatch tracking
(define-private (update-environment-mismatch 
    (source-env (string-ascii 50))
    (target-env (string-ascii 50))
    (incident-id uint)
    (severity uint)
  )
  (let
    (
      (current-data (default-to
        { total-incidents: u0, average-severity: u0, last-incident-id: u0 }
        (map-get? environment-mismatches { 
          source-env: source-env,
          target-env: target-env
        })
      ))
      (new-total (+ (get total-incidents current-data) u1))
    )
    (map-set environment-mismatches
      { 
        source-env: source-env,
        target-env: target-env
      }
      {
        total-incidents: new-total,
        average-severity: (/ (+ (* (get average-severity current-data) (get total-incidents current-data)) severity) new-total),
        last-incident-id: incident-id
      }
    )
  )
)

;; Calculate environment surprise factor
(define-private (get-environment-surprise-factor 
    (source-env (string-ascii 50))
    (target-env (string-ascii 50))
  )
  (let
    (
      (mismatch-data (map-get? environment-mismatches { 
        source-env: source-env,
        target-env: target-env
      }))
    )
    (match mismatch-data
      data (* (get total-incidents data) (get average-severity data))
      u0
    )
  )
)

;; Update platform health score based on incident severity
(define-private (update-health-score (severity uint))
  (let
    (
      (current-health (var-get platform-health-score))
      (deduction (/ (* severity u5) u1))
    )
    (var-set platform-health-score 
      (if (>= current-health deduction)
        (- current-health deduction)
        u0
      )
    )
  )
)

