;; title: art-tokenization
;; version: 1.0.0
;; summary: NFT tokenization contract for digital artworks with simple listings
;; description: 
;;   This contract lets artists mint unique NFTs representing digital artworks.
;;   Owners can transfer, burn, and optionally list tokens for sale. Purchases
;;   are executed in STX with basic safety checks. No cross-contract calls.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Token definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-non-fungible-token artwork uint)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and Errors
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-OWNER (err u100))
(define-constant ERR-ALREADY-MINTED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-NOT-LISTED (err u103))
(define-constant ERR-INVALID-PRICE (err u104))
(define-constant ERR-UNAUTHORIZED (err u105))
(define-constant ERR-ALREADY-LISTED (err u106))
(define-constant ERR-SENDER-IS-OWNER (err u107))
(define-constant ERR-TRANSFER-FAILED (err u108))
(define-constant ERR-BURNED (err u109))
(define-constant ERR-BALANCE-OVERFLOW (err u110))
(define-constant ERR-BALANCE-UNDERFLOW (err u111))

(define-constant MAX-TITLE-LEN u64)
(define-constant MAX-URI-LEN u256)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var next-token-id uint u1)
(define-data-var total-supply uint u0)
(define-data-var base-uri (optional (string-utf8 200)) none)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; token-id -> metadata
(define-map token-metadata
  {id: uint}
  {title: (string-utf8 64),
   uri: (string-utf8 256),
   creator: principal,
   created-at: uint,
   burned: bool})

;; token-id -> optional listing
(define-map listings
  {id: uint}
  {seller: principal,
   price: uint})

;; token-id -> optional asking price (for convenience lookups)
(define-map prices
  {id: uint}
  {price: uint})

;; balances by owner (tracking count of tokens)
(define-map balances
  {owner: principal}
  {count: uint})

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (is-owner (token-id uint) (who principal))
  (is-eq (nft-get-owner? artwork token-id) (some who)))

(define-read-only (get-owner (token-id uint))
  (nft-get-owner? artwork token-id))

(define-private (inc-balance (who principal))
  (let ((current (default-to u0 (get count (map-get? balances {owner: who})))))
    (if (< current u1000000)
        (begin
          (map-set balances {owner: who} {count: (+ current u1)})
          (ok true))
        ERR-BALANCE-OVERFLOW)))

(define-private (dec-balance (who principal))
  (let ((current (default-to u0 (get count (map-get? balances {owner: who})))))
    (if (> current u0)
        (begin
          (map-set balances {owner: who} {count: (- current u1)})
          (ok true))
        ERR-BALANCE-UNDERFLOW)))

(define-private (ensure-not-burned (token-id uint))
  (match (map-get? token-metadata {id: token-id})
    meta (if (get burned meta)
             ERR-BURNED
             (ok true))
    ERR-NOT-FOUND))

(define-private (set-price-internal (token-id uint) (price uint))
  (if (is-eq price u0)
      (map-delete prices {id: token-id})
      (map-set prices {id: token-id} {price: price})))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public write functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-base-uri (new-base (optional (string-utf8 200))))
  (begin
    (var-set base-uri new-base)
    (ok true)))

(define-public (mint-artwork (title (string-utf8 64)) (uri (string-utf8 256)) (initial-price uint))
  (begin
    (try! (if (or (is-eq (len title) u0) (> (len title) MAX-TITLE-LEN)) (err u1) (ok true)))
    (try! (if (or (is-eq (len uri) u0) (> (len uri) MAX-URI-LEN)) (err u2) (ok true)))
    (let ((id (var-get next-token-id))
          (creator tx-sender)
          (now stacks-block-height))
      (begin
        (asserts! (is-none (nft-get-owner? artwork id)) ERR-ALREADY-MINTED)
        (try! (nft-mint? artwork id creator))
        (map-set token-metadata {id: id}
          {title: title, uri: uri, creator: creator, created-at: now, burned: false})
        (var-set next-token-id (+ id u1))
        (var-set total-supply (+ (var-get total-supply) u1))
        (set-price-internal id initial-price)
        (try! (inc-balance creator))
        (ok id)))))

(define-public (burn-artwork (token-id uint))
  (begin
    (asserts! (is-owner token-id tx-sender) ERR-NOT-OWNER)
    (try! (ensure-not-burned token-id))
    (map-set token-metadata {id: token-id}
      (let ((meta (unwrap! (map-get? token-metadata {id: token-id}) ERR-NOT-FOUND)))
        {title: (get title meta), uri: (get uri meta), creator: (get creator meta), created-at: (get created-at meta), burned: true}))
    (var-set total-supply (if (> (var-get total-supply) u0) (- (var-get total-supply) u1) u0))
    (try! (dec-balance tx-sender))
    (ok true)))

