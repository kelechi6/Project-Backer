;; Decentralized Crowdfunding Platform
;; A trustless crowdfunding system enabling campaign creation, contributions, automated fund distribution, and refund mechanisms on the Stacks blockchain

(define-constant contract-owner tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-CAMPAIGN-ENDED (err u105))
(define-constant ERR-CAMPAIGN-NOT-ENDED (err u106))
(define-constant ERR-GOAL-NOT-MET (err u107))
(define-constant ERR-GOAL-ALREADY-MET (err u108))
(define-constant ERR-ALREADY-WITHDRAWN (err u109))
(define-constant ERR-NO-CONTRIBUTIONS (err u110))
(define-constant ERR-REFUND-NOT-AVAILABLE (err u111))
(define-constant ERR-INVALID-DEADLINE (err u112))
(define-constant ERR-CAMPAIGN-ACTIVE (err u113))
(define-constant ERR-TRANSFER-FAILED (err u114))
(define-constant default-platform-fee-basis-points u250)
(define-constant one-day-in-blocks u144)
(define-constant one-year-in-blocks u52560)
(define-constant fee-denominator u10000)
(define-constant maximum-platform-fee-basis-points u1000)

(define-data-var next-campaign-id uint u0)
(define-data-var platform-fee-basis-points uint default-platform-fee-basis-points)
(define-data-var minimum-duration-blocks uint one-day-in-blocks)
(define-data-var maximum-duration-blocks uint one-year-in-blocks)

(define-map campaign-registry uint {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    funding-goal: uint,
    deadline-block: uint,
    funds-raised: uint,
    funds-withdrawn: bool,
    is-active: bool,
    creation-block: uint
})

(define-map contribution-ledger {campaign-id: uint, contributor: principal} uint)
(define-map campaigns-by-contributor principal (list 100 uint))
(define-map contributors-by-campaign uint (list 500 principal))
(define-map lifetime-contributions-by-user principal uint)

(define-read-only (get-campaign-details (campaign-id uint))
    (map-get? campaign-registry campaign-id)
)

(define-read-only (get-contributor-amount (campaign-id uint) (contributor principal))
    (default-to u0 (map-get? contribution-ledger {campaign-id: campaign-id, contributor: contributor}))
)

(define-read-only (get-user-lifetime-contributions (user principal))
    (default-to u0 (map-get? lifetime-contributions-by-user user))
)

(define-read-only (get-campaigns-contributed-by-user (user principal))
    (default-to (list) (map-get? campaigns-by-contributor user))
)

(define-read-only (get-contributors-for-campaign (campaign-id uint))
    (default-to (list) (map-get? contributors-by-campaign campaign-id))
)

(define-read-only (check-if-goal-reached (campaign-id uint))
    (match (map-get? campaign-registry campaign-id)
        campaign-data (>= (get funds-raised campaign-data) (get funding-goal campaign-data))
        false
    )
)

(define-read-only (check-if-deadline-passed (campaign-id uint))
    (match (map-get? campaign-registry campaign-id)
        campaign-data (>= burn-block-height (get deadline-block campaign-data))
        false
    )
)

(define-read-only (check-refund-eligibility (campaign-id uint))
    (and 
        (check-if-deadline-passed campaign-id)
        (not (check-if-goal-reached campaign-id))
    )
)

(define-read-only (get-next-campaign-id)
    (var-get next-campaign-id)
)

(define-read-only (get-current-platform-fee-rate)
    (var-get platform-fee-basis-points)
)

(define-read-only (compute-platform-fee (total-amount uint))
    (/ (* total-amount (var-get platform-fee-basis-points)) fee-denominator)
)

(define-read-only (get-comprehensive-campaign-status (campaign-id uint))
    (match (map-get? campaign-registry campaign-id)
        campaign-data (some (let 
            (
                (deadline-reached (check-if-deadline-passed campaign-id))
                (goal-achieved (check-if-goal-reached campaign-id))
            )
            {
                is-active: (get is-active campaign-data),
                deadline-reached: deadline-reached,
                goal-achieved: goal-achieved,
                campaign-succeeded: (and deadline-reached goal-achieved),
                refunds-available: (and deadline-reached (not goal-achieved))
            }
        ))
        none
    )
)

