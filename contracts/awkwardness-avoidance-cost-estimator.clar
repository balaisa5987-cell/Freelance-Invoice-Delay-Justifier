;; awkwardness-avoidance-cost-estimator
;; Calculates money lost to "I don't want to seem pushy" mentality

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-invalid-date (err u204))
(define-constant err-unauthorized (err u205))
(define-constant err-already-paid (err u206))
(define-constant err-invalid-rate (err u207))

;; Daily opportunity cost rate (basis points per day)
(define-constant default-daily-cost-rate u50) ;; 0.5% per day

;; Data Variables
(define-data-var total-invoices uint u0)
(define-data-var total-money-lost uint u0)
(define-data-var total-days-delayed uint u0)
(define-data-var average-delay-days uint u0)
(define-data-var global-cost-rate uint default-daily-cost-rate)

;; Data Maps
(define-map delayed-invoices
    { invoice-id: uint }
    {
        freelancer: principal,
        client-name: (string-ascii 100),
        invoice-amount: uint,
        due-date: uint,
        follow-up-date: uint,
        payment-date: uint,
        days-delayed: uint,
        money-lost: uint,
        awkwardness-level: (string-ascii 20),
        excuse-used: (string-ascii 200),
        is-paid: bool
    }
)

(define-map freelancer-avoidance-stats
    { freelancer: principal }
    {
        total-invoices: uint,
        total-delayed: uint,
        total-money-lost: uint,
        average-delay-days: uint,
        highest-single-loss: uint,
        total-awkward-moments: uint
    }
)

(define-map delay-reasons
    { invoice-id: uint, reason-id: uint }
    {
        reason: (string-ascii 200),
        added-date: uint,
        days-since-due: uint
    }
)

(define-map client-patterns
    { freelancer: principal, client-name: (string-ascii 100) }
    {
        total-invoices: uint,
        average-delay: uint,
        total-lost: uint,
        pushback-count: uint
    }
)

;; Private Functions

(define-private (calculate-days-between (start-date uint) (end-date uint))
    (if (> end-date start-date)
        (/ (- end-date start-date) u86400)
        u0
    )
)

(define-private (calculate-opportunity-cost (amount uint) (days uint) (rate uint))
    (let
        (
            (daily-rate (/ rate u10000))
            (total-rate (* days daily-rate))
        )
        (/ (* amount (* days rate)) u10000)
    )
)

(define-private (determine-awkwardness-level (days uint))
    (if (<= days u7)
        "minimal"
        (if (<= days u14)
            "mild"
            (if (<= days u30)
                "moderate"
                (if (<= days u60)
                    "severe"
                    "critical"
                )
            )
        )
    )
)

(define-private (calculate-compound-loss (principal-amount uint) (days uint))
    (let
        (
            (daily-rate (var-get global-cost-rate))
        )
        (if (is-eq days u0)
            u0
            (calculate-opportunity-cost principal-amount days daily-rate)
        )
    )
)

;; Public Functions

;; Register a new delayed invoice
(define-public (register-delayed-invoice 
    (invoice-id uint) 
    (client-name (string-ascii 100)) 
    (invoice-amount uint)
    (due-date uint))
    (begin
        (asserts! (> invoice-amount u0) err-invalid-amount)
        (asserts! (> due-date u0) err-invalid-date)
        (asserts! (is-none (map-get? delayed-invoices { invoice-id: invoice-id })) err-already-exists)
        
        (map-set delayed-invoices
            { invoice-id: invoice-id }
            {
                freelancer: tx-sender,
                client-name: client-name,
                invoice-amount: invoice-amount,
                due-date: due-date,
                follow-up-date: u0,
                payment-date: u0,
                days-delayed: u0,
                money-lost: u0,
                awkwardness-level: "minimal",
                excuse-used: "",
                is-paid: false
            }
        )
        
        (var-set total-invoices (+ (var-get total-invoices) u1))
        (ok invoice-id)
    )
)

;; Add a delay reason/excuse
(define-public (add-delay-reason
    (invoice-id uint)
    (reason-id uint)
    (reason (string-ascii 200))
    (current-date uint))
    (let
        (
            (invoice (unwrap! (map-get? delayed-invoices { invoice-id: invoice-id }) err-not-found))
            (days-overdue (calculate-days-between (get due-date invoice) current-date))
        )
        (asserts! (is-eq (get freelancer invoice) tx-sender) err-unauthorized)
        (asserts! (is-eq (get is-paid invoice) false) err-already-paid)
        
        (map-set delay-reasons
            { invoice-id: invoice-id, reason-id: reason-id }
            {
                reason: reason,
                added-date: current-date,
                days-since-due: days-overdue
            }
        )
        (ok true)
    )
)

;; Record when follow-up was finally sent
(define-public (record-follow-up (invoice-id uint) (follow-up-date uint) (excuse (string-ascii 200)))
    (let
        (
            (invoice (unwrap! (map-get? delayed-invoices { invoice-id: invoice-id }) err-not-found))
            (days-delayed (calculate-days-between (get due-date invoice) follow-up-date))
        )
        (asserts! (is-eq (get freelancer invoice) tx-sender) err-unauthorized)
        (asserts! (is-eq (get is-paid invoice) false) err-already-paid)
        (asserts! (> follow-up-date (get due-date invoice)) err-invalid-date)
        
        (map-set delayed-invoices
            { invoice-id: invoice-id }
            (merge invoice {
                follow-up-date: follow-up-date,
                days-delayed: days-delayed,
                excuse-used: excuse,
                awkwardness-level: (determine-awkwardness-level days-delayed)
            })
        )
        (ok true)
    )
)

