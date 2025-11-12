;; template-perfection-paralysis
;; Measures time spent on invoice design versus sending it

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-time (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-already-sent (err u106))

;; Data Variables
(define-data-var total-invoices-tracked uint u0)
(define-data-var total-design-time uint u0)
(define-data-var total-actual-send-time uint u0)
(define-data-var efficiency-threshold uint u80)

;; Data Maps
(define-map invoices
    { invoice-id: uint }
    {
        freelancer: principal,
        client-name: (string-ascii 100),
        invoice-amount: uint,
        design-start-time: uint,
        design-end-time: uint,
        actual-send-time: uint,
        total-design-hours: uint,
        is-sent: bool,
        efficiency-score: uint,
        procrastination-level: (string-ascii 20)
    }
)

(define-map freelancer-stats
    { freelancer: principal }
    {
        total-invoices: uint,
        total-design-time: uint,
        total-send-delay: uint,
        average-efficiency: uint,
        worst-procrastination: uint,
        best-efficiency: uint
    }
)

(define-map design-sessions
    { invoice-id: uint, session-id: uint }
    {
        start-time: uint,
        end-time: uint,
        modifications-made: uint,
        reason: (string-ascii 200)
    }
)

;; Private Functions
(define-private (calculate-efficiency (design-time uint) (total-time uint))
    (if (is-eq total-time u0)
        u0
        (/ (* design-time u100) total-time)
    )
)

(define-private (determine-procrastination-level (efficiency uint))
    (if (<= efficiency u20)
        "critical"
        (if (<= efficiency u40)
            "severe"
            (if (<= efficiency u60)
                "moderate"
                (if (<= efficiency u80)
                    "mild"
                    "minimal"
                )
            )
        )
    )
)

(define-private (calculate-hours-between (start uint) (end uint))
    (if (> end start)
        (/ (- end start) u3600)
        u0
    )
)

;; Public Functions

;; Create a new invoice tracking entry
(define-public (create-invoice (invoice-id uint) (client-name (string-ascii 100)) (invoice-amount uint))
    (begin
        (asserts! (> invoice-amount u0) err-invalid-amount)
        (asserts! (is-none (map-get? invoices { invoice-id: invoice-id })) err-already-exists)
        
        (map-set invoices
            { invoice-id: invoice-id }
            {
                freelancer: tx-sender,
                client-name: client-name,
                invoice-amount: invoice-amount,
                design-start-time: u0,
                design-end-time: u0,
                actual-send-time: u0,
                total-design-hours: u0,
                is-sent: false,
                efficiency-score: u0,
                procrastination-level: "unknown"
            }
        )
        
        (var-set total-invoices-tracked (+ (var-get total-invoices-tracked) u1))
        (ok invoice-id)
    )
)

;; Add a design session
(define-public (add-design-session 
    (invoice-id uint) 
    (session-id uint) 
    (start-time uint) 
    (end-time uint) 
    (modifications uint) 
    (reason (string-ascii 200)))
    (let
        (
            (invoice (unwrap! (map-get? invoices { invoice-id: invoice-id }) err-not-found))
        )
        (asserts! (is-eq (get freelancer invoice) tx-sender) err-unauthorized)
        (asserts! (> end-time start-time) err-invalid-time)
        (asserts! (is-eq (get is-sent invoice) false) err-already-sent)
        
        (map-set design-sessions
            { invoice-id: invoice-id, session-id: session-id }
            {
                start-time: start-time,
                end-time: end-time,
                modifications-made: modifications,
                reason: reason
            }
        )
        (ok true)
    )
)

;; Mark invoice as sent and calculate metrics
(define-public (mark-invoice-sent (invoice-id uint) (send-time uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices { invoice-id: invoice-id }) err-not-found))
            (design-hours (calculate-hours-between (get design-start-time invoice) send-time))
            (total-time (- send-time (get design-start-time invoice)))
            (efficiency (calculate-efficiency design-hours total-time))
            (proc-level (determine-procrastination-level efficiency))
        )
        (asserts! (is-eq (get freelancer invoice) tx-sender) err-unauthorized)
        (asserts! (is-eq (get is-sent invoice) false) err-already-sent)
        (asserts! (> send-time (get design-start-time invoice)) err-invalid-time)
        
        (map-set invoices
            { invoice-id: invoice-id }
            (merge invoice {
                design-end-time: send-time,
                actual-send-time: send-time,
                total-design-hours: design-hours,
                is-sent: true,
                efficiency-score: efficiency,
                procrastination-level: proc-level
            })
        )
        
        (unwrap! (update-freelancer-stats tx-sender design-hours efficiency) err-not-found)
        (var-set total-design-time (+ (var-get total-design-time) design-hours))
        (ok true)
    )
)

;; Update freelancer statistics
(define-private (update-freelancer-stats (freelancer principal) (design-time uint) (efficiency uint))
    (let
        (
            (current-stats (default-to
                {
                    total-invoices: u0,
                    total-design-time: u0,
                    total-send-delay: u0,
                    average-efficiency: u0,
                    worst-procrastination: u100,
                    best-efficiency: u0
                }
                (map-get? freelancer-stats { freelancer: freelancer })
            ))
            (new-total-invoices (+ (get total-invoices current-stats) u1))
            (new-total-design (+ (get total-design-time current-stats) design-time))
            (new-avg-efficiency (/ (+ (* (get average-efficiency current-stats) (get total-invoices current-stats)) efficiency) new-total-invoices))
        )
        (map-set freelancer-stats
            { freelancer: freelancer }
            {
                total-invoices: new-total-invoices,
                total-design-time: new-total-design,
                total-send-delay: (get total-send-delay current-stats),
                average-efficiency: new-avg-efficiency,
                worst-procrastination: (if (< efficiency (get worst-procrastination current-stats)) efficiency (get worst-procrastination current-stats)),
                best-efficiency: (if (> efficiency (get best-efficiency current-stats)) efficiency (get best-efficiency current-stats))
            }
        )
        (ok true)
    )
)

;; Update efficiency threshold (owner only)
(define-public (set-efficiency-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-threshold u100) err-invalid-amount)
        (var-set efficiency-threshold new-threshold)
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-invoice (invoice-id uint))
    (ok (map-get? invoices { invoice-id: invoice-id }))
)

(define-read-only (get-freelancer-stats (freelancer principal))
    (ok (map-get? freelancer-stats { freelancer: freelancer }))
)

(define-read-only (get-design-session (invoice-id uint) (session-id uint))
    (ok (map-get? design-sessions { invoice-id: invoice-id, session-id: session-id }))
)

(define-read-only (get-total-invoices)
    (ok (var-get total-invoices-tracked))
)

(define-read-only (get-total-design-time)
    (ok (var-get total-design-time))
)

(define-read-only (get-efficiency-threshold)
    (ok (var-get efficiency-threshold))
)

(define-read-only (is-invoice-efficient (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices { invoice-id: invoice-id }) err-not-found))
        )
        (ok (>= (get efficiency-score invoice) (var-get efficiency-threshold)))
    )
)

(define-read-only (get-contract-stats)
    (ok {
        total-invoices: (var-get total-invoices-tracked),
        total-design-time: (var-get total-design-time),
        total-send-time: (var-get total-actual-send-time),
        efficiency-threshold: (var-get efficiency-threshold)
    })
)

;; title: template-perfection-paralysis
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

