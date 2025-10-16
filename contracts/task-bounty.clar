;; Task Bounty DAO Contract
;; A decentralized work-for-reward system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_TASK (err u102))
(define-constant ERR_TASK_EXPIRED (err u103))
(define-constant ERR_TASK_COMPLETED (err u104))
(define-constant ERR_INSUFFICIENT_FUNDS (err u105))
(define-constant ERR_ALREADY_SUBMITTED (err u106))
(define-constant ERR_NO_SUBMISSION (err u107))
(define-constant ERR_INVALID_DEADLINE (err u108))
(define-constant ERR_MINIMUM_BOUNTY (err u109))
(define-constant ERR_TASK_CANCELLED (err u110))

;; Minimum bounty: 1 STX
(define-constant MIN_BOUNTY u1000000)

;; Maximum task duration: 30 days (in minutes)
(define-constant MAX_DEADLINE_MINUTES u43200)

;; Admin fee percentage (2%)
(define-constant ADMIN_FEE_PERCENT u2)

;; Data Variables
(define-data-var task-counter uint u0)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var total-bounties uint u0)
(define-data-var total-completed-tasks uint u0)

;; Data Maps
;; Tasks storage
(define-map tasks 
    uint 
    {
        id: uint,
        creator: principal,
        title: (string-utf8 100),
        description: (string-utf8 500),
        bounty: uint,
        deadline: uint,
        status: (string-ascii 20),
        worker: (optional principal),
        created-at: uint,
        completed-at: (optional uint)
    }
)

;; Work submissions
(define-map submissions
    {task-id: uint, worker: principal}
    {
        submission: (string-utf8 1000),
        submitted-at: uint,
        approved: bool
    }
)

;; User task lists (creator -> list of task ids)
(define-map user-tasks
    principal
    (list 100 uint)
)

;; Worker task submissions (worker -> list of task ids they submitted to)
(define-map worker-submissions
    principal
    (list 100 uint)
)

;; User statistics
(define-map user-stats
    principal
    {
        tasks-created: uint,
        tasks-completed: uint,
        bounties-paid: uint,
        bounties-earned: uint,
        reputation-score: uint
    }
)

;; Private Functions
(define-private (get-admin-fee (bounty uint))
    (/ (* bounty ADMIN_FEE_PERCENT) u100)
)

(define-private (get-worker-payment (bounty uint))
    (- bounty (get-admin-fee bounty))
)

(define-private (is-task-expired (deadline uint))
    (> stacks-block-height deadline)
)

(define-private (update-user-stats-created (user principal))
    (let 
        (
            (current-stats (default-to 
                {tasks-created: u0, tasks-completed: u0, bounties-paid: u0, bounties-earned: u0, reputation-score: u100}
                (map-get? user-stats user)
            ))
        )
        (map-set user-stats user 
            (merge current-stats {tasks-created: (+ (get tasks-created current-stats) u1)})
        )
    )
)

(define-private (update-user-stats-completed (creator principal) (worker principal) (bounty uint))
    (let 
        (
            (creator-stats (default-to 
                {tasks-created: u0, tasks-completed: u0, bounties-paid: u0, bounties-earned: u0, reputation-score: u100}
                (map-get? user-stats creator)
            ))
            (worker-stats (default-to 
                {tasks-created: u0, tasks-completed: u0, bounties-paid: u0, bounties-earned: u0, reputation-score: u100}
                (map-get? user-stats worker)
            ))
            (worker-payment (get-worker-payment bounty))
        )
        (map-set user-stats creator
            (merge creator-stats {bounties-paid: (+ (get bounties-paid creator-stats) bounty)})
        )
        (map-set user-stats worker
            (merge worker-stats 
                {
                    tasks-completed: (+ (get tasks-completed worker-stats) u1),
                    bounties-earned: (+ (get bounties-earned worker-stats) worker-payment)
                }
            )
        )
    )
)

;; Public Functions

