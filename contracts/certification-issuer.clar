;; certification-issuer
;; Mints non-transferable certificate NFTs with metadata, supports revoke/expire and re-issue flows

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-REVOKED (err u102))
(define-constant ERR-ALREADY-EXPIRED (err u103))
(define-constant ERR-INVALID-ISSUER (err u104))
(define-constant ERR-INVALID-EXPIRY (err u105))
(define-constant ERR-CERTIFICATE-EXISTS (err u106))

;; Certificate status constants
(define-constant STATUS-VALID u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-REVOKED u3)
(define-constant STATUS-SUPERSEDED u4)

;; Data Variables
(define-data-var next-certificate-id uint u1)
(define-data-var contract-admin principal CONTRACT-OWNER)

;; Data Maps

;; Authorized issuers allowlist
(define-map authorized-issuers principal bool)

;; Certificate storage
(define-map certificates
  uint
  {
    holder: principal,
    issuer: principal,
    course-id: (string-ascii 64),
    cohort-id: (optional (string-ascii 64)),
    grade: (optional (string-ascii 16)),
    issue-date: uint,
    expiry-date: (optional uint),
    status: uint,
    metadata-hash: (buff 32),
    metadata-cid: (optional (string-ascii 128)),
    prev-certificate-id: (optional uint),
    revocation-reason: (optional (string-ascii 256))
  }
)

;; Certificate ownership index
(define-map certificate-owner uint principal)

;; Holder's certificate count
(define-map holder-certificate-count principal uint)

;; Private Functions

;; Check if caller is contract admin
(define-private (is-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

;; Check if caller is authorized issuer
(define-private (is-authorized-issuer (caller principal))
  (default-to false (map-get? authorized-issuers caller))
)

;; Check if certificate is expired based on current block height
(define-private (is-certificate-expired (cert-id uint))
  (match (map-get? certificates cert-id)
    certificate
      (match (get expiry-date certificate)
        expiry (>= stacks-block-height expiry)
        false
      )
    false
  )
)

;; Increment holder certificate count
(define-private (increment-holder-count (holder principal))
  (let
    (
      (current-count (default-to u0 (map-get? holder-certificate-count holder)))
    )
    (map-set holder-certificate-count holder (+ current-count u1))
  )
)

;; Public Functions

;; Initialize contract and set deployer as first authorized issuer
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-issuers CONTRACT-OWNER true)
    (ok true)
  )
)

;; Admin: Add authorized issuer
(define-public (add-authorized-issuer (issuer principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-issuers issuer true))
  )
)

;; Admin: Remove authorized issuer
(define-public (remove-authorized-issuer (issuer principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-issuers issuer))
  )
)

;; Admin: Transfer admin rights
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Mint new certificate NFT
(define-public (mint-certificate
    (holder principal)
    (course-id (string-ascii 64))
    (cohort-id (optional (string-ascii 64)))
    (grade (optional (string-ascii 16)))
    (issue-date uint)
    (expiry-date (optional uint))
    (metadata-hash (buff 32))
    (metadata-cid (optional (string-ascii 128)))
  )
  (let
    (
      (certificate-id (var-get next-certificate-id))
    )
    (asserts! (is-authorized-issuer tx-sender) ERR-INVALID-ISSUER)
    (asserts!
      (match expiry-date
        exp-date (> exp-date issue-date)
        true
      )
      ERR-INVALID-EXPIRY
    )
    
    (map-set certificates certificate-id
      {
        holder: holder,
        issuer: tx-sender,
        course-id: course-id,
        cohort-id: cohort-id,
        grade: grade,
        issue-date: issue-date,
        expiry-date: expiry-date,
        status: STATUS-VALID,
        metadata-hash: metadata-hash,
        metadata-cid: metadata-cid,
        prev-certificate-id: none,
        revocation-reason: none
      }
    )
    
    (map-set certificate-owner certificate-id holder)
    (increment-holder-count holder)
    (var-set next-certificate-id (+ certificate-id u1))
    
    (print {
      event: "certificate-minted",
      certificate-id: certificate-id,
      holder: holder,
      issuer: tx-sender,
      course-id: course-id
    })
    
    (ok certificate-id)
  )
)

