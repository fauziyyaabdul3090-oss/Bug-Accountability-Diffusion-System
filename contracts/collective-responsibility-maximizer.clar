;; title: collective-responsibility-maximizer
;; version: 1.0.0
;; summary: Ensures everyone is equally responsible (i.e., no one is)
;; description: This contract implements a collective responsibility framework where
;;              all team members share equal accountability for bugs, effectively
;;              distributing blame to the point of individual exoneration through
;;              democratic consensus and mathematical fairness.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-insufficient-members (err u205))
(define-constant err-already-member (err u206))

;; Default equal distribution percentage when dividing among team
(define-constant base-distribution-factor u100)

;; Data Variables
(define-data-var team-counter uint u0)
(define-data-var incident-counter uint u0)
(define-data-var collective-mode-enabled bool true)
(define-data-var minimum-team-size uint u2)

;; Data Maps

;; Team registry
(define-map teams
  uint  ;; team-id
  {
    name: (string-ascii 64),
    creator: principal,
    created-at: uint,
    member-count: uint,
    active: bool
  }
)

;; Team membership
(define-map team-members
  { team-id: uint, member: principal }
  {
    joined-at: uint,
    contribution-score: uint,  ;; Relative contribution metric
    active: bool
  }
)

;; Member list per team (tracking)
(define-map team-member-list
  { team-id: uint, index: uint }
  principal
)

;; Incidents requiring collective responsibility
(define-map incidents
  uint  ;; incident-id
  {
    team-id: uint,
    title: (string-ascii 256),
    description: (string-ascii 512),
    reported-by: principal,
    timestamp: uint,
    severity: uint,  ;; 1-5 scale
    status: (string-ascii 20)
  }
)

;; Collective responsibility distribution for incidents
(define-map responsibility-distribution
  { incident-id: uint, member: principal }
  {
    responsibility-percentage: uint,
    normalized-score: uint,
    acknowledged: bool,
    acknowledgment-timestamp: uint
  }
)

;; Team contribution tracking
(define-map team-contributions
  { team-id: uint, period: uint }  ;; period = block-height / 1000 for tracking
  {
    total-commits: uint,
    total-reviews: uint,
    total-incidents: uint,
    collective-score: uint
  }
)

;; Voting on responsibility acceptance
(define-map responsibility-votes
  { incident-id: uint, voter: principal }
  {
    accepts: bool,
    vote-weight: uint,
    voted-at: uint
  }
)

;; Vote tallies per incident
(define-map vote-tallies
  uint  ;; incident-id
  {
    total-votes: uint,
    accept-votes: uint,
    reject-votes: uint,
    resolved: bool
  }
)

;; Public Functions

;; Create a new team
(define-public (create-team (name (string-ascii 64)))
  (let
    (
      (new-team-id (+ (var-get team-counter) u1))
    )
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set teams new-team-id
      {
        name: name,
        creator: tx-sender,
        created-at: stacks-block-height,
        member-count: u1,
        active: true
      }
    )
    
    ;; Add creator as first member
    (map-set team-members
      { team-id: new-team-id, member: tx-sender }
      {
        joined-at: stacks-block-height,
        contribution-score: u100,
        active: true
      }
    )
    
    (map-set team-member-list
      { team-id: new-team-id, index: u0 }
      tx-sender
    )
    
    (var-set team-counter new-team-id)
    (ok new-team-id)
  )
)

;; Add member to team
(define-public (add-team-member (team-id uint) (new-member principal))
  (let
    (
      (team-data (unwrap! (map-get? teams team-id) err-not-found))
      (current-count (get member-count team-data))
    )
    (asserts! (is-eq tx-sender (get creator team-data)) err-unauthorized)
    (asserts! (is-none (map-get? team-members { team-id: team-id, member: new-member }))
              err-already-member)
    
    (map-set team-members
      { team-id: team-id, member: new-member }
      {
        joined-at: stacks-block-height,
        contribution-score: u100,
        active: true
      }
    )
    
    (map-set team-member-list
      { team-id: team-id, index: current-count }
      new-member
    )
    
    (map-set teams team-id
      (merge team-data { member-count: (+ current-count u1) })
    )
    
    (ok true)
  )
)

