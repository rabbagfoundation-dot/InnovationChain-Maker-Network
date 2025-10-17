;; innovation-challenge-coordinator
;; Organize community problem-solving competitions, prototype development, and collaborative invention projects

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u1))
(define-constant ERR_CHALLENGE_NOT_FOUND (err u2))
(define-constant ERR_CHALLENGE_ALREADY_EXISTS (err u3))
(define-constant ERR_CHALLENGE_ENDED (err u4))
(define-constant ERR_CHALLENGE_NOT_STARTED (err u5))
(define-constant ERR_MAX_PARTICIPANTS_REACHED (err u6))
(define-constant ERR_ALREADY_REGISTERED (err u7))
(define-constant ERR_NOT_PARTICIPANT (err u8))
(define-constant ERR_SUBMISSION_NOT_FOUND (err u9))
(define-constant ERR_SUBMISSION_ALREADY_EXISTS (err u10))
(define-constant ERR_INVALID_TIME_PERIOD (err u11))
(define-constant ERR_INSUFFICIENT_REWARD_POOL (err u12))
(define-constant CONTRACT_OWNER tx-sender)

;; data maps and vars
(define-map challenges
  { challenge-id: uint }
  {
    title: (string-ascii 200),
    description: (string-ascii 1000),
    creator: principal,
    reward-pool: uint,
    start-date: uint,
    end-date: uint,
    max-participants: uint,
    current-participants: uint,
    status: (string-ascii 20),
    winner: (optional principal),
    created-at: uint
  }
)

(define-map participants
  { challenge-id: uint, user: principal }
  {
    registered-at: uint,
    team-name: (optional (string-ascii 100)),
    team-members: (list 5 principal),
    submission-count: uint
  }
)

(define-map submissions
  { submission-id: uint }
  {
    challenge-id: uint,
    participant: principal,
    title: (string-ascii 200),
    description: (string-ascii 1000),
    prototype-url: (optional (string-ascii 500)),
    documentation-url: (optional (string-ascii 500)),
    submitted-at: uint,
    votes: uint,
    status: (string-ascii 20)
  }
)

(define-map milestones
  { milestone-id: uint }
  {
    challenge-id: uint,
    participant: principal,
    milestone-number: uint,
    description: (string-ascii 500),
    completed-at: (optional uint),
    verified-by: (optional principal),
    status: (string-ascii 20)
  }
)

(define-map votes
  { submission-id: uint, voter: principal }
  {
    vote-weight: uint,
    voted-at: uint
  }
)