;; Mark invoice as paid and calculate final cost
(define-public (mark-invoice-paid (invoice-id uint) (payment-date uint))
    (let
        (
            (invoice (unwrap! (map-get? delayed-invoices { invoice-id: invoice-id }) err-not-found))
            (invoice-days-delayed (calculate-days-between (get due-date invoice) payment-date))
            (money-lost (calculate-compound-loss (get invoice-amount invoice) invoice-days-delayed))
            (awkwardness (determine-awkwardness-level invoice-days-delayed))
        )
        (asserts! (is-eq (get freelancer invoice) tx-sender) err-unauthorized)
        (asserts! (is-eq (get is-paid invoice) false) err-already-paid)
        (asserts! (>= payment-date (get due-date invoice)) err-invalid-date)
        
        (map-set delayed-invoices
            { invoice-id: invoice-id }
            (merge invoice {
                payment-date: payment-date,
                days-delayed: invoice-days-delayed,
                money-lost: money-lost,
                awkwardness-level: awkwardness,
                is-paid: true
            })
        )
        
        (unwrap! (update-freelancer-avoidance-stats tx-sender invoice-days-delayed money-lost) err-not-found)
        (unwrap! (update-client-pattern tx-sender (get client-name invoice) invoice-days-delayed money-lost) err-not-found)
        
        (var-set total-money-lost (+ (var-get total-money-lost) money-lost))
        (var-set total-days-delayed (+ (var-get total-days-delayed) invoice-days-delayed))
        (ok money-lost)
    )
)

;; Update freelancer statistics
(define-private (update-freelancer-avoidance-stats 
    (freelancer principal) 
    (days-delayed uint) 
    (money-lost uint))
    (let
        (
            (current-stats (default-to
                {
                    total-invoices: u0,
                    total-delayed: u0,
                    total-money-lost: u0,
                    average-delay-days: u0,
                    highest-single-loss: u0,
                    total-awkward-moments: u0
                }
                (map-get? freelancer-avoidance-stats { freelancer: freelancer })
            ))
            (new-total-invoices (+ (get total-invoices current-stats) u1))
            (new-total-delayed (+ (get total-delayed current-stats) days-delayed))
            (new-avg-delay (/ new-total-delayed new-total-invoices))
        )
        (map-set freelancer-avoidance-stats
            { freelancer: freelancer }
            {
                total-invoices: new-total-invoices,
                total-delayed: new-total-delayed,
                total-money-lost: (+ (get total-money-lost current-stats) money-lost),
                average-delay-days: new-avg-delay,
                highest-single-loss: (if (> money-lost (get highest-single-loss current-stats)) 
                    money-lost 
                    (get highest-single-loss current-stats)),
                total-awkward-moments: (+ (get total-awkward-moments current-stats) u1)
            }
        )
        (ok true)
    )
)

;; Update client-specific patterns
(define-private (update-client-pattern
    (freelancer principal)
    (client-name (string-ascii 100))
    (days-delayed uint)
    (money-lost uint))
    (let
        (
            (current-pattern (default-to
                {
                    total-invoices: u0,
                    average-delay: u0,
                    total-lost: u0,
                    pushback-count: u0
                }
                (map-get? client-patterns { freelancer: freelancer, client-name: client-name })
            ))
            (new-total-invoices (+ (get total-invoices current-pattern) u1))
            (new-total-delayed (+ (* (get average-delay current-pattern) (get total-invoices current-pattern)) days-delayed))
            (new-avg-delay (/ new-total-delayed new-total-invoices))
        )
        (map-set client-patterns
            { freelancer: freelancer, client-name: client-name }
            {
                total-invoices: new-total-invoices,
                average-delay: new-avg-delay,
                total-lost: (+ (get total-lost current-pattern) money-lost),
                pushback-count: (get pushback-count current-pattern)
            }
        )
        (ok true)
    )
)

;; Update global cost rate (owner only)
(define-public (set-global-cost-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-rate u10000) err-invalid-rate)
        (var-set global-cost-rate new-rate)
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-delayed-invoice (invoice-id uint))
    (ok (map-get? delayed-invoices { invoice-id: invoice-id }))
)

(define-read-only (get-freelancer-avoidance-stats (freelancer principal))
    (ok (map-get? freelancer-avoidance-stats { freelancer: freelancer }))
)

(define-read-only (get-delay-reason (invoice-id uint) (reason-id uint))
    (ok (map-get? delay-reasons { invoice-id: invoice-id, reason-id: reason-id }))
)

(define-read-only (get-client-pattern (freelancer principal) (client-name (string-ascii 100)))
    (ok (map-get? client-patterns { freelancer: freelancer, client-name: client-name }))
)

(define-read-only (get-global-stats)
    (ok {
        total-invoices: (var-get total-invoices),
        total-money-lost: (var-get total-money-lost),
        total-days-delayed: (var-get total-days-delayed),
        average-delay-days: (var-get average-delay-days),
        global-cost-rate: (var-get global-cost-rate)
    })
)

(define-read-only (estimate-current-loss (invoice-amount uint) (days-delayed uint))
    (ok (calculate-compound-loss invoice-amount days-delayed))
)

(define-read-only (get-awkwardness-level (days uint))
    (ok (determine-awkwardness-level days))
)

(define-read-only (get-total-money-lost)
    (ok (var-get total-money-lost))
)

(define-read-only (get-global-cost-rate)
    (ok (var-get global-cost-rate))
)