(define-public (transfer-artwork (token-id uint) (recipient principal))
  (begin
    (asserts! (is-owner token-id tx-sender) ERR-NOT-OWNER)
    (try! (ensure-not-burned token-id))
    (asserts! (not (is-eq tx-sender recipient)) ERR-SENDER-IS-OWNER)
    (let ((had-listing (is-some (map-get? listings {id: token-id}))))
      (if had-listing (map-delete listings {id: token-id}) false))
    (try! (nft-transfer? artwork token-id tx-sender recipient))
    (try! (dec-balance tx-sender))
    (try! (inc-balance recipient))
    (ok true)))

(define-public (update-token-uri (token-id uint) (new-uri (string-utf8 256)))
  (let ((meta (unwrap! (map-get? token-metadata {id: token-id}) ERR-NOT-FOUND)))
    (begin
      (asserts! (or (is-owner token-id tx-sender) (is-eq (get creator meta) tx-sender)) ERR-UNAUTHORIZED)
      (map-set token-metadata {id: token-id}
        {title: (get title meta), uri: new-uri, creator: (get creator meta), created-at: (get created-at meta), burned: (get burned meta)})
      (ok true))))

(define-public (update-title (token-id uint) (new-title (string-utf8 64)))
  (let ((meta (unwrap! (map-get? token-metadata {id: token-id}) ERR-NOT-FOUND)))
    (begin
      (asserts! (is-eq (get creator meta) tx-sender) ERR-UNAUTHORIZED)
      (map-set token-metadata {id: token-id}
        {title: new-title, uri: (get uri meta), creator: (get creator meta), created-at: (get created-at meta), burned: (get burned meta)})
      (ok true))))

(define-public (list-for-sale (token-id uint) (price uint))
  (begin
    (asserts! (is-owner token-id tx-sender) ERR-NOT-OWNER)
    (try! (ensure-not-burned token-id))
    (asserts! (> price u0) ERR-INVALID-PRICE)
    (asserts! (is-none (map-get? listings {id: token-id})) ERR-ALREADY-LISTED)
    (map-set listings {id: token-id} {seller: tx-sender, price: price})
    (set-price-internal token-id price)
    (ok true)))

(define-public (cancel-listing (token-id uint))
  (let ((listing (unwrap! (map-get? listings {id: token-id}) ERR-NOT-LISTED)))
    (begin
      (asserts! (is-eq (get seller listing) tx-sender) ERR-UNAUTHORIZED)
      (map-delete listings {id: token-id})
      (ok true))))

(define-public (purchase (token-id uint))
  (let ((listing (unwrap! (map-get? listings {id: token-id}) ERR-NOT-LISTED)))
    (let ((seller (get seller listing))
          (price (get price listing)))
      (begin
        (asserts! (not (is-eq tx-sender seller)) ERR-SENDER-IS-OWNER)
        (try! (ensure-not-burned token-id))
        (try! (stx-transfer? price tx-sender seller))
        (try! (nft-transfer? artwork token-id seller tx-sender))
        (map-delete listings {id: token-id})
        (try! (dec-balance seller))
        (try! (inc-balance tx-sender))
        (ok true)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-total-supply)
  (ok (var-get total-supply)))

(define-read-only (get-next-token-id)
  (ok (var-get next-token-id)))

(define-read-only (get-base-uri)
  (ok (var-get base-uri)))

(define-read-only (get-metadata (token-id uint))
  (match (map-get? token-metadata {id: token-id})
    meta (ok meta)
    ERR-NOT-FOUND))

(define-read-only (get-price (token-id uint))
  (match (map-get? prices {id: token-id})
    p (ok (get price p))
    (ok u0)))

(define-read-only (get-listing (token-id uint))
  (match (map-get? listings {id: token-id})
    listing (ok listing)
    ERR-NOT-FOUND))

(define-read-only (is-listed (token-id uint))
  (ok (is-some (map-get? listings {id: token-id}))))

(define-read-only (get-balance (who principal))
  (ok (default-to u0 (get count (map-get? balances {owner: who})))))

(define-read-only (get-token-owner (token-id uint))
  (ok (nft-get-owner? artwork token-id)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

