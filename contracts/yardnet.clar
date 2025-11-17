;; YardNet - Blockchain Shipyard Registry (no traits, no cross-contract calls)
;; A simple registry to manage vessels, certify new builds, and record refurbishments.
;; Focus: clarity, correctness, and simplicity of core features.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and error codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-constant ERR_UNAUTHORIZED u100)
(define-constant ERR_NOT_OWNER u101)
(define-constant ERR_SHIP_EXISTS u102)          ;; Reserved (not used for now)
(define-constant ERR_SHIP_NOT_FOUND u103)
(define-constant ERR_NOT_SHIPYARD u104)
(define-constant ERR_ALREADY_CERTIFIED u105)
(define-constant ERR_INVALID_INPUT u106)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin ownership: initialized lazily to the first caller of an admin function.
(define-data-var contract-owner (optional principal) none)

;; Auto-incrementing sequence for ship IDs
(define-data-var ship-id-seq uint u0)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Allowlist of shipyards
(define-map shipyards
  {account: principal}
  {enabled: bool, added-at: uint})

;; Ship primary data
;; A ship is immutable on name/class/tonnage/build-yard; ownership is mutable.
(define-map ships
  {id: uint}
  {owner: principal,
   name: (string-ascii 64),
   class: (string-ascii 32),
   tonnage: uint,
   build-yard: principal,
   build-certified: bool,
   build-certified-at: (optional uint),
   created-at: uint})

;; Refurbishment history per ship (append-only index)
(define-map refurb-index
  {ship-id: uint}
  {count: uint})

(define-map refurbishments
  {ship-id: uint, index: uint}
  {by: principal, at: uint, note: (string-ascii 200)})

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utility: internal helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-private (ensure-owner-initialized)
  (let ((owner-opt (var-get contract-owner)))
    (if (is-none owner-opt)
        (begin (var-set contract-owner (some tx-sender)) true)
        true)))

(define-private (is-owner (who principal))
  (begin
    (ensure-owner-initialized)
    (match (var-get contract-owner)
      owner (is-eq owner who)
      false)))

(define-read-only (get-contract-owner)
  (var-get contract-owner))

(define-read-only (is-shipyard (who principal))
  (default-to false (get enabled (map-get? shipyards {account: who}))))

(define-read-only (ship-exists (ship-id uint))
  (is-some (map-get? ships {id: ship-id})))

(define-private (next-ship-id)
  (let ((n (var-get ship-id-seq)))
    (begin
      (var-set ship-id-seq (+ n u1))
      (+ n u1))))

(define-private (only-owner)
  (if (is-owner tx-sender)
      (ok true)
      (err ERR_NOT_OWNER)))

(define-private (only-shipyard)
  (if (is-shipyard tx-sender)
      (ok true)
      (err ERR_NOT_SHIPYARD)))

(define-private (assert (cond bool) (code uint))
  (if cond (ok true) (err code)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (transfer-contract-ownership (new-owner principal))
  (begin
    (try! (only-owner))
    (var-set contract-owner (some new-owner))
    (ok true)))

(define-public (add-shipyard (account principal))
  (begin
    (try! (only-owner))
(map-set shipyards {account: account} {enabled: true, added-at: u0})
    (ok true)))

(define-public (remove-shipyard (account principal))
  (begin
    (try! (only-owner))
(map-set shipyards {account: account} {enabled: false, added-at: u0})
    (ok true)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Ship lifecycle
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Register a new ship; caller becomes owner. Any user may register a ship.
(define-public (register-ship (name (string-ascii 64))
                              (class (string-ascii 32))
                              (tonnage uint)
                              (build-yard principal))
  (begin
    (try! (assert (> tonnage u0) ERR_INVALID_INPUT))
    (let ((new-id (next-ship-id)))
      (begin
(map-set ships {id: new-id}
          { owner: tx-sender,
            name: name,
            class: class,
            tonnage: tonnage,
            build-yard: build-yard,
            build-certified: false,
            build-certified-at: none,
created-at: u0 })
        (map-set refurb-index {ship-id: new-id} {count: u0})
        (ok new-id)))))

;; Transfer ship ownership - only current owner may transfer.
(define-public (transfer-ship (ship-id uint) (to principal))
  (match (map-get? ships {id: ship-id})
    ship
    (let ((curr-owner (get owner ship)))
      (begin
        (try! (assert (is-eq curr-owner tx-sender) ERR_NOT_OWNER))
(map-set ships {id: ship-id}
          { owner: to,
            name: (get name ship),
            class: (get class ship),
            tonnage: (get tonnage ship),
            build-yard: (get build-yard ship),
            build-certified: (get build-certified ship),
            build-certified-at: (get build-certified-at ship),
            created-at: (get created-at ship) })
        (ok true)))
    (err ERR_SHIP_NOT_FOUND)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Certification (shipyards only)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (certify-build (ship-id uint))
  (begin
    (try! (only-shipyard))
    (match (map-get? ships {id: ship-id})
      ship
      (if (get build-certified ship)
          (err ERR_ALREADY_CERTIFIED)
          (begin
(map-set ships {id: ship-id}
              { owner: (get owner ship),
                name: (get name ship),
                class: (get class ship),
                tonnage: (get tonnage ship),
                build-yard: (get build-yard ship),
                build-certified: true,
build-certified-at: (some u0),
                created-at: (get created-at ship) })
            (ok true)))
      (err ERR_SHIP_NOT_FOUND))))

(define-public (record-refurbishment (ship-id uint) (note (string-ascii 200)))
  (begin
    (try! (only-shipyard))
    (try! (assert (ship-exists ship-id) ERR_SHIP_NOT_FOUND))
    (let ((rc (default-to u0 (get count (map-get? refurb-index {ship-id: ship-id}))))
          (next-idx (+ rc u1)))
      (begin
        (map-set refurb-index {ship-id: ship-id} {count: next-idx})
(map-set refurbishments {ship-id: ship-id, index: rc}
{ by: tx-sender, at: u0, note: note })
        (ok rc)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only queries
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (get-ship (ship-id uint))
  (map-get? ships {id: ship-id}))

(define-read-only (get-refurb-count (ship-id uint))
  (get count (default-to {count: u0} (map-get? refurb-index {ship-id: ship-id}))))

(define-read-only (get-refurb-by-index (ship-id uint) (index uint))
  (map-get? refurbishments {ship-id: ship-id, index: index}))

(define-read-only (is-build-certified (ship-id uint))
  (match (map-get? ships {id: ship-id})
    ship (get build-certified ship)
    false))

(define-read-only (get-ship-owner (ship-id uint))
  (match (map-get? ships {id: ship-id})
    ship (some (get owner ship))
    none))

(define-read-only (get-shipyard-enabled (account principal))
  (default-to false (get enabled (map-get? shipyards {account: account}))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Convenience guards and examples (read-only)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (is-ship-owner (ship-id uint) (who principal))
  (match (map-get? ships {id: ship-id})
    ship (is-eq (get owner ship) who)
    false))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Invariants (optional checks)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (invariant-ship-has-index (ship-id uint))
  (is-some (map-get? refurb-index {ship-id: ship-id})))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
