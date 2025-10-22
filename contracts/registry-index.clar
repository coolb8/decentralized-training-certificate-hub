;; registry-index
;; Indexes issued certificates by holder, organization, course, and status for search and reporting

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-PAGINATION (err u301))
(define-constant ERR-INDEX-NOT-FOUND (err u302))
(define-constant ERR-INVALID-STATUS (err u303))

;; Certificate status constants
(define-constant STATUS-VALID u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-REVOKED u3)
(define-constant STATUS-SUPERSEDED u4)

;; Pagination constants
(define-constant MAX-PAGE-SIZE u50)

;; Data Variables
(define-data-var index-admin principal CONTRACT-OWNER)
(define-data-var total-indexed-certificates uint u0)

;; Data Maps

;; Main certificate index - stores all certificate IDs
(define-map certificate-index uint
  {
    holder: principal,
    issuer: principal,
    course-id: (string-ascii 64),
    status: uint,
    issue-date: uint,
    expiry-date: (optional uint)
  }
)

;; Index by holder - maps holder to list of their certificate IDs
(define-map holder-certificates-index
  { holder: principal, index: uint }
  uint
)

(define-map holder-certificate-count principal uint)

;; Index by issuer - maps issuer to list of their issued certificate IDs
(define-map issuer-certificates-index
  { issuer: principal, index: uint }
  uint
)

(define-map issuer-certificate-count principal uint)

;; Index by course - maps course ID to list of certificate IDs
(define-map course-certificates-index
  { course-id: (string-ascii 64), index: uint }
  uint
)

(define-map course-certificate-count (string-ascii 64) uint)

;; Index by status - maps status to list of certificate IDs
(define-map status-certificates-index
  { status: uint, index: uint }
  uint
)

(define-map status-certificate-count uint uint)

;; Composite indexes for complex queries
(define-map holder-status-index
  { holder: principal, status: uint, index: uint }
  uint
)

(define-map holder-status-count
  { holder: principal, status: uint }
  uint
)

(define-map issuer-course-index
  { issuer: principal, course-id: (string-ascii 64), index: uint }
  uint
)

(define-map issuer-course-count
  { issuer: principal, course-id: (string-ascii 64) }
  uint
)

;; Private Functions

;; Check if caller is admin
(define-private (is-admin (caller principal))
  (is-eq caller (var-get index-admin))
)

;; Get or create count
(define-private (get-or-zero-uint (value (optional uint)))
  (default-to u0 value)
)

;; Public Functions

;; Add certificate to index
(define-public (index-certificate
    (certificate-id uint)
    (holder principal)
    (issuer principal)
    (course-id (string-ascii 64))
    (status uint)
    (issue-date uint)
    (expiry-date (optional uint))
  )
  (let
    (
      (holder-count (get-or-zero-uint (map-get? holder-certificate-count holder)))
      (issuer-count (get-or-zero-uint (map-get? issuer-certificate-count issuer)))
      (course-count (get-or-zero-uint (map-get? course-certificate-count course-id)))
      (status-count (get-or-zero-uint (map-get? status-certificate-count status)))
      (holder-status-key { holder: holder, status: status })
      (holder-status-cnt (get-or-zero-uint (map-get? holder-status-count holder-status-key)))
      (issuer-course-key { issuer: issuer, course-id: course-id })
      (issuer-course-cnt (get-or-zero-uint (map-get? issuer-course-count issuer-course-key)))
    )
    ;; Store main certificate data
    (map-set certificate-index certificate-id
      {
        holder: holder,
        issuer: issuer,
        course-id: course-id,
        status: status,
        issue-date: issue-date,
        expiry-date: expiry-date
      }
    )
    
    ;; Index by holder
    (map-set holder-certificates-index
      { holder: holder, index: holder-count }
      certificate-id
    )
    (map-set holder-certificate-count holder (+ holder-count u1))
    
    ;; Index by issuer
    (map-set issuer-certificates-index
      { issuer: issuer, index: issuer-count }
      certificate-id
    )
    (map-set issuer-certificate-count issuer (+ issuer-count u1))
    
    ;; Index by course
    (map-set course-certificates-index
      { course-id: course-id, index: course-count }
      certificate-id
    )
    (map-set course-certificate-count course-id (+ course-count u1))
    
    ;; Index by status
    (map-set status-certificates-index
      { status: status, index: status-count }
      certificate-id
    )
    (map-set status-certificate-count status (+ status-count u1))
    
    ;; Composite indexes
    (map-set holder-status-index
      { holder: holder, status: status, index: holder-status-cnt }
      certificate-id
    )
    (map-set holder-status-count holder-status-key (+ holder-status-cnt u1))
    
    (map-set issuer-course-index
      { issuer: issuer, course-id: course-id, index: issuer-course-cnt }
      certificate-id
    )
    (map-set issuer-course-count issuer-course-key (+ issuer-course-cnt u1))
    
    ;; Increment total
    (var-set total-indexed-certificates (+ (var-get total-indexed-certificates) u1))
    
    (ok true)
  )
)

