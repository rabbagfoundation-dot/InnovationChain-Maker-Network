;; maker-space-registry
;; Track workshop equipment, 3D printers, fabrication tools, and shared resources with booking and maintenance schedules

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u1))
(define-constant ERR_EQUIPMENT_NOT_FOUND (err u2))
(define-constant ERR_EQUIPMENT_ALREADY_EXISTS (err u3))
(define-constant ERR_EQUIPMENT_NOT_AVAILABLE (err u4))
(define-constant ERR_BOOKING_NOT_FOUND (err u5))
(define-constant ERR_BOOKING_OVERLAP (err u6))
(define-constant ERR_INVALID_TIME_RANGE (err u7))
(define-constant ERR_MAINTENANCE_ALREADY_SCHEDULED (err u8))
(define-constant ERR_INVALID_MAINTENANCE_DATE (err u9))
(define-constant CONTRACT_OWNER tx-sender)

;; data maps and vars
(define-map equipment
  { equipment-id: uint }
  {
    name: (string-ascii 100),
    equipment-type: (string-ascii 50),
    description: (string-ascii 500),
    daily-cost: uint,
    is-available: bool,
    owner: principal,
    created-at: uint,
    total-bookings: uint,
    total-revenue: uint
  }
)

(define-map bookings
  { booking-id: uint }
  {
    equipment-id: uint,
    user: principal,
    start-time: uint,
    end-time: uint,
    total-cost: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map maintenance-schedule
  { maintenance-id: uint }
  {
    equipment-id: uint,
    scheduled-date: uint,
    maintenance-type: (string-ascii 50),
    description: (string-ascii 200),
    status: (string-ascii 20),
    technician: (optional principal),
    created-at: uint
  }
)

(define-map equipment-usage
  { equipment-id: uint, date: uint }
  {
    total-hours: uint,
    booking-count: uint,
    revenue: uint
  }
)

(define-data-var next-equipment-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var next-maintenance-id uint u1)

;; private functions
(define-private (is-equipment-owner (equipment-id uint) (user principal))
  (match (map-get? equipment { equipment-id: equipment-id })
    equipment-data (is-eq (get owner equipment-data) user)
    false
  )
)

(define-private (is-booking-overlap (equipment-id uint) (start-time uint) (end-time uint))
  (let
    (
      (booking-id u1)
    )
    ;; Simple overlap check - in production would need to iterate through all bookings
    false
  )
)

(define-private (calculate-cost (equipment-id uint) (hours uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equipment-data
      (let
        (
          (daily-cost (get daily-cost equipment-data))
          (hourly-cost (/ daily-cost u24))
        )
        (* hourly-cost hours)
      )
    u0
  )
)

(define-private (update-equipment-stats (equipment-id uint) (revenue uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equipment-data
      (map-set equipment
        { equipment-id: equipment-id }
        (merge equipment-data
          {
            total-bookings: (+ (get total-bookings equipment-data) u1),
            total-revenue: (+ (get total-revenue equipment-data) revenue)
          }
        )
      )
    false
  )
)

;; public functions

;; Register new equipment in the maker space
(define-public (register-equipment (name (string-ascii 100)) (equipment-type (string-ascii 50)) 
                                 (description (string-ascii 500)) (daily-cost uint))
  (let
    (
      (equipment-id (var-get next-equipment-id))
    )
    (asserts! (not (is-some (map-get? equipment { equipment-id: equipment-id }))) ERR_EQUIPMENT_ALREADY_EXISTS)
    (map-set equipment
      { equipment-id: equipment-id }
      {
        name: name,
        equipment-type: equipment-type,
        description: description,
        daily-cost: daily-cost,
        is-available: true,
        owner: tx-sender,
        created-at: stacks-block-height,
        total-bookings: u0,
        total-revenue: u0
      }
    )
    (var-set next-equipment-id (+ equipment-id u1))
    (ok equipment-id)
  )
)

;; Update equipment availability
(define-public (update-equipment-availability (equipment-id uint) (is-available bool))
  (let
    (
      (equipment-data (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR_EQUIPMENT_NOT_FOUND))
    )
    (asserts! (is-equipment-owner equipment-id tx-sender) ERR_NOT_AUTHORIZED)
    (map-set equipment
      { equipment-id: equipment-id }
      (merge equipment-data { is-available: is-available })
    )
    (ok true)
  )
)

;; Book equipment for specific time period
(define-public (book-equipment (equipment-id uint) (start-time uint) (end-time uint))
  (let
    (
      (booking-id (var-get next-booking-id))
      (equipment-data (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR_EQUIPMENT_NOT_FOUND))
      (hours (- end-time start-time))
      (total-cost (calculate-cost equipment-id hours))
    )
    (asserts! (get is-available equipment-data) ERR_EQUIPMENT_NOT_AVAILABLE)
    (asserts! (> end-time start-time) ERR_INVALID_TIME_RANGE)
    (asserts! (not (is-booking-overlap equipment-id start-time end-time)) ERR_BOOKING_OVERLAP)
    
    (map-set bookings
      { booking-id: booking-id }
      {
        equipment-id: equipment-id,
        user: tx-sender,
        start-time: start-time,
        end-time: end-time,
        total-cost: total-cost,
        status: "confirmed",
        created-at: stacks-block-height
      }
    )
    
    (update-equipment-stats equipment-id total-cost)
    (var-set next-booking-id (+ booking-id u1))
    (ok booking-id)
  )
)

;; Cancel booking
(define-public (cancel-booking (booking-id uint))
  (let
    (
      (booking-data (unwrap! (map-get? bookings { booking-id: booking-id }) ERR_BOOKING_NOT_FOUND))
    )
    (asserts! (is-eq (get user booking-data) tx-sender) ERR_NOT_AUTHORIZED)
    (map-set bookings
      { booking-id: booking-id }
      (merge booking-data { status: "cancelled" })
    )
    (ok true)
  )
)

;; Schedule maintenance for equipment
(define-public (schedule-maintenance (equipment-id uint) (scheduled-date uint) 
                                   (maintenance-type (string-ascii 50)) (description (string-ascii 200)))
  (let
    (
      (maintenance-id (var-get next-maintenance-id))
      (equipment-data (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR_EQUIPMENT_NOT_FOUND))
    )
    (asserts! (is-equipment-owner equipment-id tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> scheduled-date stacks-block-height) ERR_INVALID_MAINTENANCE_DATE)
    
    (map-set maintenance-schedule
      { maintenance-id: maintenance-id }
      {
        equipment-id: equipment-id,
        scheduled-date: scheduled-date,
        maintenance-type: maintenance-type,
        description: description,
        status: "scheduled",
        technician: none,
        created-at: stacks-block-height
      }
    )
    
    (var-set next-maintenance-id (+ maintenance-id u1))
    (ok maintenance-id)
  )
)

;; Assign technician to maintenance
(define-public (assign-maintenance-technician (maintenance-id uint) (technician principal))
  (let
    (
      (maintenance-data (unwrap! (map-get? maintenance-schedule { maintenance-id: maintenance-id }) 
                                 ERR_MAINTENANCE_ALREADY_SCHEDULED))
    )
    (map-set maintenance-schedule
      { maintenance-id: maintenance-id }
      (merge maintenance-data 
        { 
          technician: (some technician),
          status: "assigned"
        }
      )
    )
    (ok true)
  )
)

;; Complete maintenance
(define-public (complete-maintenance (maintenance-id uint))
  (let
    (
      (maintenance-data (unwrap! (map-get? maintenance-schedule { maintenance-id: maintenance-id }) 
                                 ERR_MAINTENANCE_ALREADY_SCHEDULED))
    )
    (asserts! 
      (or 
        (is-some (get technician maintenance-data))
        (is-eq tx-sender CONTRACT_OWNER)
      ) 
      ERR_NOT_AUTHORIZED
    )
    
    (map-set maintenance-schedule
      { maintenance-id: maintenance-id }
      (merge maintenance-data { status: "completed" })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get equipment information
(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipment { equipment-id: equipment-id })
)

;; Get booking information
(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

;; Get maintenance information
(define-read-only (get-maintenance (maintenance-id uint))
  (map-get? maintenance-schedule { maintenance-id: maintenance-id })
)

;; Get equipment usage statistics
(define-read-only (get-equipment-usage (equipment-id uint) (date uint))
  (map-get? equipment-usage { equipment-id: equipment-id, date: date })
)

;; Check if equipment is available for booking
(define-read-only (is-equipment-available (equipment-id uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equipment-data (get is-available equipment-data)
    false
  )
)

;; Get next available IDs
(define-read-only (get-next-equipment-id)
  (var-get next-equipment-id)
)

(define-read-only (get-next-booking-id)
  (var-get next-booking-id)
)

(define-read-only (get-next-maintenance-id)
  (var-get next-maintenance-id)
)

