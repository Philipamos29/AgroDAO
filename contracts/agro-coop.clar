;; AgroDAO Cooperative Contract
;; Manages cooperative resources, harvest recording, profit distribution, and equipment sharing

;; Define contract errors
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-MEMBER-NOT-FOUND (err u201))
(define-constant ERR-RESOURCE-NOT-FOUND (err u202))
(define-constant ERR-EQUIPMENT-NOT-FOUND (err u203))
(define-constant ERR-EQUIPMENT-UNAVAILABLE (err u204))
(define-constant ERR-INSUFFICIENT-BALANCE (err u205))
(define-constant ERR-INVALID-AMOUNT (err u206))
(define-constant ERR-HARVEST-NOT-FOUND (err u207))
(define-constant ERR-ALREADY-REQUESTED (err u208))
(define-constant ERR-REQUEST-NOT-FOUND (err u209))
(define-constant ERR-DISTRIBUTION-FAILED (err u210))

;; Define contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Define cooperative treasury principal
(define-constant COOP-TREASURY (as-contract tx-sender))

;; Define member contributions structure
(define-map member-contributions
  { member: principal }
  {
    total-harvests: uint,
    total-value: uint,
    last-harvest-block: uint,
    profit-share-earned: uint,
    equipment-requests: uint
  }
)

;; Define harvest records
(define-map harvest-records
  { harvest-id: uint }
  {
    member: principal,
    quantity: uint,
    crop-type: (string-ascii 50),
    quality-grade: (string-ascii 20),
    harvest-date: uint,
    estimated-value: uint,
    is-verified: bool
  }
)

;; Define cooperative resources
(define-map coop-resources
  { resource-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    total-quantity: uint,
    available-quantity: uint,
    unit-cost: uint,
    added-by: principal,
    added-at: uint
  }
)

;; Define equipment structure
(define-map equipment
  { equipment-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    is-available: bool,
    current-user: (optional principal),
    rental-cost-per-day: uint,
    maintenance-due: uint,
    added-by: principal
  }
)

;; Define equipment requests
(define-map equipment-requests
  { request-id: uint }
  {
    requester: principal,
    equipment-id: uint,
    start-date: uint,
    duration: uint,
    status: (string-ascii 20),
    requested-at: uint
  }
)

;; Define profit distribution records
(define-map profit-distributions
  { distribution-id: uint }
  {
    total-profit: uint,
    distribution-date: uint,
    total-contributions: uint,
    members-count: uint,
    distributed-by: principal
  }
)

;; Track counters
(define-data-var harvest-counter uint u0)
(define-data-var resource-counter uint u0)
(define-data-var equipment-counter uint u0)
(define-data-var request-counter uint u0)
(define-data-var distribution-counter uint u0)

;; Track cooperative statistics
(define-data-var total-coop-value uint u0)
(define-data-var total-members-contributed uint u0)
(define-data-var total-profits-distributed uint u0)

;; Initialize contract with basic equipment and resources
(begin
  ;; Add initial farming equipment
  (map-set equipment
    { equipment-id: u1 }
    {
      name: "Community Tractor",
      category: "Heavy Equipment",
      is-available: true,
      current-user: none,
      rental-cost-per-day: u50,
      maintenance-due: u8641, ;; ~60 days from block 1
      added-by: tx-sender
    }
  )
  (var-set equipment-counter u1)
  
  ;; Add initial resource
  (map-set coop-resources
    { resource-id: u1 }
    {
      name: "Organic Seeds",
      category: "Seeds",
      total-quantity: u1000,
      available-quantity: u1000,
      unit-cost: u5,
      added-by: tx-sender,
      added-at: u1
    }
  )
  (var-set resource-counter u1)
)

;; Public function: Record harvest contribution
(define-public (record-harvest (quantity uint) (crop-type (string-ascii 50)) (quality-grade (string-ascii 20)) (estimated-value uint))
  (let 
    (
      (member tx-sender)
      (harvest-id (+ (var-get harvest-counter) u1))
      (current-contributions (default-to 
        { total-harvests: u0, total-value: u0, last-harvest-block: u0, profit-share-earned: u0, equipment-requests: u0 }
        (map-get? member-contributions { member: member })
      ))
    )
    (asserts! (> quantity u0) ERR-INVALID-AMOUNT)
    (asserts! (> estimated-value u0) ERR-INVALID-AMOUNT)
    
    ;; Record the harvest
    (map-set harvest-records
      { harvest-id: harvest-id }
      {
        member: member,
        quantity: quantity,
        crop-type: crop-type,
        quality-grade: quality-grade,
        harvest-date: stacks-block-height,
        estimated-value: estimated-value,
        is-verified: false
      }
    )
    
    ;; Update member contributions
    (map-set member-contributions
      { member: member }
      {
        total-harvests: (+ (get total-harvests current-contributions) u1),
        total-value: (+ (get total-value current-contributions) estimated-value),
        last-harvest-block: stacks-block-height,
        profit-share-earned: (get profit-share-earned current-contributions),
        equipment-requests: (get equipment-requests current-contributions)
      }
    )
    
    ;; Update global statistics
    (var-set harvest-counter harvest-id)
    (var-set total-coop-value (+ (var-get total-coop-value) estimated-value))
    
    (ok harvest-id)
  )
)