(define-private (register-contributor-for-campaign (campaign-id uint) (new-contributor principal))
    (let 
        (
            (existing-contributors (get-contributors-for-campaign campaign-id))
            (already-registered (is-some (index-of existing-contributors new-contributor)))
        )
        (if (not already-registered)
            (match (as-max-len? (append existing-contributors new-contributor) u500)
                updated-contributors-list (begin
                    (map-set contributors-by-campaign campaign-id updated-contributors-list)
                    (ok true)
                )
                ERR-NOT-FOUND
            )
            (ok true)
        )
    )
)

(define-private (register-campaign-for-user (user principal) (campaign-id uint))
    (let 
        (
            (user-campaigns (get-campaigns-contributed-by-user user))
            (already-registered (is-some (index-of user-campaigns campaign-id)))
        )
        (if (not already-registered)
            (match (as-max-len? (append user-campaigns campaign-id) u100)
                updated-campaigns-list (begin
                    (map-set campaigns-by-contributor user updated-campaigns-list)
                    (ok true)
                )
                ERR-NOT-FOUND
            )
            (ok true)
        )
    )
)

(define-public (launch-campaign 
    (campaign-title (string-ascii 100))
    (campaign-description (string-ascii 500))
    (funding-target uint)
    (duration-in-blocks uint)
)
    (let 
        (
            (new-campaign-id (+ (var-get next-campaign-id) u1))
            (campaign-deadline (+ burn-block-height duration-in-blocks))
            (launch-block burn-block-height)
        )
        (asserts! (> funding-target u0) ERR-INVALID-AMOUNT)
        (asserts! (>= duration-in-blocks (var-get minimum-duration-blocks)) ERR-INVALID-DEADLINE)
        (asserts! (<= duration-in-blocks (var-get maximum-duration-blocks)) ERR-INVALID-DEADLINE)
        (asserts! (> (len campaign-title) u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len campaign-description) u0) ERR-INVALID-AMOUNT)
        (map-set campaign-registry new-campaign-id {
            creator: tx-sender,
            title: campaign-title,
            description: campaign-description,
            funding-goal: funding-target,
            deadline-block: campaign-deadline,
            funds-raised: u0,
            funds-withdrawn: false,
            is-active: true,
            creation-block: launch-block
        })
        (var-set next-campaign-id new-campaign-id)
        (print {
            event: "campaign-launched",
            campaign-id: new-campaign-id,
            creator: tx-sender,
            funding-goal: funding-target,
            deadline-block: campaign-deadline
        })
        (ok new-campaign-id)
    )
)

(define-public (fund-campaign (campaign-id uint) (contribution-amount uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-id) ERR-NOT-FOUND))
            (previous-contribution (get-contributor-amount campaign-id tx-sender))
            (updated-contribution (+ previous-contribution contribution-amount))
            (updated-total-raised (+ (get funds-raised campaign-data) contribution-amount))
            (user-lifetime-total (get-user-lifetime-contributions tx-sender))
        )
        (asserts! (> contribution-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (get is-active campaign-data) ERR-CAMPAIGN-ENDED)
        (asserts! (< burn-block-height (get deadline-block campaign-data)) ERR-CAMPAIGN-ENDED)
        (try! (stx-transfer? contribution-amount tx-sender (as-contract tx-sender)))
        (map-set contribution-ledger 
            {campaign-id: campaign-id, contributor: tx-sender} 
            updated-contribution)
        (map-set campaign-registry campaign-id 
            (merge campaign-data {funds-raised: updated-total-raised}))
        (map-set lifetime-contributions-by-user tx-sender (+ user-lifetime-total contribution-amount))
        (try! (register-contributor-for-campaign campaign-id tx-sender))
        (try! (register-campaign-for-user tx-sender campaign-id))
        (print {
            event: "contribution-recorded",
            campaign-id: campaign-id,
            contributor: tx-sender,
            amount: contribution-amount,
            total-raised: updated-total-raised
        })
        (ok updated-contribution)
    )
)

