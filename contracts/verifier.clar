;; verifier
;; Provides instant validation of certificate authenticity and status

;; Constants
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u200))
(define-constant ERR-INVALID-HASH (err u201))
(define-constant ERR-INVALID-SIGNATURE (err u202))

;; Certificate status constants (matching certification-issuer)
(define-constant STATUS-VALID u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-REVOKED u3)
(define-constant STATUS-SUPERSEDED u4)

;; Data Maps

;; Store certificate data for verification
(define-map certificate-records
  uint
  {
    holder: principal,
    issuer: principal,
    course-id: (string-ascii 64),
    issue-date: uint,
    expiry-date: (optional uint),
    status: uint,
    metadata-hash: (buff 32),
    prev-certificate-id: (optional uint)
  }
)

;; Index certificates by metadata hash for reverse lookup
(define-map hash-to-certificate (buff 32) uint)

;; Store issuer signatures for certificates
(define-map certificate-signatures
  uint
  {
    signature: (buff 65),
    signed-at: uint
  }
)

;; Issuer public keys for signature verification
(define-map issuer-public-keys principal (buff 33))

;; Private Functions

;; Check if certificate is expired based on block height
(define-private (check-expiry (expiry-opt (optional uint)))
  (match expiry-opt
    expiry-date (>= stacks-block-height expiry-date)
    false
  )
)

;; Get effective status considering expiry
(define-private (get-effective-status (stored-status uint) (expiry-opt (optional uint)))
  (if (is-eq stored-status STATUS-VALID)
    (if (check-expiry expiry-opt)
      STATUS-EXPIRED
      STATUS-VALID
    )
    stored-status
  )
)

;; Convert status code to string representation
(define-private (status-to-string (status uint))
  (if (is-eq status STATUS-VALID)
    "valid"
    (if (is-eq status STATUS-EXPIRED)
      "expired"
      (if (is-eq status STATUS-REVOKED)
        "revoked"
        "superseded"
      )
    )
  )
)

;; Public Functions

;; Register certificate for verification (called by issuer contract)
(define-public (register-certificate
    (certificate-id uint)
    (holder principal)
    (issuer principal)
    (course-id (string-ascii 64))
    (issue-date uint)
    (expiry-date (optional uint))
    (status uint)
    (metadata-hash (buff 32))
    (prev-certificate-id (optional uint))
  )
  (begin
    ;; Only issuer can register their certificates
    (asserts! (is-eq tx-sender issuer) ERR-INVALID-SIGNATURE)
    
    (map-set certificate-records certificate-id
      {
        holder: holder,
        issuer: issuer,
        course-id: course-id,
        issue-date: issue-date,
        expiry-date: expiry-date,
        status: status,
        metadata-hash: metadata-hash,
        prev-certificate-id: prev-certificate-id
      }
    )
    
    ;; Index by hash for reverse lookup
    (map-set hash-to-certificate metadata-hash certificate-id)
    
    (ok true)
  )
)

;; Update certificate status (called by issuer contract)
(define-public (update-certificate-status
    (certificate-id uint)
    (new-status uint)
  )
  (let
    (
      (cert (unwrap! (map-get? certificate-records certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get issuer cert)) ERR-INVALID-SIGNATURE)
    
    (map-set certificate-records certificate-id
      (merge cert { status: new-status })
    )
    
    (ok true)
  )
)

;; Store signature for certificate
(define-public (add-certificate-signature
    (certificate-id uint)
    (signature (buff 65))
  )
  (let
    (
      (cert (unwrap! (map-get? certificate-records certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get issuer cert)) ERR-INVALID-SIGNATURE)
    
    (map-set certificate-signatures certificate-id
      {
        signature: signature,
        signed-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Register issuer public key
(define-public (register-issuer-key (public-key (buff 33)))
  (begin
    (map-set issuer-public-keys tx-sender public-key)
    (ok true)
  )
)

;; Read-only Functions

;; Get complete certificate validation details
(define-read-only (get-certificate (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert
      (let
        (
          (effective-status (get-effective-status (get status cert) (get expiry-date cert)))
        )
        (ok {
          exists: true,
          valid: (is-eq effective-status STATUS-VALID),
          status: effective-status,
          status-string: (status-to-string effective-status),
          holder: (get holder cert),
          issuer: (get issuer cert),
          course-id: (get course-id cert),
          issue-date: (get issue-date cert),
          expiry-date: (get expiry-date cert),
          metadata-hash: (get metadata-hash cert),
          prev-certificate-id: (get prev-certificate-id cert)
        })
      )
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Verify certificate by metadata hash
(define-read-only (verify-by-hash (metadata-hash (buff 32)))
  (match (map-get? hash-to-certificate metadata-hash)
    certificate-id (get-certificate certificate-id)
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Check if certificate is valid (quick check)
(define-read-only (is-certificate-valid (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert
      (let
        (
          (effective-status (get-effective-status (get status cert) (get expiry-date cert)))
        )
        (ok (is-eq effective-status STATUS-VALID))
      )
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Get certificate status only
(define-read-only (get-certificate-status (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert
      (ok (get-effective-status (get status cert) (get expiry-date cert)))
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Get certificate metadata hash
(define-read-only (get-metadata-hash (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert (ok (get metadata-hash cert))
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Get certificate by hash lookup
(define-read-only (get-certificate-id-by-hash (metadata-hash (buff 32)))
  (ok (map-get? hash-to-certificate metadata-hash))
)

;; Get certificate signature
(define-read-only (get-certificate-signature (certificate-id uint))
  (ok (map-get? certificate-signatures certificate-id))
)

;; Get issuer public key
(define-read-only (get-issuer-key (issuer principal))
  (ok (map-get? issuer-public-keys issuer))
)

;; Batch verification - check multiple certificates at once
(define-read-only (batch-verify (certificate-ids (list 10 uint)))
  (ok (map get-certificate-status certificate-ids))
)

;; Verify certificate with issuer and holder info
(define-read-only (verify-certificate-ownership
    (certificate-id uint)
    (expected-holder principal)
  )
  (match (map-get? certificate-records certificate-id)
    cert
      (ok {
        is-owner: (is-eq (get holder cert) expected-holder),
        holder: (get holder cert),
        valid: (is-eq (get-effective-status (get status cert) (get expiry-date cert)) STATUS-VALID)
      })
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Get certificate chain (follow prev-certificate-id links)
(define-read-only (get-certificate-history (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert
      (ok {
        current-id: certificate-id,
        prev-id: (get prev-certificate-id cert),
        holder: (get holder cert),
        issue-date: (get issue-date cert),
        status: (get-effective-status (get status cert) (get expiry-date cert))
      })
    ERR-CERTIFICATE-NOT-FOUND
  )
)

;; Simple existence check
(define-read-only (certificate-exists (certificate-id uint))
  (ok (is-some (map-get? certificate-records certificate-id)))
)

;; Get issuer of certificate
(define-read-only (get-certificate-issuer (certificate-id uint))
  (match (map-get? certificate-records certificate-id)
    cert (ok (get issuer cert))
    ERR-CERTIFICATE-NOT-FOUND
  )
)

