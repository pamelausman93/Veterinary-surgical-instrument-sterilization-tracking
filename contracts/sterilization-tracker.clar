;; title: sterilization-tracker
;; version: 1.0.0
;; summary: Veterinary surgical instrument sterilization tracking and verification system
;; description: Document sterilization cycles, track indicator results, manage instrument sets, 
;;              maintain records, and ensure surgical sterility

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-status (err u105))

;; Status codes
(define-constant status-pending u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-failed u4)
(define-constant status-verified u5)

;; Biological indicator results
(define-constant indicator-pass u1)
(define-constant indicator-fail u2)
(define-constant indicator-inconclusive u3)

;; Data Variables
(define-data-var cycle-counter uint u0)
(define-data-var instrument-set-counter uint u0)
(define-data-var indicator-test-counter uint u0)
(define-data-var equipment-counter uint u0)

;; Data Maps

;; Sterilization equipment registry
(define-map sterilization-equipment
  { equipment-id: uint }
  {
    equipment-name: (string-ascii 100),
    equipment-type: (string-ascii 50),
    serial-number: (string-ascii 50),
    location: (string-ascii 100),
    registered-by: principal,
    registered-at: uint,
    active: bool
  }
)

;; Sterilization cycles
(define-map sterilization-cycles
  { cycle-id: uint }
  {
    equipment-id: uint,
    operator: principal,
    start-time: uint,
    end-time: uint,
    temperature: uint,
    pressure: uint,
    duration: uint,
    cycle-type: (string-ascii 50),
    status: uint,
    notes: (string-utf8 500)
  }
)

;; Biological indicator tests
(define-map biological-indicators
  { indicator-id: uint }
  {
    cycle-id: uint,
    test-type: (string-ascii 50),
    lot-number: (string-ascii 50),
    test-date: uint,
    incubation-start: uint,
    incubation-end: uint,
    result: uint,
    tested-by: principal,
    verified-by: (optional principal),
    notes: (string-utf8 500)
  }
)

;; Instrument sets
(define-map instrument-sets
  { set-id: uint }
  {
    set-name: (string-ascii 100),
    set-description: (string-utf8 500),
    item-count: uint,
    created-by: principal,
    created-at: uint,
    current-cycle-id: (optional uint),
    last-sterilized: (optional uint),
    sterility-status: bool
  }
)

;; Cycle to instrument set mapping
(define-map cycle-instrument-sets
  { cycle-id: uint, set-id: uint }
  { added-at: uint, added-by: principal }
)

;; Operator records
(define-map operators
  { operator: principal }
  {
    name: (string-ascii 100),
    certification-number: (string-ascii 50),
    registered-at: uint,
    active: bool
  }
)

;; Public Functions

;; Register sterilization equipment
(define-public (register-equipment (equipment-name (string-ascii 100)) 
                                   (equipment-type (string-ascii 50))
                                   (serial-number (string-ascii 50))
                                   (location (string-ascii 100)))
  (let
    (
      (equipment-id (+ (var-get equipment-counter) u1))
    )
    (asserts! (> (len equipment-name) u0) err-invalid-input)
    (asserts! (> (len serial-number) u0) err-invalid-input)
    
    (map-set sterilization-equipment
      { equipment-id: equipment-id }
      {
        equipment-name: equipment-name,
        equipment-type: equipment-type,
        serial-number: serial-number,
        location: location,
        registered-by: tx-sender,
        registered-at: block-height,
        active: true
      }
    )
    
    (var-set equipment-counter equipment-id)
    (ok equipment-id)
  )
)

;; Register an operator
(define-public (register-operator (name (string-ascii 100)) (certification-number (string-ascii 50)))
  (begin
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len certification-number) u0) err-invalid-input)
    
    (map-set operators
      { operator: tx-sender }
      {
        name: name,
        certification-number: certification-number,
        registered-at: block-height,
        active: true
      }
    )
    (ok true)
  )
)

;; Start a sterilization cycle
(define-public (start-sterilization-cycle (equipment-id uint)
                                          (temperature uint)
                                          (pressure uint)
                                          (duration uint)
                                          (cycle-type (string-ascii 50)))
  (let
    (
      (cycle-id (+ (var-get cycle-counter) u1))
    )
    (asserts! (is-some (map-get? sterilization-equipment { equipment-id: equipment-id })) err-not-found)
    (asserts! (> temperature u0) err-invalid-input)
    (asserts! (> duration u0) err-invalid-input)
    
    (map-set sterilization-cycles
      { cycle-id: cycle-id }
      {
        equipment-id: equipment-id,
        operator: tx-sender,
        start-time: block-height,
        end-time: u0,
        temperature: temperature,
        pressure: pressure,
        duration: duration,
        cycle-type: cycle-type,
        status: status-in-progress,
        notes: u""
      }
    )
    
    (var-set cycle-counter cycle-id)
    (ok cycle-id)
  )
)

;; Complete a sterilization cycle
(define-public (complete-sterilization-cycle (cycle-id uint) (notes (string-utf8 500)))
  (let
    (
      (cycle (unwrap! (map-get? sterilization-cycles { cycle-id: cycle-id }) err-not-found))
    )
    (asserts! (is-eq (get operator cycle) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status cycle) status-in-progress) err-invalid-status)
    
    (map-set sterilization-cycles
      { cycle-id: cycle-id }
      (merge cycle {
        end-time: block-height,
        status: status-completed,
        notes: notes
      })
    )
    (ok true)
  )
)