;; Create a new task with bounty
(define-public (create-task (title (string-utf8 100)) (description (string-utf8 500)) (deadline-hours uint))
    (let 
        (
            (task-id (+ (var-get task-counter) u1))
            (bounty (stx-get-balance tx-sender))
            (deadline-minutes (* deadline-hours u60))
            (deadline-block (+ stacks-block-height deadline-minutes))
        )
        ;; Validation
        (asserts! (> bounty MIN_BOUNTY) ERR_MINIMUM_BOUNTY)
        (asserts! (<= deadline-hours u720) ERR_INVALID_DEADLINE) ;; Max 30 days
        (asserts! (> deadline-hours u0) ERR_INVALID_DEADLINE)
        (asserts! (> (len title) u0) ERR_INVALID_TASK)
        (asserts! (> (len description) u0) ERR_INVALID_TASK)
        
        ;; Transfer bounty to contract for escrow
        (try! (stx-transfer? bounty tx-sender (as-contract tx-sender)))
        
        ;; Store task
        (map-set tasks task-id 
            {
                id: task-id,
                creator: tx-sender,
                title: title,
                description: description,
                bounty: bounty,
                deadline: deadline-block,
                status: "open",
                worker: none,
                created-at: stacks-block-height,
                completed-at: none
            }
        )
        
        ;; Update user task list
        (let 
            (
                (current-tasks (default-to (list) (map-get? user-tasks tx-sender)))
            )
            (map-set user-tasks tx-sender (unwrap! (as-max-len? (append current-tasks task-id) u100) ERR_INVALID_TASK))
        )
        
        ;; Update counters and stats
        (var-set task-counter task-id)
        (var-set total-bounties (+ (var-get total-bounties) bounty))
        (update-user-stats-created tx-sender)
        
        (ok task-id)
    )
)

;; Submit work for a task
(define-public (submit-work (task-id uint) (submission (string-utf8 1000)))
    (let 
        (
            (task-data (unwrap! (map-get? tasks task-id) ERR_NOT_FOUND))
        )
        ;; Validation
        (asserts! (is-eq (get status task-data) "open") ERR_TASK_COMPLETED)
        (asserts! (not (is-task-expired (get deadline task-data))) ERR_TASK_EXPIRED)
        (asserts! (not (is-eq tx-sender (get creator task-data))) ERR_UNAUTHORIZED)
        (asserts! (> (len submission) u0) ERR_INVALID_TASK)
        (asserts! (is-none (map-get? submissions {task-id: task-id, worker: tx-sender})) ERR_ALREADY_SUBMITTED)
        
        ;; Store submission
        (map-set submissions 
            {task-id: task-id, worker: tx-sender}
            {
                submission: submission,
                submitted-at: stacks-block-height,
                approved: false
            }
        )
        
        ;; Update worker submissions list
        (let 
            (
                (current-submissions (default-to (list) (map-get? worker-submissions tx-sender)))
            )
            (map-set worker-submissions tx-sender 
                (unwrap! (as-max-len? (append current-submissions task-id) u100) ERR_INVALID_TASK)
            )
        )
        
        (ok true)
    )
)

;; Approve work and distribute rewards
(define-public (approve-work (task-id uint) (worker principal))
    (let 
        (
            (task-data (unwrap! (map-get? tasks task-id) ERR_NOT_FOUND))
            (submission-data (unwrap! (map-get? submissions {task-id: task-id, worker: worker}) ERR_NO_SUBMISSION))
            (bounty (get bounty task-data))
            (admin-fee (get-admin-fee bounty))
            (worker-payment (get-worker-payment bounty))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get creator task-data)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status task-data) "open") ERR_TASK_COMPLETED)
        (asserts! (not (get approved submission-data)) ERR_TASK_COMPLETED)
        
        ;; Update task status
        (map-set tasks task-id 
            (merge task-data 
                {
                    status: "completed",
                    worker: (some worker),
                    completed-at: (some stacks-block-height)
                }
            )
        )
        
        ;; Approve submission
        (map-set submissions 
            {task-id: task-id, worker: worker}
            (merge submission-data {approved: true})
        )
        
        ;; Distribute payments
        (try! (as-contract (stx-transfer? worker-payment tx-sender worker)))
        (try! (as-contract (stx-transfer? admin-fee tx-sender (var-get contract-admin))))
        
        ;; Update statistics
        (var-set total-completed-tasks (+ (var-get total-completed-tasks) u1))
        (update-user-stats-completed tx-sender worker bounty)
        
        (ok true)
    )
)