(define-public (claim-campaign-funds (campaign-id uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-id) ERR-NOT-FOUND))
            (total-funds (get funds-raised campaign-data))
            (fee-amount (compute-platform-fee total-funds))
            (creator-payout (- total-funds fee-amount))
        )
        (asserts! (is-eq tx-sender (get creator campaign-data)) ERR-UNAUTHORIZED)
        (asserts! (not (get funds-withdrawn campaign-data)) ERR-ALREADY-WITHDRAWN)
        (asserts! (check-if-deadline-passed campaign-id) ERR-CAMPAIGN-NOT-ENDED)
        (asserts! (check-if-goal-reached campaign-id) ERR-GOAL-NOT-MET)
        (asserts! (> total-funds u0) ERR-NO-CONTRIBUTIONS)
        (map-set campaign-registry campaign-id 
            (merge campaign-data {funds-withdrawn: true, is-active: false}))
        (try! (as-contract (stx-transfer? creator-payout tx-sender (get creator campaign-data))))
        (if (> fee-amount u0)
            (try! (as-contract (stx-transfer? fee-amount tx-sender contract-owner)))
            true
        )
        (print {
            event: "funds-claimed",
            campaign-id: campaign-id,
            creator: (get creator campaign-data),
            payout-amount: creator-payout,
            fee-collected: fee-amount
        })
        (ok creator-payout)
    )
)

(define-public (claim-refund (campaign-id uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-id) ERR-NOT-FOUND))
            (refund-amount (get-contributor-amount campaign-id tx-sender))
            (user-lifetime-total (get-user-lifetime-contributions tx-sender))
        )
        (asserts! (> refund-amount u0) ERR-NO-CONTRIBUTIONS)
        (asserts! (check-refund-eligibility campaign-id) ERR-REFUND-NOT-AVAILABLE)
        (map-delete contribution-ledger {campaign-id: campaign-id, contributor: tx-sender})
        (map-set lifetime-contributions-by-user tx-sender (- user-lifetime-total refund-amount))
        (try! (as-contract (stx-transfer? refund-amount tx-sender tx-sender)))
        (print {
            event: "refund-issued",
            campaign-id: campaign-id,
            contributor: tx-sender,
            refund-amount: refund-amount
        })
        (ok refund-amount)
    )
)

(define-public (terminate-campaign (campaign-id uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-id) ERR-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get creator campaign-data)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get funds-raised campaign-data) u0) ERR-CAMPAIGN-ACTIVE)
        (asserts! (get is-active campaign-data) ERR-CAMPAIGN-ENDED)
        (map-set campaign-registry campaign-id 
            (merge campaign-data {is-active: false}))
        (print {
            event: "campaign-terminated",
            campaign-id: campaign-id,
            creator: tx-sender
        })
        (ok true)
    )
)

(define-public (update-platform-fee-rate (new-fee-basis-points uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (<= new-fee-basis-points maximum-platform-fee-basis-points) ERR-INVALID-AMOUNT)
        (var-set platform-fee-basis-points new-fee-basis-points)
        (print {event: "platform-fee-adjusted", new-rate: new-fee-basis-points})
        (ok true)
    )
)

(define-public (update-minimum-duration (new-minimum-blocks uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> new-minimum-blocks u0) ERR-INVALID-AMOUNT)
        (var-set minimum-duration-blocks new-minimum-blocks)
        (ok true)
    )
)

(define-public (update-maximum-duration (new-maximum-blocks uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> new-maximum-blocks (var-get minimum-duration-blocks)) ERR-INVALID-AMOUNT)
        (var-set maximum-duration-blocks new-maximum-blocks)
        (ok true)
    )
)

(define-public (emergency-deactivate-campaign (campaign-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> campaign-id u0) ERR-INVALID-AMOUNT)
        (asserts! (<= campaign-id (var-get next-campaign-id)) ERR-NOT-FOUND)
        (let 
            (
                (campaign-data (unwrap! (map-get? campaign-registry campaign-id) ERR-NOT-FOUND))
                (deactivated-campaign (merge campaign-data {is-active: false}))
            )
            (map-set campaign-registry campaign-id deactivated-campaign)
            (print {event: "campaign-emergency-deactivated", campaign-id: campaign-id})
            (ok true)
        )
    )
)