(define-map collaboration-requests
  { request-id: uint }
  {
    from-user: principal,
    to-user: principal,
    challenge-id: uint,
    message: (string-ascii 500),
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-data-var next-challenge-id uint u1)
(define-data-var next-submission-id uint u1)
(define-data-var next-milestone-id uint u1)
(define-data-var next-request-id uint u1)

;; private functions
(define-private (is-challenge-creator (challenge-id uint) (user principal))
  (match (map-get? challenges { challenge-id: challenge-id })
    challenge-data (is-eq (get creator challenge-data) user)
    false
  )
)

(define-private (is-challenge-active (challenge-id uint))
  (match (map-get? challenges { challenge-id: challenge-id })
    challenge-data
      (and
        (>= stacks-block-height (get start-date challenge-data))
        (<= stacks-block-height (get end-date challenge-data))
        (is-eq (get status challenge-data) "active")
      )
    false
  )
)

(define-private (is-participant-registered (challenge-id uint) (user principal))
  (is-some (map-get? participants { challenge-id: challenge-id, user: user }))
)

(define-private (update-challenge-participants (challenge-id uint) (increment bool))
  (match (map-get? challenges { challenge-id: challenge-id })
    challenge-data
      (let
        (
          (current-count (get current-participants challenge-data))
          (new-count (if increment (+ current-count u1) (- current-count u1)))
        )
        (map-set challenges
          { challenge-id: challenge-id }
          (merge challenge-data { current-participants: new-count })
        )
      )
    false
  )
)

(define-private (calculate-reward (challenge-id uint) (position uint))
  (match (map-get? challenges { challenge-id: challenge-id })
    challenge-data
      (let
        (
          (total-reward (get reward-pool challenge-data))
        )
        (if (is-eq position u1)
          (/ (* total-reward u60) u100)  ;; 60% for winner
          (if (is-eq position u2)
            (/ (* total-reward u25) u100)  ;; 25% for second
            (if (is-eq position u3)
              (/ (* total-reward u15) u100)  ;; 15% for third
              u0
            )
          )
        )
      )
    u0
  )
)

;; public functions

;; Create a new innovation challenge
(define-public (create-challenge (title (string-ascii 200)) (description (string-ascii 1000))
                               (reward-pool uint) (duration-days uint) (max-participants uint))
  (let
    (
      (challenge-id (var-get next-challenge-id))
      (start-date stacks-block-height)
      (end-date (+ stacks-block-height (* duration-days u144)))
    )
    (asserts! (> duration-days u0) ERR_INVALID_TIME_PERIOD)
    (asserts! (> reward-pool u0) ERR_INSUFFICIENT_REWARD_POOL)
    (asserts! (> max-participants u0) ERR_MAX_PARTICIPANTS_REACHED)
    
    (map-set challenges
      { challenge-id: challenge-id }
      {
        title: title,
        description: description,
        creator: tx-sender,
        reward-pool: reward-pool,
        start-date: start-date,
        end-date: end-date,
        max-participants: max-participants,
        current-participants: u0,
        status: "active",
        winner: none,
        created-at: stacks-block-height
      }
    )
    
    (var-set next-challenge-id (+ challenge-id u1))
    (ok challenge-id)
  )
)

;; Register to participate in a challenge
(define-public (register-for-challenge (challenge-id uint) (team-name (optional (string-ascii 100))))
  (let
    (
      (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_CHALLENGE_NOT_FOUND))
    )
    (asserts! (is-challenge-active challenge-id) ERR_CHALLENGE_NOT_STARTED)
    (asserts! (not (is-participant-registered challenge-id tx-sender)) ERR_ALREADY_REGISTERED)
    (asserts! (< (get current-participants challenge-data) (get max-participants challenge-data)) 
              ERR_MAX_PARTICIPANTS_REACHED)
    
    (map-set participants
      { challenge-id: challenge-id, user: tx-sender }
      {
        registered-at: stacks-block-height,
        team-name: team-name,
        team-members: (list tx-sender),
        submission-count: u0
      }
    )
    
    (update-challenge-participants challenge-id true)
    (ok true)
  )
)

;; Submit a prototype or solution
(define-public (submit-solution (challenge-id uint) (title (string-ascii 200)) (description (string-ascii 1000))
                               (prototype-url (optional (string-ascii 500))) 
                               (documentation-url (optional (string-ascii 500))))
  (let
    (
      (submission-id (var-get next-submission-id))
    )
    (asserts! (is-challenge-active challenge-id) ERR_CHALLENGE_ENDED)
    (asserts! (is-participant-registered challenge-id tx-sender) ERR_NOT_PARTICIPANT)
    
    (map-set submissions
      { submission-id: submission-id }
      {
        challenge-id: challenge-id,
        participant: tx-sender,
        title: title,
        description: description,
        prototype-url: prototype-url,
        documentation-url: documentation-url,
        submitted-at: stacks-block-height,
        votes: u0,
        status: "submitted"
      }
    )
    
    ;; Update participant submission count
    (match (map-get? participants { challenge-id: challenge-id, user: tx-sender })
      participant-data
        (map-set participants
          { challenge-id: challenge-id, user: tx-sender }
          (merge participant-data
            { submission-count: (+ (get submission-count participant-data) u1) }
          )
        )
      false
    )
    
    (var-set next-submission-id (+ submission-id u1))
    (ok submission-id)
  )
)

;; Vote for a submission
(define-public (vote-for-submission (submission-id uint) (vote-weight uint))
  (let
    (
      (submission-data (unwrap! (map-get? submissions { submission-id: submission-id }) ERR_SUBMISSION_NOT_FOUND))
      (challenge-id (get challenge-id submission-data))
    )
    (asserts! (is-challenge-active challenge-id) ERR_CHALLENGE_ENDED)
    (asserts! (not (is-eq (get participant submission-data) tx-sender)) ERR_NOT_AUTHORIZED)
    
    (map-set votes
      { submission-id: submission-id, voter: tx-sender }
      {
        vote-weight: vote-weight,
        voted-at: stacks-block-height
      }
    )
    
    ;; Update submission vote count
    (map-set submissions
      { submission-id: submission-id }
      (merge submission-data { votes: (+ (get votes submission-data) vote-weight) })
    )
    
    (ok true)
  )
)