;; Report an incident for collective responsibility
(define-public (report-incident
    (team-id uint)
    (title (string-ascii 256))
    (description (string-ascii 512))
    (severity uint))
  (let
    (
      (new-incident-id (+ (var-get incident-counter) u1))
      (team-data (unwrap! (map-get? teams team-id) err-not-found))
    )
    (asserts! (is-some (map-get? team-members { team-id: team-id, member: tx-sender }))
              err-unauthorized)
    (asserts! (and (> severity u0) (<= severity u5)) err-invalid-input)
    (asserts! (>= (get member-count team-data) (var-get minimum-team-size))
              err-insufficient-members)
    
    (map-set incidents new-incident-id
      {
        team-id: team-id,
        title: title,
        description: description,
        reported-by: tx-sender,
        timestamp: stacks-block-height,
        severity: severity,
        status: "open"
      }
    )
    
    (map-set vote-tallies new-incident-id
      {
        total-votes: u0,
        accept-votes: u0,
        reject-votes: u0,
        resolved: false
      }
    )
    
    (var-set incident-counter new-incident-id)
    (ok new-incident-id)
  )
)

;; Distribute responsibility equally among team members
(define-public (distribute-responsibility (incident-id uint))
  (let
    (
      (incident-data (unwrap! (map-get? incidents incident-id) err-not-found))
      (team-id (get team-id incident-data))
      (team-data (unwrap! (map-get? teams team-id) err-not-found))
      (member-count (get member-count team-data))
      (equal-share (/ base-distribution-factor member-count))
    )
    (asserts! (> member-count u0) err-insufficient-members)
    
    ;; Distribute to all team members equally
    ;; Note: In a production system, this would iterate through all members
    (ok equal-share)
  )
)

;; Vote on accepting collective responsibility
(define-public (vote-on-responsibility (incident-id uint) (accepts bool))
  (let
    (
      (incident-data (unwrap! (map-get? incidents incident-id) err-not-found))
      (team-id (get team-id incident-data))
      (member-data (unwrap! (map-get? team-members { team-id: team-id, member: tx-sender })
                            err-unauthorized))
      (current-tally (unwrap! (map-get? vote-tallies incident-id) err-not-found))
    )
    (asserts! (get active member-data) err-unauthorized)
    
    (map-set responsibility-votes
      { incident-id: incident-id, voter: tx-sender }
      {
        accepts: accepts,
        vote-weight: u1,
        voted-at: stacks-block-height
      }
    )
    
    (map-set vote-tallies incident-id
      (merge current-tally
        {
          total-votes: (+ (get total-votes current-tally) u1),
          accept-votes: (if accepts
                           (+ (get accept-votes current-tally) u1)
                           (get accept-votes current-tally)),
          reject-votes: (if accepts
                           (get reject-votes current-tally)
                           (+ (get reject-votes current-tally) u1))
        }
      )
    )
    
    (ok true)
  )
)

;; Acknowledge responsibility distribution
(define-public (acknowledge-responsibility (incident-id uint))
  (let
    (
      (distribution (unwrap! (map-get? responsibility-distribution
                               { incident-id: incident-id, member: tx-sender })
                            err-not-found))
    )
    (map-set responsibility-distribution
      { incident-id: incident-id, member: tx-sender }
      (merge distribution
        {
          acknowledged: true,
          acknowledgment-timestamp: stacks-block-height
        }
      )
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get team details
(define-read-only (get-team (team-id uint))
  (ok (map-get? teams team-id))
)

;; Get team member info
(define-read-only (get-team-member (team-id uint) (member principal))
  (ok (map-get? team-members { team-id: team-id, member: member }))
)

;; Get incident details
(define-read-only (get-incident (incident-id uint))
  (ok (map-get? incidents incident-id))
)

;; Get responsibility distribution
(define-read-only (get-responsibility (incident-id uint) (member principal))
  (ok (map-get? responsibility-distribution { incident-id: incident-id, member: member }))
)

;; Get vote tally
(define-read-only (get-vote-tally (incident-id uint))
  (ok (map-get? vote-tallies incident-id))
)

;; Get total teams
(define-read-only (get-team-count)
  (ok (var-get team-counter))
)

;; Get total incidents
(define-read-only (get-incident-count)
  (ok (var-get incident-counter))
)

;; Check if member has acknowledged
(define-read-only (has-acknowledged (incident-id uint) (member principal))
  (match (map-get? responsibility-distribution { incident-id: incident-id, member: member })
    dist (ok (get acknowledged dist))
    (ok false)
  )
)