;; Public function: Verify harvest (only by contract owner)
(define-public (verify-harvest (harvest-id uint))
  (let 
    (
      (harvest-data (unwrap! (map-get? harvest-records { harvest-id: harvest-id }) ERR-HARVEST-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set harvest-records
      { harvest-id: harvest-id }
      (merge harvest-data { is-verified: true })
    )
    
    (ok true)
  )
)

;; Public function: Add cooperative resource
(define-public (add-resource (name (string-ascii 100)) (category (string-ascii 50)) (quantity uint) (unit-cost uint))
  (let 
    (
      (resource-id (+ (var-get resource-counter) u1))
      (member tx-sender)
    )
    (asserts! (> quantity u0) ERR-INVALID-AMOUNT)
    (asserts! (> unit-cost u0) ERR-INVALID-AMOUNT)
    
    (map-set coop-resources
      { resource-id: resource-id }
      {
        name: name,
        category: category,
        total-quantity: quantity,
        available-quantity: quantity,
        unit-cost: unit-cost,
        added-by: member,
        added-at: stacks-block-height
      }
    )
    
    (var-set resource-counter resource-id)
    (ok resource-id)
  )
)

;; Public function: Request resource allocation
(define-public (request-resource (resource-id uint) (requested-quantity uint))
  (let 
    (
      (member tx-sender)
      (resource-data (unwrap! (map-get? coop-resources { resource-id: resource-id }) ERR-RESOURCE-NOT-FOUND))
    )
    (asserts! (> requested-quantity u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (get available-quantity resource-data) requested-quantity) ERR-INSUFFICIENT-BALANCE)
    
    ;; Update resource availability
    (map-set coop-resources
      { resource-id: resource-id }
      (merge resource-data { available-quantity: (- (get available-quantity resource-data) requested-quantity) })
    )
    
    (ok true)
  )
)

;; Public function: Add equipment to cooperative
(define-public (add-equipment (name (string-ascii 100)) (category (string-ascii 50)) (rental-cost-per-day uint))
  (let 
    (
      (equipment-id (+ (var-get equipment-counter) u1))
      (member tx-sender)
    )
    (asserts! (> rental-cost-per-day u0) ERR-INVALID-AMOUNT)
    
    (map-set equipment
      { equipment-id: equipment-id }
      {
        name: name,
        category: category,
        is-available: true,
        current-user: none,
        rental-cost-per-day: rental-cost-per-day,
        maintenance-due: (+ stacks-block-height u8640), ;; ~60 days
        added-by: member
      }
    )
    
    (var-set equipment-counter equipment-id)
    (ok equipment-id)
  )
)

;; Public function: Request equipment usage
(define-public (request-equipment (equipment-id uint) (duration uint))
  (let 
    (
      (member tx-sender)
      (request-id (+ (var-get request-counter) u1))
      (equipment-data (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR-EQUIPMENT-NOT-FOUND))
      (current-contributions (default-to 
        { total-harvests: u0, total-value: u0, last-harvest-block: u0, profit-share-earned: u0, equipment-requests: u0 }
        (map-get? member-contributions { member: member })
      ))
    )
    (asserts! (get is-available equipment-data) ERR-EQUIPMENT-UNAVAILABLE)
    (asserts! (> duration u0) ERR-INVALID-AMOUNT)
    
    ;; Create equipment request
    (map-set equipment-requests
      { request-id: request-id }
      {
        requester: member,
        equipment-id: equipment-id,
        start-date: stacks-block-height,
        duration: duration,
        status: "Pending",
        requested-at: stacks-block-height
      }
    )
    
    ;; Update member's request count
    (map-set member-contributions
      { member: member }
      (merge current-contributions { equipment-requests: (+ (get equipment-requests current-contributions) u1) })
    )
    
    (var-set request-counter request-id)
    (ok request-id)
  )
)

;; Public function: Approve equipment request (only by contract owner)
(define-public (approve-equipment-request (request-id uint))
  (let 
    (
      (request-data (unwrap! (map-get? equipment-requests { request-id: request-id }) ERR-REQUEST-NOT-FOUND))
      (equipment-data (unwrap! (map-get? equipment { equipment-id: (get equipment-id request-data) }) ERR-EQUIPMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-available equipment-data) ERR-EQUIPMENT-UNAVAILABLE)
    
    ;; Update request status
    (map-set equipment-requests
      { request-id: request-id }
      (merge request-data { status: "Approved" })
    )
    
    ;; Update equipment availability
    (map-set equipment
      { equipment-id: (get equipment-id request-data) }
      (merge equipment-data { 
        is-available: false,
        current-user: (some (get requester request-data))
      })
    )
    
    (ok true)
  )
)

;; Public function: Return equipment
(define-public (return-equipment (equipment-id uint))
  (let 
    (
      (member tx-sender)
      (equipment-data (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR-EQUIPMENT-NOT-FOUND))
    )
    (asserts! (is-eq (unwrap! (get current-user equipment-data) ERR-NOT-AUTHORIZED) member) ERR-NOT-AUTHORIZED)
    
    ;; Return equipment to available status
    (map-set equipment
      { equipment-id: equipment-id }
      (merge equipment-data { 
        is-available: true,
        current-user: none
      })
    )
    
    (ok true)
  )
)

;; Public function: Distribute profits to members
(define-public (distribute-profits (total-profit uint))
  (let 
    (
      (distribution-id (+ (var-get distribution-counter) u1))
      (total-value (var-get total-coop-value))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> total-profit u0) ERR-INVALID-AMOUNT)
    (asserts! (> total-value u0) ERR-INVALID-AMOUNT)
    
    ;; Record the distribution
    (map-set profit-distributions
      { distribution-id: distribution-id }
      {
        total-profit: total-profit,
        distribution-date: stacks-block-height,
        total-contributions: total-value,
        members-count: (var-get total-members-contributed),
        distributed-by: tx-sender
      }
    )
    
    ;; Update global statistics
    (var-set distribution-counter distribution-id)
    (var-set total-profits-distributed (+ (var-get total-profits-distributed) total-profit))
    
    (ok distribution-id)
  )
)

;; Public function: Calculate member profit share
(define-public (calculate-member-share (member principal) (total-profit uint))
  (let 
    (
      (member-data (default-to 
        { total-harvests: u0, total-value: u0, last-harvest-block: u0, profit-share-earned: u0, equipment-requests: u0 }
        (map-get? member-contributions { member: member })
      ))
      (total-value (var-get total-coop-value))
      (member-contribution (get total-value member-data))
    )
    (asserts! (> total-profit u0) ERR-INVALID-AMOUNT)
    (asserts! (> total-value u0) ERR-INVALID-AMOUNT)
    
    (if (> member-contribution u0)
      (let ((profit-share (/ (* total-profit member-contribution) total-value)))
        ;; Update member's earned profit share
        (map-set member-contributions
          { member: member }
          (merge member-data { profit-share-earned: (+ (get profit-share-earned member-data) profit-share) })
        )
        (ok profit-share)
      )
      (ok u0)
    )
  )
)

;; Read-only function: Get member contribution info
(define-read-only (get-member-contributions (member principal))
  (map-get? member-contributions { member: member })
)

;; Read-only function: Get harvest record
(define-read-only (get-harvest-record (harvest-id uint))
  (map-get? harvest-records { harvest-id: harvest-id })
)

;; Read-only function: Get resource info
(define-read-only (get-resource-info (resource-id uint))
  (map-get? coop-resources { resource-id: resource-id })
)

;; Read-only function: Get equipment info
(define-read-only (get-equipment-info (equipment-id uint))
  (map-get? equipment { equipment-id: equipment-id })
)

;; Read-only function: Get equipment request info
(define-read-only (get-equipment-request (request-id uint))
  (map-get? equipment-requests { request-id: request-id })
)

;; Read-only function: Get profit distribution info
(define-read-only (get-profit-distribution (distribution-id uint))
  (map-get? profit-distributions { distribution-id: distribution-id })
)

;; Read-only function: Get cooperative statistics
(define-read-only (get-coop-stats)
  {
    total-coop-value: (var-get total-coop-value),
    total-harvests: (var-get harvest-counter),
    total-resources: (var-get resource-counter),
    total-equipment: (var-get equipment-counter),
    total-profits-distributed: (var-get total-profits-distributed)
  }
)

;; Read-only function: Check if equipment is available
(define-read-only (is-equipment-available (equipment-id uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equipment-data (get is-available equipment-data)
    false
  )
)

;; Read-only function: Get total counters
(define-read-only (get-counters)
  {
    harvest-counter: (var-get harvest-counter),
    resource-counter: (var-get resource-counter),
    equipment-counter: (var-get equipment-counter),
    request-counter: (var-get request-counter),
    distribution-counter: (var-get distribution-counter)
  }
)

;; title: agro-coop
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