;; Create milestone for tracking progress
(define-public (create-milestone (challenge-id uint) (milestone-number uint) (description (string-ascii 500)))
  (let
    (
      (milestone-id (var-get next-milestone-id))
    )
    (asserts! (is-challenge-active challenge-id) ERR_CHALLENGE_ENDED)
    (asserts! (is-participant-registered challenge-id tx-sender) ERR_NOT_PARTICIPANT)
    
    (map-set milestones
      { milestone-id: milestone-id }
      {
        challenge-id: challenge-id,
        participant: tx-sender,
        milestone-number: milestone-number,
        description: description,
        completed-at: none,
        verified-by: none,
        status: "created"
      }
    )
    
    (var-set next-milestone-id (+ milestone-id u1))
    (ok milestone-id)
  )
)

;; Mark milestone as completed
(define-public (complete-milestone (milestone-id uint))
  (let
    (
      (milestone-data (unwrap! (map-get? milestones { milestone-id: milestone-id }) ERR_SUBMISSION_NOT_FOUND))
    )
    (asserts! (is-eq (get participant milestone-data) tx-sender) ERR_NOT_AUTHORIZED)
    
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone-data
        {
          completed-at: (some stacks-block-height),
          status: "completed"
        }
      )
    )
    
    (ok true)
  )
)

;; Send collaboration request
(define-public (send-collaboration-request (to-user principal) (challenge-id uint) (message (string-ascii 500)))
  (let
    (
      (request-id (var-get next-request-id))
    )
    (asserts! (is-challenge-active challenge-id) ERR_CHALLENGE_ENDED)
    (asserts! (is-participant-registered challenge-id tx-sender) ERR_NOT_PARTICIPANT)
    (asserts! (is-participant-registered challenge-id to-user) ERR_NOT_PARTICIPANT)
    
    (map-set collaboration-requests
      { request-id: request-id }
      {
        from-user: tx-sender,
        to-user: to-user,
        challenge-id: challenge-id,
        message: message,
        status: "pending",
        created-at: stacks-block-height
      }
    )
    
    (var-set next-request-id (+ request-id u1))
    (ok request-id)
  )
)

;; Respond to collaboration request
(define-public (respond-to-collaboration (request-id uint) (accept bool))
  (let
    (
      (request-data (unwrap! (map-get? collaboration-requests { request-id: request-id }) ERR_SUBMISSION_NOT_FOUND))
      (response-status (if accept "accepted" "rejected"))
    )
    (asserts! (is-eq (get to-user request-data) tx-sender) ERR_NOT_AUTHORIZED)
    
    (map-set collaboration-requests
      { request-id: request-id }
      (merge request-data { status: response-status })
    )
    
    (ok true)
  )
)

;; End challenge and determine winner
(define-public (end-challenge (challenge-id uint) (winner-submission-id uint))
  (let
    (
      (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_CHALLENGE_NOT_FOUND))
      (submission-data (unwrap! (map-get? submissions { submission-id: winner-submission-id }) ERR_SUBMISSION_NOT_FOUND))
    )
    (asserts! (or (is-challenge-creator challenge-id tx-sender) (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (> stacks-block-height (get end-date challenge-data)) ERR_CHALLENGE_NOT_STARTED)
    
    (map-set challenges
      { challenge-id: challenge-id }
      (merge challenge-data
        {
          status: "completed",
          winner: (some (get participant submission-data))
        }
      )
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get challenge information
(define-read-only (get-challenge (challenge-id uint))
  (map-get? challenges { challenge-id: challenge-id })
)

;; Get participant information
(define-read-only (get-participant (challenge-id uint) (user principal))
  (map-get? participants { challenge-id: challenge-id, user: user })
)

;; Get submission information
(define-read-only (get-submission (submission-id uint))
  (map-get? submissions { submission-id: submission-id })
)

;; Get milestone information
(define-read-only (get-milestone (milestone-id uint))
  (map-get? milestones { milestone-id: milestone-id })
)

;; Get collaboration request
(define-read-only (get-collaboration-request (request-id uint))
  (map-get? collaboration-requests { request-id: request-id })
)

;; Check if user is registered for challenge
(define-read-only (is-user-registered (challenge-id uint) (user principal))
  (is-participant-registered challenge-id user)
)

;; Get next available IDs
(define-read-only (get-next-challenge-id)
  (var-get next-challenge-id)
)

(define-read-only (get-next-submission-id)
  (var-get next-submission-id)
)

(define-read-only (get-next-milestone-id)
  (var-get next-milestone-id)
)

(define-read-only (get-next-request-id)
  (var-get next-request-id)
)