;; Mint renewal certificate linking to previous version
(define-public (mint-renewal
    (prev-certificate-id uint)
    (course-id (string-ascii 64))
    (cohort-id (optional (string-ascii 64)))
    (grade (optional (string-ascii 16)))
    (issue-date uint)
    (expiry-date (optional uint))
    (metadata-hash (buff 32))
    (metadata-cid (optional (string-ascii 128)))
  )
  (let
    (
      (certificate-id (var-get next-certificate-id))
      (prev-cert (unwrap! (map-get? certificates prev-certificate-id) ERR-CERTIFICATE-NOT-FOUND))
      (holder (get holder prev-cert))
    )
    (asserts! (is-authorized-issuer tx-sender) ERR-INVALID-ISSUER)
    (asserts! (is-eq (get issuer prev-cert) tx-sender) ERR-NOT-AUTHORIZED)
    
    ;; Mark previous certificate as superseded
    (map-set certificates prev-certificate-id
      (merge prev-cert { status: STATUS-SUPERSEDED })
    )
    
    ;; Create new certificate
    (map-set certificates certificate-id
      {
        holder: holder,
        issuer: tx-sender,
        course-id: course-id,
        cohort-id: cohort-id,
        grade: grade,
        issue-date: issue-date,
        expiry-date: expiry-date,
        status: STATUS-VALID,
        metadata-hash: metadata-hash,
        metadata-cid: metadata-cid,
        prev-certificate-id: (some prev-certificate-id),
        revocation-reason: none
      }
    )
    
    (map-set certificate-owner certificate-id holder)
    (increment-holder-count holder)
    (var-set next-certificate-id (+ certificate-id u1))
    
    (print {
      event: "certificate-renewed",
      certificate-id: certificate-id,
      prev-certificate-id: prev-certificate-id,
      holder: holder,
      issuer: tx-sender
    })
    
    (ok certificate-id)
  )
)

;; Revoke certificate
(define-public (revoke-certificate (certificate-id uint) (reason (string-ascii 256)))
  (let
    (
      (certificate (unwrap! (map-get? certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    )
    (asserts!
      (or
        (is-eq tx-sender (get issuer certificate))
        (is-admin tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    (asserts! (not (is-eq (get status certificate) STATUS-REVOKED)) ERR-ALREADY-REVOKED)
    
    (map-set certificates certificate-id
      (merge certificate {
        status: STATUS-REVOKED,
        revocation-reason: (some reason)
      })
    )
    
    (print {
      event: "certificate-revoked",
      certificate-id: certificate-id,
      issuer: (get issuer certificate),
      reason: reason
    })
    
    (ok true)
  )
)

;; Mark certificate as expired (manual override)
(define-public (mark-expired (certificate-id uint))
  (let
    (
      (certificate (unwrap! (map-get? certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    )
    (asserts!
      (or
        (is-eq tx-sender (get issuer certificate))
        (is-admin tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    
    (map-set certificates certificate-id
      (merge certificate { status: STATUS-EXPIRED })
    )
    
    (print {
      event: "certificate-expired",
      certificate-id: certificate-id
    })
    
    (ok true)
  )
)

;; Read-only Functions

;; Get certificate details
(define-read-only (get-certificate (certificate-id uint))
  (map-get? certificates certificate-id)
)

;; Get certificate owner
(define-read-only (get-certificate-owner (certificate-id uint))
  (map-get? certificate-owner certificate-id)
)

;; Get holder's certificate count
(define-read-only (get-holder-count (holder principal))
  (default-to u0 (map-get? holder-certificate-count holder))
)

;; Check if issuer is authorized
(define-read-only (is-issuer-authorized (issuer principal))
  (default-to false (map-get? authorized-issuers issuer))
)

;; Get current certificate ID counter
(define-read-only (get-next-certificate-id)
  (var-get next-certificate-id)
)

;; Get contract admin
(define-read-only (get-admin)
  (var-get contract-admin)
)