;; Cancel task and refund bounty (only by creator)
(define-public (cancel-task (task-id uint))
    (let 
        (
            (task-data (unwrap! (map-get? tasks task-id) ERR_NOT_FOUND))
            (bounty (get bounty task-data))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get creator task-data)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status task-data) "open") ERR_TASK_COMPLETED)
        
        ;; Update task status
        (map-set tasks task-id 
            (merge task-data {status: "cancelled"})
        )
        
        ;; Refund bounty to creator
        (try! (as-contract (stx-transfer? bounty tx-sender (get creator task-data))))
        
        (ok true)
    )
)

;; Update task deadline (only by creator, only if task is open)
(define-public (update-task-deadline (task-id uint) (new-deadline-hours uint))
    (let 
        (
            (task-data (unwrap! (map-get? tasks task-id) ERR_NOT_FOUND))
            (new-deadline-block (+ stacks-block-height (* new-deadline-hours u60)))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get creator task-data)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status task-data) "open") ERR_TASK_COMPLETED)
        (asserts! (<= new-deadline-hours u720) ERR_INVALID_DEADLINE) ;; Max 30 days
        (asserts! (> new-deadline-hours u0) ERR_INVALID_DEADLINE)
        
        ;; Update task
        (map-set tasks task-id 
            (merge task-data {deadline: new-deadline-block})
        )
        
        (ok true)
    )
)

;; Emergency cancel (admin only)
(define-public (admin-cancel-task (task-id uint))
    (let 
        (
            (task-data (unwrap! (map-get? tasks task-id) ERR_NOT_FOUND))
            (bounty (get bounty task-data))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (asserts! (not (is-eq (get status task-data) "completed")) ERR_TASK_COMPLETED)
        
        ;; Update task status
        (map-set tasks task-id 
            (merge task-data {status: "admin-cancelled"})
        )
        
        ;; Refund bounty to creator
        (try! (as-contract (stx-transfer? bounty tx-sender (get creator task-data))))
        
        (ok true)
    )
)

;; Read-only Functions

;; Get task details
(define-read-only (get-task (task-id uint))
    (map-get? tasks task-id)
)

;; Get work submission
(define-read-only (get-submission (task-id uint) (worker principal))
    (map-get? submissions {task-id: task-id, worker: worker})
)

;; Get total number of tasks
(define-read-only (get-task-count)
    (var-get task-counter)
)

;; Get tasks created by user
(define-read-only (get-user-tasks (user principal))
    (default-to (list) (map-get? user-tasks user))
)

;; Get tasks submitted to by worker
(define-read-only (get-worker-submissions (worker principal))
    (default-to (list) (map-get? worker-submissions worker))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (default-to 
        {tasks-created: u0, tasks-completed: u0, bounties-paid: u0, bounties-earned: u0, reputation-score: u100}
        (map-get? user-stats user)
    )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-tasks: (var-get task-counter),
        total-bounties: (var-get total-bounties),
        total-completed: (var-get total-completed-tasks),
        contract-admin: (var-get contract-admin)
    }
)

;; Check if task is expired
(define-read-only (is-task-expired-public (task-id uint))
    (match (map-get? tasks task-id)
        task-data (is-task-expired (get deadline task-data))
        false
    )
)

;; Get open tasks (simplified version - returns task IDs)
(define-read-only (get-open-tasks)
    ;; This is a simplified version that would need to be enhanced
    ;; In practice, you'd want better filtering and pagination
    (var-get task-counter)
)

;; title: task-bounty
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

