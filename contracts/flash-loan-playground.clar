(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_LOAN_NOT_REPAID (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_LOAN_ACTIVE (err u104))
(define-constant ERR_NO_ACTIVE_LOAN (err u105))
(define-constant ERR_INVALID_RECIPIENT (err u106))
(define-constant ERR_TRANSFER_FAILED (err u107))

(define-data-var contract-balance uint u0)
(define-data-var flash-loan-fee uint u50)
(define-data-var total-fees-collected uint u0)
(define-data-var total-loans-executed uint u0)
(define-data-var base-fee uint u25)
(define-data-var max-fee uint u200)
(define-data-var utilization-threshold uint u8000)
(define-data-var dynamic-fee-enabled bool true)
(define-data-var total-deposits uint u0)

(define-map active-loans
    principal
    {
        amount: uint,
        fee: uint,
        recipient: principal,
        repaid: bool,
    }
)

(define-map user-stats
    principal
    {
        loans-taken: uint,
        total-borrowed: uint,
        fees-paid: uint,
    }
)

(define-map loan-history
    uint
    {
        borrower: principal,
        amount: uint,
        fee: uint,
        block-height: uint,
        success: bool,
    }
)

(define-private (calculate-utilization-rate)
    (if (> (var-get total-deposits) u0)
        (/ (* (- (var-get total-deposits) (var-get contract-balance)) u10000)
            (var-get total-deposits)
        )
        u0
    )
)

(define-private (calculate-dynamic-fee)
    (if (var-get dynamic-fee-enabled)
        (let (
                (utilization (calculate-utilization-rate))
                (base (var-get base-fee))
                (max-rate (var-get max-fee))
                (threshold (var-get utilization-threshold))
            )
            (if (<= utilization threshold)
                base
                (let (
                        (excess-utilization (- utilization threshold))
                        (max-excess (- u10000 threshold))
                        (fee-multiplier (/ (* excess-utilization (- max-rate base)) max-excess))
                    )
                    (+ base fee-multiplier)
                )
            )
        )
        (var-get flash-loan-fee)
    )
)

(define-private (calculate-fee (amount uint))
    (/ (* amount (calculate-dynamic-fee)) u10000)
)

(define-private (update-user-stats
        (user principal)
        (amount uint)
        (fee uint)
    )
    (let ((current-stats (default-to {
            loans-taken: u0,
            total-borrowed: u0,
            fees-paid: u0,
        }
            (map-get? user-stats user)
        )))
        (map-set user-stats user {
            loans-taken: (+ (get loans-taken current-stats) u1),
            total-borrowed: (+ (get total-borrowed current-stats) amount),
            fees-paid: (+ (get fees-paid current-stats) fee),
        })
    )
)

(define-private (record-loan-history
        (borrower principal)
        (amount uint)
        (fee uint)
        (success bool)
    )
    (let ((loan-id (var-get total-loans-executed)))
        (map-set loan-history loan-id {
            borrower: borrower,
            amount: amount,
            fee: fee,
            block-height: stacks-block-height,
            success: success,
        })
        (var-set total-loans-executed (+ loan-id u1))
    )
)

(define-private (has-active-loan (user principal))
    (is-some (map-get? active-loans user))
)

(define-private (get-active-loan (user principal))
    (map-get? active-loans user)
)

(define-private (clear-active-loan (user principal))
    (map-delete active-loans user)
)

(define-private (validate-loan-amount (amount uint))
    (and (> amount u0) (<= amount (var-get contract-balance)))
)

(define-private (execute-loan-transfer
        (recipient principal)
        (amount uint)
    )
    (begin
        (var-set contract-balance (- (var-get contract-balance) amount))
        (as-contract (stx-transfer? amount tx-sender recipient))
    )
)

(define-private (process-repayment
        (user principal)
        (total-amount uint)
    )
    (let ((loan-data (unwrap-panic (get-active-loan user))))
        (begin
            (var-set contract-balance (+ (var-get contract-balance) total-amount))
            (var-set total-fees-collected
                (+ (var-get total-fees-collected) (get fee loan-data))
            )
            (update-user-stats user (get amount loan-data) (get fee loan-data))
            (record-loan-history user (get amount loan-data) (get fee loan-data)
                true
            )
            (clear-active-loan user)
        )
    )
)

(define-public (deposit-funds (amount uint))
    (begin
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set contract-balance (+ (var-get contract-balance) amount))
        (var-set total-deposits (+ (var-get total-deposits) amount))
        (ok amount)
    )
)

(define-public (withdraw-funds (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (var-get contract-balance)) ERR_INSUFFICIENT_BALANCE)
        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
        (var-set contract-balance (- (var-get contract-balance) amount))
        (var-set total-deposits (- (var-get total-deposits) amount))
        (ok amount)
    )
)

(define-public (set-flash-loan-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-fee u1000) ERR_INVALID_AMOUNT)
        (var-set flash-loan-fee new-fee)
        (ok new-fee)
    )
)

