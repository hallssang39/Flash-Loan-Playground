(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_LOAN_NOT_REPAID (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_LOAN_ACTIVE (err u104))
(define-constant ERR_NO_ACTIVE_LOAN (err u105))
(define-constant ERR_INVALID_RECIPIENT (err u106))
(define-constant ERR_TRANSFER_FAILED (err u107))
(define-constant ERR_CREDIT_LIMIT_EXCEEDED (err u108))
(define-constant ERR_INSUFFICIENT_CREDIT_SCORE (err u109))
(define-constant ERR_INVALID_REFERRER (err u110))
(define-constant ERR_SELF_REFERRAL (err u111))
(define-constant ERR_ALREADY_REGISTERED (err u112))
(define-constant ERR_PAUSED (err u113))

 

(define-data-var contract-balance uint u0)
(define-data-var flash-loan-fee uint u50)
(define-data-var total-fees-collected uint u0)
(define-data-var total-loans-executed uint u0)
(define-data-var base-fee uint u25)
(define-data-var max-fee uint u200)
(define-data-var utilization-threshold uint u8000)
(define-data-var dynamic-fee-enabled bool true)
(define-data-var total-deposits uint u0)
(define-data-var credit-system-enabled bool true)
(define-data-var min-credit-score uint u300)
(define-data-var max-credit-discount uint u2000)
(define-data-var referral-system-enabled bool true)
(define-data-var referral-commission-rate uint u1000)
(define-data-var total-referral-rewards uint u0)
(define-data-var paused bool false)
 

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

(define-map credit-scores
    principal
    {
        score: uint,
        total-loans: uint,
        successful-loans: uint,
        total-volume: uint,
        last-updated: uint,
        credit-limit: uint,
    }
)

(define-map referral-data
    principal
    {
        referrer: (optional principal),
        referral-count: uint,
        total-rewards-earned: uint,
        total-fees-generated: uint,
        registration-block: uint,
    }
)

(define-map referrer-rewards
    principal
    uint
)

(define-map recipient-whitelist
    principal
    bool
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

(define-private (get-credit-score (user principal))
    (get score
        (default-to {
            score: u500,
            total-loans: u0,
            successful-loans: u0,
            total-volume: u0,
            last-updated: u0,
            credit-limit: u100000,
        }
            (map-get? credit-scores user)
        ))
)

(define-private (calculate-credit-score
        (total-loans uint)
        (successful-loans uint)
        (total-volume uint)
    )
    (if (is-eq total-loans u0)
        u500
        (let (
                (success-rate (/ (* successful-loans u10000) total-loans))
                (volume-raw (/ total-volume u1000000))
                (volume-bonus (if (<= volume-raw u200)
                    volume-raw
                    u200
                ))
                (frequency-raw (* total-loans u5))
                (frequency-bonus (if (<= frequency-raw u100)
                    frequency-raw
                    u100
                ))
            )
            (+ u300 (/ success-rate u20) volume-bonus frequency-bonus)
        )
    )
)

(define-private (get-credit-limit (user principal))
    (if (var-get credit-system-enabled)
        (let ((credit-data (default-to {
                score: u500,
                total-loans: u0,
                successful-loans: u0,
                total-volume: u0,
                last-updated: u0,
                credit-limit: u100000,
            }
                (map-get? credit-scores user)
            )))
            (get credit-limit credit-data)
        )
        (var-get contract-balance)
    )
)

(define-private (calculate-credit-discount (user principal))
    (if (var-get credit-system-enabled)
        (let ((score (get-credit-score user)))
            (if (>= score u700)
                (let (
                        (discount-raw (/ (* (- score u700) u5) u1))
                        (max-discount (var-get max-credit-discount))
                    )
                    (if (<= discount-raw max-discount)
                        discount-raw
                        max-discount
                    )
                )
                u0
            )
        )
        u0
    )
)

(define-private (get-referrer (user principal))
    (get referrer
        (default-to {
            referrer: none,
            referral-count: u0,
            total-rewards-earned: u0,
            total-fees-generated: u0,
            registration-block: u0,
        }
            (map-get? referral-data user)
        ))
)

(define-private (process-referral-reward
        (user principal)
        (fee-amount uint)
    )
    (if (var-get referral-system-enabled)
        (match (get-referrer user)
            referrer-address (let (
                    (commission (/ (* fee-amount (var-get referral-commission-rate)) u10000))
                    (current-rewards (default-to u0 (map-get? referrer-rewards referrer-address)))
                    (referrer-data-current (default-to {
                        referrer: none,
                        referral-count: u0,
                        total-rewards-earned: u0,
                        total-fees-generated: u0,
                        registration-block: u0,
                    }
                        (map-get? referral-data referrer-address)
                    ))
                    (user-data-current (default-to {
                        referrer: none,
                        referral-count: u0,
                        total-rewards-earned: u0,
                        total-fees-generated: u0,
                        registration-block: u0,
                    }
                        (map-get? referral-data user)
                    ))
                )
                (map-set referrer-rewards referrer-address
                    (+ current-rewards commission)
                )
                (map-set referral-data referrer-address {
                    referrer: (get referrer referrer-data-current),
                    referral-count: (get referral-count referrer-data-current),
                    total-rewards-earned: (+ (get total-rewards-earned referrer-data-current)
                        commission
                    ),
                    total-fees-generated: (get total-fees-generated referrer-data-current),
                    registration-block: (get registration-block referrer-data-current),
                })
                (map-set referral-data user {
                    referrer: (get referrer user-data-current),
                    referral-count: (get referral-count user-data-current),
                    total-rewards-earned: (get total-rewards-earned user-data-current),
                    total-fees-generated: (+ (get total-fees-generated user-data-current) fee-amount),
                    registration-block: (get registration-block user-data-current),
                })
                (var-set total-referral-rewards
                    (+ (var-get total-referral-rewards) commission)
                )
            )
            true
        )
        true
    )
)

(define-private (calculate-fee (amount uint))
    (let (
            (base-fee-amount (* amount (calculate-dynamic-fee)))
            (discount (calculate-credit-discount tx-sender))
        )
        (/ (- base-fee-amount (/ (* base-fee-amount discount) u10000)) u10000)
    )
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

(define-private (update-credit-score
        (user principal)
        (amount uint)
        (success bool)
    )
    (let (
            (current-credit (default-to {
                score: u500,
                total-loans: u0,
                successful-loans: u0,
                total-volume: u0,
                last-updated: u0,
                credit-limit: u100000,
            }
                (map-get? credit-scores user)
            ))
            (new-total-loans (+ (get total-loans current-credit) u1))
            (new-successful (if success
                (+ (get successful-loans current-credit) u1)
                (get successful-loans current-credit)
            ))
            (new-volume (+ (get total-volume current-credit) amount))
        )
        (let (
                (new-score (calculate-credit-score new-total-loans new-successful new-volume))
                (limit-raw (* new-score u1000))
                (limit-capped (if (<= limit-raw u1000000)
                    limit-raw
                    u1000000
                ))
                (new-limit (if (>= limit-capped u50000)
                    limit-capped
                    u50000
                ))
            )
            (map-set credit-scores user {
                score: new-score,
                total-loans: new-total-loans,
                successful-loans: new-successful,
                total-volume: new-volume,
                last-updated: stacks-block-height,
                credit-limit: new-limit,
            })
        )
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
        (update-credit-score borrower amount success)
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

(define-public (configure-credit-system
        (enabled bool)
        (min-score uint)
        (max-discount uint)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= min-score u1000) ERR_INVALID_AMOUNT)
        (asserts! (<= max-discount u5000) ERR_INVALID_AMOUNT)
        (var-set credit-system-enabled enabled)
        (var-set min-credit-score min-score)
        (var-set max-credit-discount max-discount)
        (ok {
            enabled: enabled,
            min-score: min-score,
            max-discount: max-discount,
        })
    )
)

(define-public (register-with-referrer (referrer-address principal))
    (begin
        (asserts! (is-none (map-get? referral-data tx-sender))
            ERR_ALREADY_REGISTERED
        )
        (asserts! (not (is-eq tx-sender referrer-address)) ERR_SELF_REFERRAL)
        (let ((referrer-data-current (default-to {
                referrer: none,
                referral-count: u0,
                total-rewards-earned: u0,
                total-fees-generated: u0,
                registration-block: u0,
            }
                (map-get? referral-data referrer-address)
            )))
            (map-set referral-data tx-sender {
                referrer: (some referrer-address),
                referral-count: u0,
                total-rewards-earned: u0,
                total-fees-generated: u0,
                registration-block: stacks-block-height,
            })
            (map-set referral-data referrer-address {
                referrer: (get referrer referrer-data-current),
                referral-count: (+ (get referral-count referrer-data-current) u1),
                total-rewards-earned: (get total-rewards-earned referrer-data-current),
                total-fees-generated: (get total-fees-generated referrer-data-current),
                registration-block: (get registration-block referrer-data-current),
            })
            (ok true)
        )
    )
)

(define-public (claim-referral-rewards)
    (let ((rewards (default-to u0 (map-get? referrer-rewards tx-sender))))
        (begin
            (asserts! (> rewards u0) ERR_INVALID_AMOUNT)
            (try! (as-contract (stx-transfer? rewards tx-sender tx-sender)))
            (map-set referrer-rewards tx-sender u0)
            (ok rewards)
        )
    )
)

(define-public (configure-referral-system
        (enabled bool)
        (commission-rate uint)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= commission-rate u3000) ERR_INVALID_AMOUNT)
        (var-set referral-system-enabled enabled)
        (var-set referral-commission-rate commission-rate)
        (ok {
            enabled: enabled,
            commission-rate: commission-rate,
        })
    )
)

(define-public (configure-recipient-whitelist
        (recipient principal)
        (allowed bool)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (if allowed
            (map-set recipient-whitelist recipient true)
            (map-delete recipient-whitelist recipient)
        )
        (ok allowed)
    )
)

(define-public (set-paused (flag bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set paused flag)
        (ok flag)
    )
)

(define-public (request-flash-loan
        (amount uint)
        (recipient principal)
    )
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (not (var-get paused)) ERR_PAUSED)
            (asserts! (validate-loan-amount amount) ERR_INVALID_AMOUNT)
            (asserts! (not (has-active-loan tx-sender)) ERR_LOAN_ACTIVE)
            (asserts! (not (is-eq recipient (as-contract tx-sender)))
                ERR_INVALID_RECIPIENT
            )
            (asserts!
                (or (is-eq recipient tx-sender)
                    (default-to false (map-get? recipient-whitelist recipient))
                )
                ERR_INVALID_RECIPIENT
            )
            (asserts! (<= amount (get-credit-limit tx-sender))
                ERR_CREDIT_LIMIT_EXCEEDED
            )
            (asserts!
                (>= (get-credit-score tx-sender) (var-get min-credit-score))
                ERR_INSUFFICIENT_CREDIT_SCORE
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
            (process-referral-reward tx-sender (get fee loan-data))
            (process-repayment tx-sender total-repayment)
            (ok total-repayment)
        )
    )
)