;; Record biological indicator test
(define-public (record-biological-indicator (cycle-id uint)
                                            (test-type (string-ascii 50))
                                            (lot-number (string-ascii 50))
                                            (incubation-start uint)
                                            (incubation-end uint)
                                            (result uint)
                                            (notes (string-utf8 500)))
  (let
    (
      (indicator-id (+ (var-get indicator-test-counter) u1))
      (cycle (unwrap! (map-get? sterilization-cycles { cycle-id: cycle-id }) err-not-found))
    )
    (asserts! (or (is-eq result indicator-pass) 
                  (is-eq result indicator-fail) 
                  (is-eq result indicator-inconclusive)) err-invalid-input)
    (asserts! (is-eq (get status cycle) status-completed) err-invalid-status)
    
    (map-set biological-indicators
      { indicator-id: indicator-id }
      {
        cycle-id: cycle-id,
        test-type: test-type,
        lot-number: lot-number,
        test-date: block-height,
        incubation-start: incubation-start,
        incubation-end: incubation-end,
        result: result,
        tested-by: tx-sender,
        verified-by: none,
        notes: notes
      }
    )
    
    (var-set indicator-test-counter indicator-id)
    (ok indicator-id)
  )
)

;; Verify biological indicator result
(define-public (verify-indicator-result (indicator-id uint))
  (let
    (
      (indicator (unwrap! (map-get? biological-indicators { indicator-id: indicator-id }) err-not-found))
    )
    (asserts! (not (is-eq (get tested-by indicator) tx-sender)) err-unauthorized)
    
    (map-set biological-indicators
      { indicator-id: indicator-id }
      (merge indicator { verified-by: (some tx-sender) })
    )
    (ok true)
  )
)

;; Create instrument set
(define-public (create-instrument-set (set-name (string-ascii 100))
                                      (set-description (string-utf8 500))
                                      (item-count uint))
  (let
    (
      (set-id (+ (var-get instrument-set-counter) u1))
    )
    (asserts! (> (len set-name) u0) err-invalid-input)
    (asserts! (> item-count u0) err-invalid-input)
    
    (map-set instrument-sets
      { set-id: set-id }
      {
        set-name: set-name,
        set-description: set-description,
        item-count: item-count,
        created-by: tx-sender,
        created-at: block-height,
        current-cycle-id: none,
        last-sterilized: none,
        sterility-status: false
      }
    )
    
    (var-set instrument-set-counter set-id)
    (ok set-id)
  )
)

;; Assign instrument set to sterilization cycle
(define-public (assign-set-to-cycle (cycle-id uint) (set-id uint))
  (let
    (
      (cycle (unwrap! (map-get? sterilization-cycles { cycle-id: cycle-id }) err-not-found))
      (instrument-set (unwrap! (map-get? instrument-sets { set-id: set-id }) err-not-found))
    )
    (asserts! (is-eq (get operator cycle) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status cycle) status-in-progress) err-invalid-status)
    
    (map-set cycle-instrument-sets
      { cycle-id: cycle-id, set-id: set-id }
      { added-at: block-height, added-by: tx-sender }
    )
    
    (map-set instrument-sets
      { set-id: set-id }
      (merge instrument-set { current-cycle-id: (some cycle-id) })
    )
    (ok true)
  )
)

;; Mark instrument set as sterile
(define-public (mark-set-sterile (set-id uint) (cycle-id uint))
  (let
    (
      (instrument-set (unwrap! (map-get? instrument-sets { set-id: set-id }) err-not-found))
      (cycle (unwrap! (map-get? sterilization-cycles { cycle-id: cycle-id }) err-not-found))
    )
    (asserts! (is-eq (get status cycle) status-completed) err-invalid-status)
    (asserts! (is-some (map-get? cycle-instrument-sets { cycle-id: cycle-id, set-id: set-id })) err-not-found)
    
    (map-set instrument-sets
      { set-id: set-id }
      (merge instrument-set {
        last-sterilized: (some block-height),
        sterility-status: true,
        current-cycle-id: (some cycle-id)
      })
    )
    (ok true)
  )
)

;; Mark instrument set as used (no longer sterile)
(define-public (mark-set-used (set-id uint))
  (let
    (
      (instrument-set (unwrap! (map-get? instrument-sets { set-id: set-id }) err-not-found))
    )
    (map-set instrument-sets
      { set-id: set-id }
      (merge instrument-set { sterility-status: false })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get equipment details
(define-read-only (get-equipment (equipment-id uint))
  (map-get? sterilization-equipment { equipment-id: equipment-id })
)

;; Get sterilization cycle details
(define-read-only (get-cycle (cycle-id uint))
  (map-get? sterilization-cycles { cycle-id: cycle-id })
)

;; Get biological indicator details
(define-read-only (get-indicator (indicator-id uint))
  (map-get? biological-indicators { indicator-id: indicator-id })
)

;; Get instrument set details
(define-read-only (get-instrument-set (set-id uint))
  (map-get? instrument-sets { set-id: set-id })
)

;; Get operator details
(define-read-only (get-operator (operator principal))
  (map-get? operators { operator: operator })
)

;; Check if instrument set is in a cycle
(define-read-only (is-set-in-cycle (cycle-id uint) (set-id uint))
  (is-some (map-get? cycle-instrument-sets { cycle-id: cycle-id, set-id: set-id }))
)

;; Get current counters
(define-read-only (get-cycle-count)
  (ok (var-get cycle-counter))
)

(define-read-only (get-instrument-set-count)
  (ok (var-get instrument-set-counter))
)

(define-read-only (get-indicator-test-count)
  (ok (var-get indicator-test-counter))
)

(define-read-only (get-equipment-count)
  (ok (var-get equipment-counter))
)

;; Verify sterility status for surgical use
(define-read-only (verify-sterility-status (set-id uint))
  (match (map-get? instrument-sets { set-id: set-id })
    instrument-set (ok (get sterility-status instrument-set))
    err-not-found
  )
)

