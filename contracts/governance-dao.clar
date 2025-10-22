;; governance-dao
;; Controls issuer allowlist, policy changes, and auditor/regulator access

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-NOT-MEMBER (err u401))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u402))
(define-constant ERR-ALREADY-VOTED (err u403))
(define-constant ERR-VOTING-ENDED (err u404))
(define-constant ERR-VOTING-NOT-ENDED (err u405))
(define-constant ERR-PROPOSAL-ALREADY-EXECUTED (err u406))
(define-constant ERR-QUORUM-NOT-MET (err u407))
(define-constant ERR-INVALID-ROLE (err u408))

;; Proposal types
(define-constant PROPOSAL-TYPE-ADD-ISSUER u1)
(define-constant PROPOSAL-TYPE-REMOVE-ISSUER u2)
(define-constant PROPOSAL-TYPE-ADD-AUDITOR u3)
(define-constant PROPOSAL-TYPE-REMOVE-AUDITOR u4)
(define-constant PROPOSAL-TYPE-UPDATE-POLICY u5)
(define-constant PROPOSAL-TYPE-ADD-MEMBER u6)
(define-constant PROPOSAL-TYPE-REMOVE-MEMBER u7)

;; Role constants
(define-constant ROLE-ISSUER u1)
(define-constant ROLE-AUDITOR u2)
(define-constant ROLE-REGULATOR u3)
(define-constant ROLE-DAO-MEMBER u4)

;; Governance parameters
(define-constant VOTING-PERIOD u1440) ;; ~10 days in blocks (assuming 10 min blocks)
(define-constant QUORUM-THRESHOLD u60) ;; 60% quorum required

;; Data Variables
(define-data-var dao-admin principal CONTRACT-OWNER)
(define-data-var next-proposal-id uint u1)
(define-data-var total-dao-members uint u1) ;; Start with 1 (contract owner)
(define-data-var min-quorum-percentage uint QUORUM-THRESHOLD)
(define-data-var voting-period-blocks uint VOTING-PERIOD)

;; Data Maps

;; DAO Members
(define-map dao-members principal bool)

;; Role assignments
(define-map role-assignments
  { principal: principal, role: uint }
  { active: bool, assigned-at: uint, assigned-by: principal }
)

;; Issuer allowlist (managed by DAO)
(define-map authorized-issuers principal
  { active: bool, added-at: uint, added-by: principal }
)

;; Auditor registry
(define-map authorized-auditors principal
  { active: bool, added-at: uint, access-level: uint }
)

;; Regulator registry
(define-map authorized-regulators principal
  { active: bool, added-at: uint, jurisdiction: (string-ascii 64) }
)

;; Proposals
(define-map proposals uint
  {
    proposer: principal,
    proposal-type: uint,
    target-principal: principal,
    description: (string-ascii 256),
    metadata: (optional (string-ascii 256)),
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    passed: bool
  }
)

;; Vote records
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; Policy settings
(define-map policy-settings (string-ascii 64)
  { value: uint, updated-at: uint, updated-by: principal }
)

;; Private Functions

;; Check if caller is DAO admin
(define-private (is-admin (caller principal))
  (is-eq caller (var-get dao-admin))
)

;; Check if caller is DAO member
(define-private (is-dao-member (caller principal))
  (default-to false (map-get? dao-members caller))
)

;; Check if principal has specific role
(define-private (has-role (principal-to-check principal) (role uint))
  (match (map-get? role-assignments { principal: principal-to-check, role: role })
    assignment (get active assignment)
    false
  )
)

;; Calculate quorum requirement
(define-private (calculate-quorum)
  (let
    (
      (total-members (var-get total-dao-members))
      (quorum-pct (var-get min-quorum-percentage))
    )
    (/ (* total-members quorum-pct) u100)
  )
)

;; Check if proposal has met quorum
(define-private (has-met-quorum (votes-for uint) (votes-against uint))
  (let
    (
      (total-votes (+ votes-for votes-against))
      (required-quorum (calculate-quorum))
    )
    (>= total-votes required-quorum)
  )
)

;; Public Functions

;; Initialize DAO with contract owner as first member
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set dao-members CONTRACT-OWNER true)
    (map-set role-assignments
      { principal: CONTRACT-OWNER, role: ROLE-DAO-MEMBER }
      { active: true, assigned-at: stacks-block-height, assigned-by: CONTRACT-OWNER }
    )
    (ok true)
  )
)

;; DAO Member Management