(define-public (flash-loan-arbitrage (amount uint))
    (let ((fee (calculate-fee amount)))
        (begin
            (asserts! (not (var-get paused)) ERR_PAUSED)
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
            (asserts! (not (var-get paused)) ERR_PAUSED)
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

(define-read-only (is-recipient-whitelisted (recipient principal))
    (default-to false (map-get? recipient-whitelist recipient))
)

(define-read-only (get-current-utilization-rate)
    (calculate-utilization-rate)
)

(define-read-only (get-current-dynamic-fee)
    (calculate-dynamic-fee)
)

(define-read-only (get-user-credit-score (user principal))
    (get-credit-score user)
)

(define-read-only (get-user-credit-data (user principal))
    (map-get? credit-scores user)
)

(define-read-only (get-user-credit-limit (user principal))
    (get-credit-limit user)
)

(define-read-only (get-user-credit-discount (user principal))
    (calculate-credit-discount user)
)

(define-read-only (get-user-referral-data (user principal))
    (map-get? referral-data user)
)

(define-read-only (get-user-pending-rewards (user principal))
    (default-to u0 (map-get? referrer-rewards user))
)

(define-read-only (get-user-referrer (user principal))
    (get-referrer user)
)

(define-read-only (get-referral-system-config)
    {
        enabled: (var-get referral-system-enabled),
        commission-rate: (var-get referral-commission-rate),
        total-rewards: (var-get total-referral-rewards),
    }
)

(define-read-only (get-credit-system-config)
    {
        enabled: (var-get credit-system-enabled),
        min-score: (var-get min-credit-score),
        max-discount: (var-get max-credit-discount),
    }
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
        credit-system-enabled: (var-get credit-system-enabled),
        min-credit-score: (var-get min-credit-score),
        referral-system-enabled: (var-get referral-system-enabled),
        total-referral-rewards: (var-get total-referral-rewards),
        paused: (var-get paused),
    }
)

(define-read-only (is-paused)
    (var-get paused)
)
