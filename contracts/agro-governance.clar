;; AgroDAO Governance Contract
;; Manages member registration, proposal creation, voting, and governance execution

;; Define contract errors
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-MEMBER-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-MEMBER (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u103))
(define-constant ERR-VOTING-ENDED (err u104))
(define-constant ERR-VOTING-ACTIVE (err u105))
(define-constant ERR-ALREADY-VOTED (err u106))
(define-constant ERR-INSUFFICIENT-VOTES (err u107))
(define-constant ERR-PROPOSAL-NOT-PASSED (err u108))
(define-constant ERR-PROPOSAL-ALREADY-EXECUTED (err u109))
(define-constant ERR-INVALID-VOTING-PERIOD (err u110))

;; Define contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Define minimum voting period (144 blocks = ~24 hours)
(define-constant MIN-VOTING-PERIOD u144)

;; Define member data structure
(define-map members
  { member: principal }
  {
    name: (string-ascii 50),
    farm-name: (string-ascii 100),
    join-block: uint,
    is-active: bool,
    votes-cast: uint,
    proposals-created: uint
  }
)

;; Define proposal data structure
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    votes-for: uint,
    votes-against: uint,
    voting-end-block: uint,
    is-executed: bool,
    created-at: uint
  }
)

;; Define voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; Track total members and proposals
(define-data-var total-members uint u0)
(define-data-var total-proposals uint u0)
(define-data-var founder principal tx-sender)

;; Initialize contract with founder as first member
(begin
  (map-set members
    { member: tx-sender }
    {
      name: "Founder",
      farm-name: "AgroDAO Foundation",
      join-block: u1,
      is-active: true,
      votes-cast: u0,
      proposals-created: u0
    }
  )
  (var-set total-members u1)
)

;; Public function: Register as a cooperative member
(define-public (register-member (name (string-ascii 50)) (farm-name (string-ascii 100)))
  (let ((member tx-sender))
    (asserts! (is-none (map-get? members { member: member })) ERR-ALREADY-MEMBER)
    (map-set members
      { member: member }
      {
        name: name,
        farm-name: farm-name,
        join-block: stacks-block-height,
        is-active: true,
        votes-cast: u0,
        proposals-created: u0
      }
    )
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

;; Public function: Create a governance proposal
(define-public (create-proposal (title (string-ascii 100)) (description (string-ascii 500)) (voting-period uint))
  (let 
    (
      (proposer tx-sender)
      (proposal-id (+ (var-get total-proposals) u1))
      (member-data (unwrap! (map-get? members { member: proposer }) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (get is-active member-data) ERR-NOT-AUTHORIZED)
    (asserts! (>= voting-period MIN-VOTING-PERIOD) ERR-INVALID-VOTING-PERIOD)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer: proposer,
        title: title,
        description: description,
        votes-for: u0,
        votes-against: u0,
        voting-end-block: (+ stacks-block-height voting-period),
        is-executed: false,
        created-at: stacks-block-height
      }
    )
    
    ;; Update proposer's proposal count
    (map-set members
      { member: proposer }
      (merge member-data { proposals-created: (+ (get proposals-created member-data) u1) })
    )
    
    (var-set total-proposals proposal-id)
    (ok proposal-id)
  )
)

;; Public function: Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let 
    (
      (voter tx-sender)
      (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (member-data (unwrap! (map-get? members { member: voter }) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (get is-active member-data) ERR-NOT-AUTHORIZED)
    (asserts! (<= stacks-block-height (get voting-end-block proposal-data)) ERR-VOTING-ENDED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: voter })) ERR-ALREADY-VOTED)
    
    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: voter }
      { vote: vote, voted-at: stacks-block-height }
    )
    
    ;; Update proposal vote counts
    (if vote
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-data { votes-for: (+ (get votes-for proposal-data) u1) })
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-data { votes-against: (+ (get votes-against proposal-data) u1) })
      )
    )
    
    ;; Update member's vote count
    (map-set members
      { member: voter }
      (merge member-data { votes-cast: (+ (get votes-cast member-data) u1) })
    )
    
    (ok true)
  )
)

;; Public function: Execute a passed proposal
(define-public (execute-proposal (proposal-id uint))
  (let 
    (
      (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (executor tx-sender)
      (member-data (unwrap! (map-get? members { member: executor }) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (get is-active member-data) ERR-NOT-AUTHORIZED)
    (asserts! (> stacks-block-height (get voting-end-block proposal-data)) ERR-VOTING-ACTIVE)
    (asserts! (not (get is-executed proposal-data)) ERR-PROPOSAL-ALREADY-EXECUTED)
    (asserts! (> (get votes-for proposal-data) (get votes-against proposal-data)) ERR-PROPOSAL-NOT-PASSED)
    
    ;; Mark proposal as executed
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal-data { is-executed: true })
    )
    
    (ok true)
  )
)

;; Public function: Deactivate a member (only by contract owner or member themselves)
(define-public (deactivate-member (member principal))
  (let 
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members { member: member }) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (or (is-eq caller CONTRACT-OWNER) (is-eq caller member)) ERR-NOT-AUTHORIZED)
    
    (map-set members
      { member: member }
      (merge member-data { is-active: false })
    )
    
    (ok true)
  )
)

;; Public function: Reactivate a member (only by contract owner)
(define-public (reactivate-member (member principal))
  (let 
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members { member: member }) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (is-eq caller CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set members
      { member: member }
      (merge member-data { is-active: true })
    )
    
    (ok true)
  )
)

;; Read-only function: Get member information
(define-read-only (get-member-info (member principal))
  (map-get? members { member: member })
)

;; Read-only function: Get proposal information
(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Read-only function: Get vote information
(define-read-only (get-vote-info (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Read-only function: Check if member is active
(define-read-only (is-member-active (member principal))
  (match (map-get? members { member: member })
    member-data (get is-active member-data)
    false
  )
)

;; Read-only function: Get total members
(define-read-only (get-total-members)
  (var-get total-members)
)

;; Read-only function: Get total proposals
(define-read-only (get-total-proposals)
  (var-get total-proposals)
)

;; Read-only function: Check if proposal has passed
(define-read-only (has-proposal-passed (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-data
      (and 
        (> stacks-block-height (get voting-end-block proposal-data))
        (> (get votes-for proposal-data) (get votes-against proposal-data))
      )
    false
  )
)

;; Read-only function: Get voting statistics for a proposal
(define-read-only (get-voting-stats (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-data
      (some {
        votes-for: (get votes-for proposal-data),
        votes-against: (get votes-against proposal-data),
        total-votes: (+ (get votes-for proposal-data) (get votes-against proposal-data)),
        voting-end-block: (get voting-end-block proposal-data),
        is-active: (<= stacks-block-height (get voting-end-block proposal-data))
      })
    none
  )
)

;; title: agro-governance
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

