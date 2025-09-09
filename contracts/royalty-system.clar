;; title: royalty-system
;; version: 1.0.0
;; summary: Independent royalty tracking and distribution utility
;; description:
;;   This contract tracks royalty recipients and rates per token-id and
;;   provides helper functions to compute and distribute royalties in STX.
;;   It does not perform cross-contract calls; callers are responsible for
;;   invoking this contract directly when needed.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and errors
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant MAX-BPS u10000) ;; 100% in basis points
(define-constant DEFAULT-MAX-ROYALTY u2000) ;; 20% cap unless overridden

(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-RATE-TOO-HIGH (err u201))
(define-constant ERR-NO-RECIPIENT (err u202))
(define-constant ERR-NO-ROYALTY (err u203))
(define-constant ERR-TRANSFER-FAILED (err u204))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Optional admin who can adjust global settings (not required by flows)
(define-data-var admin (optional principal) none)

;; Global cap for royalty bps
(define-data-var max-royalty-bps uint DEFAULT-MAX-ROYALTY)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; token-id -> {artist, rate-bps}
(define-map royalties
  {token-id: uint}
  {artist: principal,
   rate-bps: uint})

;; token-id -> cumulative royalty paid (for analytics)
(define-map royalty-stats
  {token-id: uint}
  {total-paid: uint,
   payments: uint})

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-admin)
  (var-get admin))

(define-private (is-admin (who principal))
  (is-eq (var-get admin) (some who)))

(define-private (get-cap)
  (var-get max-royalty-bps))

(define-private (ensure-cap (bps uint))
  (if (or (> bps (get-cap)) (> bps MAX-BPS)) ERR-RATE-TOO-HIGH (ok true)))

(define-private (add-stat (token-id uint) (amount uint))
  (let ((current (map-get? royalty-stats {token-id: token-id})))
    (if (is-some current)
        (let ((row (unwrap! current (err u0))))
          (begin
            (map-set royalty-stats {token-id: token-id}
              {total-paid: (+ (get total-paid row) amount), payments: (+ (get payments row) u1)})
            (ok true)))
        (begin
          (map-set royalty-stats {token-id: token-id}
            {total-paid: amount, payments: u1})
          (ok true)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin functions (optional)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-admin (maybe (optional principal)))
  (begin
    (if (is-none (var-get admin))
        (var-set admin maybe)
        (begin (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED) (var-set admin maybe)))
    (ok true)))

(define-public (set-max-royalty-bps (bps uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= bps MAX-BPS) ERR-RATE-TOO-HIGH)
    (var-set max-royalty-bps bps)
    (ok true)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Royalty management (artist controlled)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-royalty (token-id uint) (artist principal) (rate-bps uint))
  (begin
    (try! (ensure-cap rate-bps))
    ;; allow anyone to set, but artist must self-authorize (artist == tx-sender)
    (asserts! (is-eq artist tx-sender) ERR-UNAUTHORIZED)
    (map-set royalties {token-id: token-id} {artist: artist, rate-bps: rate-bps})
    (ok true)))

(define-public (update-royalty (token-id uint) (new-rate-bps uint))
  (let ((row (unwrap! (map-get? royalties {token-id: token-id}) ERR-NO-ROYALTY)))
    (begin
      (asserts! (is-eq (get artist row) tx-sender) ERR-UNAUTHORIZED)
      (try! (ensure-cap new-rate-bps))
      (map-set royalties {token-id: token-id} {artist: (get artist row), rate-bps: new-rate-bps})
      (ok true))))

(define-public (clear-royalty (token-id uint))
  (let ((row (unwrap! (map-get? royalties {token-id: token-id}) ERR-NO-ROYALTY)))
    (begin
      (asserts! (is-eq (get artist row) tx-sender) ERR-UNAUTHORIZED)
      (map-delete royalties {token-id: token-id})
      (ok true))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Distribution helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (compute-royalty (sale-price uint) (bps uint))
  (ok (/ (* sale-price bps) MAX-BPS)))

(define-read-only (compute-royalty-for (token-id uint) (sale-price uint))
  (match (map-get? royalties {token-id: token-id})
    row (ok (/ (* sale-price (get rate-bps row)) MAX-BPS))
    ERR-NO-ROYALTY))

(define-public (distribute-royalties (token-id uint) (sale-price uint))
  (let ((row (unwrap! (map-get? royalties {token-id: token-id}) ERR-NO-ROYALTY)))
    (let ((artist (get artist row))
          (bps (get rate-bps row))
          (royalty (/ (* sale-price (get rate-bps row)) MAX-BPS)))
      (begin
        (asserts! (> sale-price u0) ERR-NO-ROYALTY)
        (asserts! (> royalty u0) ERR-NO-ROYALTY)
        (try! (stx-transfer? royalty tx-sender artist))
        (try! (add-stat token-id royalty))
        (ok royalty)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-royalty (token-id uint))
  (match (map-get? royalties {token-id: token-id})
    row (ok row)
    ERR-NO-ROYALTY))

(define-read-only (get-rate-bps (token-id uint))
  (match (map-get? royalties {token-id: token-id})
    row (ok (get rate-bps row))
    ERR-NO-ROYALTY))

(define-read-only (get-artist (token-id uint))
  (match (map-get? royalties {token-id: token-id})
    row (ok (get artist row))
    ERR-NO-ROYALTY))

(define-read-only (get-stats (token-id uint))
  (ok (default-to {total-paid: u0, payments: u0} (map-get? royalty-stats {token-id: token-id}))))

(define-read-only (get-max-royalty-bps)
  (ok (var-get max-royalty-bps)))

(define-read-only (has-admin)
  (ok (is-some (var-get admin))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