;; Update certificate status in index
(define-public (update-certificate-status-index
    (certificate-id uint)
    (new-status uint)
  )
  (let
    (
      (cert (unwrap! (map-get? certificate-index certificate-id) ERR-INDEX-NOT-FOUND))
      (old-status (get status cert))
      (holder (get holder cert))
    )
    ;; Update main index
    (map-set certificate-index certificate-id
      (merge cert { status: new-status })
    )
    
    ;; Update composite status indexes
    (let
      (
        (old-holder-status-key { holder: holder, status: old-status })
        (new-holder-status-key { holder: holder, status: new-status })
        (new-count (get-or-zero-uint (map-get? holder-status-count new-holder-status-key)))
      )
      (map-set holder-status-index
        { holder: holder, status: new-status, index: new-count }
        certificate-id
      )
      (map-set holder-status-count new-holder-status-key (+ new-count u1))
    )
    
    (ok true)
  )
)

;; Admin: Transfer admin rights
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set index-admin new-admin)
    (ok true)
  )
)

;; Read-only Functions

;; Get certificate from index
(define-read-only (get-indexed-certificate (certificate-id uint))
  (map-get? certificate-index certificate-id)
)

;; Get total indexed certificates
(define-read-only (get-total-indexed)
  (var-get total-indexed-certificates)
)

;; Get holder's certificate count
(define-read-only (get-holder-certificate-count (holder principal))
  (get-or-zero-uint (map-get? holder-certificate-count holder))
)

;; Get holder's certificates (paginated)
(define-read-only (get-holder-certificates (holder principal) (offset uint) (limit uint))
  (let
    (
      (count (get-holder-certificate-count holder))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-holder-certs-range holder offset actual-limit)
    })
  )
)

;; Helper to get range of holder certificates
(define-private (get-holder-certs-range (holder principal) (start uint) (limit uint))
  (list
    (map-get? holder-certificates-index { holder: holder, index: start })
    (map-get? holder-certificates-index { holder: holder, index: (+ start u1) })
    (map-get? holder-certificates-index { holder: holder, index: (+ start u2) })
    (map-get? holder-certificates-index { holder: holder, index: (+ start u3) })
    (map-get? holder-certificates-index { holder: holder, index: (+ start u4) })
  )
)

;; Get issuer's certificate count
(define-read-only (get-issuer-certificate-count (issuer principal))
  (get-or-zero-uint (map-get? issuer-certificate-count issuer))
)

;; Get issuer's certificates (paginated)
(define-read-only (get-issuer-certificates (issuer principal) (offset uint) (limit uint))
  (let
    (
      (count (get-issuer-certificate-count issuer))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-issuer-certs-range issuer offset actual-limit)
    })
  )
)

;; Helper to get range of issuer certificates
(define-private (get-issuer-certs-range (issuer principal) (start uint) (limit uint))
  (list
    (map-get? issuer-certificates-index { issuer: issuer, index: start })
    (map-get? issuer-certificates-index { issuer: issuer, index: (+ start u1) })
    (map-get? issuer-certificates-index { issuer: issuer, index: (+ start u2) })
    (map-get? issuer-certificates-index { issuer: issuer, index: (+ start u3) })
    (map-get? issuer-certificates-index { issuer: issuer, index: (+ start u4) })
  )
)

;; Get course certificate count
(define-read-only (get-course-certificate-count (course-id (string-ascii 64)))
  (get-or-zero-uint (map-get? course-certificate-count course-id))
)