(define-public (configure-dynamic-fees
        (base-fee-rate uint)
        (max-fee-rate uint)
        (threshold uint)
        (enabled bool)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= base-fee-rate u1000) ERR_INVALID_AMOUNT)
        (asserts! (<= max-fee-rate u2000) ERR_INVALID_AMOUNT)
        (asserts! (<= threshold u10000) ERR_INVALID_AMOUNT)
        (asserts! (<= base-fee-rate max-fee-rate) ERR_INVALID_AMOUNT)
        (var-set base-fee base-fee-rate)
        (var-set max-fee max-fee-rate)
        (var-set utilization-threshold threshold)
        (var-set dynamic-fee-enabled enabled)
        (ok {
            base-fee: base-fee-rate,
            max-fee: max-fee-rate,
            threshold: threshold,
            enabled: enabled,
        })
    )
)

(define-public (request-flash-loan
        (amount uint)
        (recipient principal)
    )
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (validate-loan-amount amount) ERR_INVALID_AMOUNT)
            (asserts! (not (has-active-loan tx-sender)) ERR_LOAN_ACTIVE)
            (asserts! (not (is-eq recipient (as-contract tx-sender)))
                ERR_INVALID_RECIPIENT
            )

            (map-set active-loans tx-sender {
                amount: amount,
                fee: fee,
                recipient: recipient,
                repaid: false,
            })

            (try! (execute-loan-transfer recipient amount))
            (ok {
                amount: amount,
                fee: fee,
                recipient: recipient,
            })
        )
    )
)

(define-public (repay-flash-loan)
    (let (
            (loan-data (unwrap! (get-active-loan tx-sender) ERR_NO_ACTIVE_LOAN))
            (total-repayment (+ (get amount loan-data) (get fee loan-data)))
        )
        (begin
            (try! (stx-transfer? total-repayment tx-sender (as-contract tx-sender)))
            (process-repayment tx-sender total-repayment)
            (ok total-repayment)
        )
    )
)

(define-public (flash-loan-arbitrage (amount uint))
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (validate-loan-amount amount) ERR_INVALID_AMOUNT)
            (asserts! (not (has-active-loan tx-sender)) ERR_LOAN_ACTIVE)

            (map-set active-loans tx-sender {
                amount: amount,
                fee: fee,
                recipient: tx-sender,
                repaid: false,
            })

            (try! (execute-loan-transfer tx-sender amount))

            (let ((simulated-profit (/ amount u10)))
                (try! (repay-flash-loan))
                (ok simulated-profit)
            )
        )
    )
)

(define-public (flash-loan-liquidation (amount uint))
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (validate-loan-amount amount) ERR_INVALID_AMOUNT)
            (asserts! (not (has-active-loan tx-sender)) ERR_LOAN_ACTIVE)

            (map-set active-loans tx-sender {
                amount: amount,
                fee: fee,
                recipient: tx-sender,
                repaid: false,
            })

            (try! (execute-loan-transfer tx-sender amount))

            (let ((simulated-reward (/ amount u20)))
                (try! (repay-flash-loan))
                (ok simulated-reward)
            )
        )
    )
)

(define-public (simulate-flash-loan (amount uint))
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (validate-loan-amount amount) ERR_INVALID_AMOUNT)
            (ok {
                loan-amount: amount,
                fee: fee,
                total-repayment: (+ amount fee),
                available-liquidity: (var-get contract-balance),
            })
        )
    )
)

(define-public (emergency-repay (user principal))
    (let ((loan-data (unwrap! (get-active-loan user) ERR_NO_ACTIVE_LOAN)))
        (begin
            (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
            (record-loan-history user (get amount loan-data) (get fee loan-data)
                false
            )
            (clear-active-loan user)
            (ok true)
        )
    )
)

(define-read-only (get-contract-balance)
    (var-get contract-balance)
)

(define-read-only (get-flash-loan-fee)
    (var-get flash-loan-fee)
)

(define-read-only (get-total-fees-collected)
    (var-get total-fees-collected)
)

(define-read-only (get-total-loans-executed)
    (var-get total-loans-executed)
)

(define-read-only (get-user-loan-stats (user principal))
    (map-get? user-stats user)
)

(define-read-only (get-loan-history (loan-id uint))
    (map-get? loan-history loan-id)
)

(define-read-only (get-active-loan-info (user principal))
    (map-get? active-loans user)
)

(define-read-only (calculate-loan-cost (amount uint))
    (let ((fee (calculate-fee amount)))
        {
            amount: amount,
            fee: fee,
            total-cost: (+ amount fee),
        }
    )
)

(define-read-only (get-max-loan-amount)
    (var-get contract-balance)
)

(define-read-only (is-loan-available (amount uint))
    (and (> amount u0) (<= amount (var-get contract-balance)))
)

(define-read-only (get-current-utilization-rate)
    (calculate-utilization-rate)
)

(define-read-only (get-current-dynamic-fee)
    (calculate-dynamic-fee)
)

(define-read-only (get-dynamic-fee-config)
    {
        base-fee: (var-get base-fee),
        max-fee: (var-get max-fee),
        threshold: (var-get utilization-threshold),
        enabled: (var-get dynamic-fee-enabled),
        total-deposits: (var-get total-deposits),
    }
)

(define-read-only (get-contract-stats)
    {
        total-balance: (var-get contract-balance),
        current-fee: (var-get flash-loan-fee),
        dynamic-fee: (calculate-dynamic-fee),
        utilization-rate: (calculate-utilization-rate),
        total-fees-collected: (var-get total-fees-collected),
        total-loans-executed: (var-get total-loans-executed),
        total-deposits: (var-get total-deposits),
    }
)