;; Add DAO member (requires admin or proposal)
(define-public (add-dao-member (new-member principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set dao-members new-member true)
    (map-set role-assignments
      { principal: new-member, role: ROLE-DAO-MEMBER }
      { active: true, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (var-set total-dao-members (+ (var-get total-dao-members) u1))
    (ok true)
  )
)

;; Remove DAO member
(define-public (remove-dao-member (member principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-delete dao-members member)
    (map-set role-assignments
      { principal: member, role: ROLE-DAO-MEMBER }
      { active: false, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (var-set total-dao-members (- (var-get total-dao-members) u1))
    (ok true)
  )
)

;; Role Management

;; Add issuer to allowlist
(define-public (add-issuer (issuer principal))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-issuers issuer
      { active: true, added-at: stacks-block-height, added-by: tx-sender }
    )
    (map-set role-assignments
      { principal: issuer, role: ROLE-ISSUER }
      { active: true, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (ok true)
  )
)

;; Remove issuer from allowlist
(define-public (remove-issuer (issuer principal))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-issuers issuer
      { active: false, added-at: stacks-block-height, added-by: tx-sender }
    )
    (map-set role-assignments
      { principal: issuer, role: ROLE-ISSUER }
      { active: false, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (ok true)
  )
)

;; Add auditor
(define-public (add-auditor (auditor principal) (access-level uint))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-auditors auditor
      { active: true, added-at: stacks-block-height, access-level: access-level }
    )
    (map-set role-assignments
      { principal: auditor, role: ROLE-AUDITOR }
      { active: true, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (ok true)
  )
)

;; Remove auditor
(define-public (remove-auditor (auditor principal))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-auditors auditor
      { active: false, added-at: stacks-block-height, access-level: u0 }
    )
    (map-set role-assignments
      { principal: auditor, role: ROLE-AUDITOR }
      { active: false, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (ok true)
  )
)

;; Add regulator
(define-public (add-regulator (regulator principal) (jurisdiction (string-ascii 64)))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-regulators regulator
      { active: true, added-at: stacks-block-height, jurisdiction: jurisdiction }
    )
    (map-set role-assignments
      { principal: regulator, role: ROLE-REGULATOR }
      { active: true, assigned-at: stacks-block-height, assigned-by: tx-sender }
    )
    (ok true)
  )
)

;; Proposal System

;; Create proposal
(define-public (create-proposal
    (proposal-type uint)
    (target-principal principal)
    (description (string-ascii 256))
    (metadata (optional (string-ascii 256)))
  )
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (end-block (+ stacks-block-height (var-get voting-period-blocks)))
    )
    (asserts! (is-dao-member tx-sender) ERR-NOT-MEMBER)
    
    (map-set proposals proposal-id
      {
        proposer: tx-sender,
        proposal-type: proposal-type,
        target-principal: target-principal,
        description: description,
        metadata: metadata,
        votes-for: u0,
        votes-against: u0,
        start-block: stacks-block-height,
        end-block: end-block,
        executed: false,
        passed: false
      }
    )
    
    (var-set next-proposal-id (+ proposal-id u1))
    
    (ok proposal-id)
  )
)

;; Vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
      (vote-key { proposal-id: proposal-id, voter: tx-sender })
    )
    (asserts! (is-dao-member tx-sender) ERR-NOT-MEMBER)
    (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR-VOTING-ENDED)
    
    ;; Record vote
    (map-set votes vote-key
      { vote: vote-for, voted-at: stacks-block-height }
    )
    
    ;; Update proposal vote counts
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
      )
      (map-set proposals proposal-id
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    
    (ok true)
  )
)

;; Execute proposal
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts! (>= stacks-block-height (get end-block proposal)) ERR-VOTING-NOT-ENDED)
    (asserts! (not (get executed proposal)) ERR-PROPOSAL-ALREADY-EXECUTED)
    
    (let
      (
        (votes-for (get votes-for proposal))
        (votes-against (get votes-against proposal))
        (quorum-met (has-met-quorum votes-for votes-against))
        (passed (and quorum-met (> votes-for votes-against)))
      )
      (asserts! quorum-met ERR-QUORUM-NOT-MET)
      
      ;; Mark proposal as executed
      (map-set proposals proposal-id
        (merge proposal { executed: true, passed: passed })
      )
      
      (ok passed)
    )
  )
)

;; Policy Management

;; Set policy value
(define-public (set-policy (policy-key (string-ascii 64)) (value uint))
  (begin
    (asserts! (or (is-admin tx-sender) (is-dao-member tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set policy-settings policy-key
      { value: value, updated-at: stacks-block-height, updated-by: tx-sender }
    )
    (ok true)
  )
)

;; Update governance parameters
(define-public (update-quorum-threshold (new-threshold uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set min-quorum-percentage new-threshold)
    (ok true)
  )
)

(define-public (update-voting-period (new-period uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set voting-period-blocks new-period)
    (ok true)
  )
)

;; Transfer admin
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set dao-admin new-admin)
    (ok true)
  )
)

;; Read-only Functions

;; Check if principal is DAO member
(define-read-only (is-member (principal-to-check principal))
  (default-to false (map-get? dao-members principal-to-check))
)

;; Check if issuer is authorized
(define-read-only (is-issuer-authorized (issuer principal))
  (match (map-get? authorized-issuers issuer)
    issuer-info (get active issuer-info)
    false
  )
)

;; Check if auditor is authorized
(define-read-only (is-auditor-authorized (auditor principal))
  (match (map-get? authorized-auditors auditor)
    auditor-info (get active auditor-info)
    false
  )
)

;; Check if regulator is authorized
(define-read-only (is-regulator-authorized (regulator principal))
  (match (map-get? authorized-regulators regulator)
    regulator-info (get active regulator-info)
    false
  )
)

;; Get role assignment
(define-read-only (get-role-assignment (principal-to-check principal) (role uint))
  (map-get? role-assignments { principal: principal-to-check, role: role })
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get vote record
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get policy value
(define-read-only (get-policy (policy-key (string-ascii 64)))
  (map-get? policy-settings policy-key)
)

;; Get governance parameters
(define-read-only (get-governance-params)
  (ok {
    total-members: (var-get total-dao-members),
    quorum-threshold: (var-get min-quorum-percentage),
    voting-period: (var-get voting-period-blocks),
    next-proposal-id: (var-get next-proposal-id)
  })
)

;; Get DAO admin
(define-read-only (get-dao-admin)
  (var-get dao-admin)
)