;; Get certificates by course (paginated)
(define-read-only (get-course-certificates (course-id (string-ascii 64)) (offset uint) (limit uint))
  (let
    (
      (count (get-course-certificate-count course-id))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-course-certs-range course-id offset actual-limit)
    })
  )
)

;; Helper to get range of course certificates
(define-private (get-course-certs-range (course-id (string-ascii 64)) (start uint) (limit uint))
  (list
    (map-get? course-certificates-index { course-id: course-id, index: start })
    (map-get? course-certificates-index { course-id: course-id, index: (+ start u1) })
    (map-get? course-certificates-index { course-id: course-id, index: (+ start u2) })
    (map-get? course-certificates-index { course-id: course-id, index: (+ start u3) })
    (map-get? course-certificates-index { course-id: course-id, index: (+ start u4) })
  )
)

;; Get status certificate count
(define-read-only (get-status-certificate-count (status uint))
  (get-or-zero-uint (map-get? status-certificate-count status))
)

;; Get certificates by status (paginated)
(define-read-only (get-status-certificates (status uint) (offset uint) (limit uint))
  (let
    (
      (count (get-status-certificate-count status))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-status-certs-range status offset actual-limit)
    })
  )
)

;; Helper to get range of status certificates
(define-private (get-status-certs-range (status uint) (start uint) (limit uint))
  (list
    (map-get? status-certificates-index { status: status, index: start })
    (map-get? status-certificates-index { status: status, index: (+ start u1) })
    (map-get? status-certificates-index { status: status, index: (+ start u2) })
    (map-get? status-certificates-index { status: status, index: (+ start u3) })
    (map-get? status-certificates-index { status: status, index: (+ start u4) })
  )
)

;; Get holder certificates by status (composite query)
(define-read-only (get-holder-certificates-by-status
    (holder principal)
    (status uint)
    (offset uint)
    (limit uint)
  )
  (let
    (
      (key { holder: holder, status: status })
      (count (get-or-zero-uint (map-get? holder-status-count key)))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-holder-status-range holder status offset actual-limit)
    })
  )
)

;; Helper for holder-status range
(define-private (get-holder-status-range
    (holder principal)
    (status uint)
    (start uint)
    (limit uint)
  )
  (list
    (map-get? holder-status-index { holder: holder, status: status, index: start })
    (map-get? holder-status-index { holder: holder, status: status, index: (+ start u1) })
    (map-get? holder-status-index { holder: holder, status: status, index: (+ start u2) })
    (map-get? holder-status-index { holder: holder, status: status, index: (+ start u3) })
    (map-get? holder-status-index { holder: holder, status: status, index: (+ start u4) })
  )
)

;; Get issuer certificates by course (composite query)
(define-read-only (get-issuer-certificates-by-course
    (issuer principal)
    (course-id (string-ascii 64))
    (offset uint)
    (limit uint)
  )
  (let
    (
      (key { issuer: issuer, course-id: course-id })
      (count (get-or-zero-uint (map-get? issuer-course-count key)))
      (actual-limit (if (> limit MAX-PAGE-SIZE) MAX-PAGE-SIZE limit))
    )
    (ok {
      total: count,
      offset: offset,
      limit: actual-limit,
      results: (get-issuer-course-range issuer course-id offset actual-limit)
    })
  )
)

;; Helper for issuer-course range
(define-private (get-issuer-course-range
    (issuer principal)
    (course-id (string-ascii 64))
    (start uint)
    (limit uint)
  )
  (list
    (map-get? issuer-course-index { issuer: issuer, course-id: course-id, index: start })
    (map-get? issuer-course-index { issuer: issuer, course-id: course-id, index: (+ start u1) })
    (map-get? issuer-course-index { issuer: issuer, course-id: course-id, index: (+ start u2) })
    (map-get? issuer-course-index { issuer: issuer, course-id: course-id, index: (+ start u3) })
    (map-get? issuer-course-index { issuer: issuer, course-id: course-id, index: (+ start u4) })
  )
)

;; Get statistics summary
(define-read-only (get-statistics)
  (ok {
    total-certificates: (var-get total-indexed-certificates),
    valid-count: (get-status-certificate-count STATUS-VALID),
    expired-count: (get-status-certificate-count STATUS-EXPIRED),
    revoked-count: (get-status-certificate-count STATUS-REVOKED),
    superseded-count: (get-status-certificate-count STATUS-SUPERSEDED)
  })
)

