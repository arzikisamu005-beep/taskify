;; Reputation System Contract
;; Manages user reputation scores and performance tracking

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_INVALID_SCORE (err u202))
(define-constant ERR_INVALID_INPUT (err u203))
(define-constant ERR_USER_NOT_EXISTS (err u204))
(define-constant ERR_ALREADY_EXISTS (err u205))

;; Reputation scale constants
(define-constant MIN_REPUTATION u0)
(define-constant MAX_REPUTATION u1000)
(define-constant INITIAL_REPUTATION u100)
(define-constant REPUTATION_BOOST_EXCELLENT u50)
(define-constant REPUTATION_BOOST_GOOD u25)
(define-constant REPUTATION_PENALTY_POOR u25)
(define-constant REPUTATION_PENALTY_FAILED u50)

;; Quality score thresholds
(define-constant EXCELLENT_THRESHOLD u90)
(define-constant GOOD_THRESHOLD u70)
(define-constant POOR_THRESHOLD u40)

;; Data Variables
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var total-users uint u0)
(define-data-var reputation-updates uint u0)

;; Data Maps
;; User reputation and statistics
(define-map user-reputation
    principal
    {
        score: uint,                    ;; Current reputation score (0-1000)
        tasks-completed: uint,          ;; Total tasks completed
        tasks-created: uint,            ;; Total tasks created
        total-earned: uint,             ;; Total STX earned from tasks
        total-paid: uint,               ;; Total STX paid for tasks
        completion-rate: uint,          ;; Percentage of started tasks completed (0-100)
        average-rating: uint,           ;; Average quality rating received (0-100)
        last-updated: uint,             ;; Block height of last update
        bio: (string-utf8 200),         ;; User bio/description
        specialties: (list 5 (string-ascii 20)) ;; User specialties/skills
    }
)

;; User activity history
(define-map user-activity
    {user: principal, activity-id: uint}
    {
        activity-type: (string-ascii 20), ;; "task-completed", "task-created", "rating-received"
        task-id: uint,
        quality-score: uint,
        reputation-change: int,
        timestamp: uint
    }
)

;; User activity counters
(define-map user-activity-counter
    principal
    uint
)

;; Task ratings (task-id -> rating details)
(define-map task-ratings
    uint
    {
        creator-rating: (optional uint), ;; Rating given by task creator (0-100)
        worker-rating: (optional uint),  ;; Rating given by worker (0-100)
        avg-rating: uint,                ;; Average of both ratings
        rated-by-creator: bool,
        rated-by-worker: bool
    }
)

;; User reputation milestones
(define-map reputation-milestones
    principal
    {
        bronze-achieved: bool,     ;; 250+ reputation
        silver-achieved: bool,     ;; 500+ reputation
        gold-achieved: bool,       ;; 750+ reputation
        platinum-achieved: bool,   ;; 900+ reputation
        milestone-rewards: uint    ;; Total milestone rewards earned
    }
)

;; Private Functions

;; Calculate reputation change based on task completion and quality
(define-private (calculate-reputation-change (quality-score uint) (task-completed bool))
    (if task-completed
        (if (>= quality-score EXCELLENT_THRESHOLD)
            (to-int REPUTATION_BOOST_EXCELLENT)
            (if (>= quality-score GOOD_THRESHOLD)
                (to-int REPUTATION_BOOST_GOOD)
                (if (>= quality-score POOR_THRESHOLD)
                    0
                    (- 0 (to-int REPUTATION_PENALTY_POOR))
                )
            )
        )
        (- 0 (to-int REPUTATION_PENALTY_FAILED))
    )
)

;; Apply reputation change with bounds checking
(define-private (apply-reputation-change (current-score uint) (change int))
    (let 
        (
            (new-score-int (+ (to-int current-score) change))
        )
        (if (< new-score-int (to-int MIN_REPUTATION))
            MIN_REPUTATION
            (if (> new-score-int (to-int MAX_REPUTATION))
                MAX_REPUTATION
                (to-uint new-score-int)
            )
        )
    )
)

;; Initialize user if they don't exist
(define-private (initialize-user-if-needed (user principal))
    (if (is-none (map-get? user-reputation user))
        (begin
            (map-set user-reputation user 
                {
                    score: INITIAL_REPUTATION,
                    tasks-completed: u0,
                    tasks-created: u0,
                    total-earned: u0,
                    total-paid: u0,
                    completion-rate: u100,
                    average-rating: u75,
                    last-updated: stacks-block-height,
                    bio: u"",
                    specialties: (list)
                }
            )
            (map-set user-activity-counter user u0)
            (map-set reputation-milestones user
                {
                    bronze-achieved: false,
                    silver-achieved: false,
                    gold-achieved: false,
                    platinum-achieved: false,
                    milestone-rewards: u0
                }
            )
            (var-set total-users (+ (var-get total-users) u1))
            true
        )
        true
    )
)

;; Check and update milestones
(define-private (check-milestones (user principal) (new-score uint))
    (let 
        (
            (milestones (default-to 
                {bronze-achieved: false, silver-achieved: false, gold-achieved: false, platinum-achieved: false, milestone-rewards: u0}
                (map-get? reputation-milestones user)
            ))
        )
        ;; Check Bronze (250+)
        (if (and (>= new-score u250) (not (get bronze-achieved milestones)))
            (map-set reputation-milestones user (merge milestones {bronze-achieved: true}))
            true
        )
        ;; Check Silver (500+)
        (if (and (>= new-score u500) (not (get silver-achieved milestones)))
            (map-set reputation-milestones user (merge milestones {silver-achieved: true}))
            true
        )
        ;; Check Gold (750+)
        (if (and (>= new-score u750) (not (get gold-achieved milestones)))
            (map-set reputation-milestones user (merge milestones {gold-achieved: true}))
            true
        )
        ;; Check Platinum (900+)
        (if (and (>= new-score u900) (not (get platinum-achieved milestones)))
            (map-set reputation-milestones user (merge milestones {platinum-achieved: true}))
            true
        )
    )
)

;; Record activity in history
(define-private (record-activity 
    (user principal) 
    (activity-type (string-ascii 20)) 
    (task-id uint) 
    (quality-score uint) 
    (reputation-change int)
)
    (let 
        (
            (activity-count (default-to u0 (map-get? user-activity-counter user)))
            (new-activity-id (+ activity-count u1))
        )
        (map-set user-activity 
            {user: user, activity-id: new-activity-id}
            {
                activity-type: activity-type,
                task-id: task-id,
                quality-score: quality-score,
                reputation-change: reputation-change,
                timestamp: stacks-block-height
            }
        )
        (map-set user-activity-counter user new-activity-id)
    )
)

;; Public Functions

;; Update user reputation after task completion
(define-public (update-reputation (user principal) (task-completed bool) (quality-score uint))
    (begin
        ;; Validation
        (asserts! (<= quality-score u100) ERR_INVALID_SCORE)
        
        ;; Initialize user if needed
        (initialize-user-if-needed user)
        
        (let 
            (
                (current-rep (unwrap! (map-get? user-reputation user) ERR_NOT_FOUND))
                (reputation-change (calculate-reputation-change quality-score task-completed))
                (new-score (apply-reputation-change (get score current-rep) reputation-change))
                (new-completion-rate 
                    (if task-completed
                        (let 
                            (
                                (total-tasks (+ (get tasks-completed current-rep) u1))
                                (completed-tasks (+ (get tasks-completed current-rep) u1))
                            )
                            (/ (* completed-tasks u100) total-tasks)
                        )
                        (let 
                            (
                                (total-attempts (+ (get tasks-completed current-rep) u1))
                                (completed-tasks (get tasks-completed current-rep))
                            )
                            (if (> total-attempts u0)
                                (/ (* completed-tasks u100) total-attempts)
                                u0
                            )
                        )
                    )
                )
                (new-avg-rating
                    (let 
                        (
                            (total-ratings (+ (get tasks-completed current-rep) (if task-completed u1 u0)))
                            (total-score (+ (* (get average-rating current-rep) (get tasks-completed current-rep)) quality-score))
                        )
                        (if (> total-ratings u0)
                            (/ total-score total-ratings)
                            quality-score
                        )
                    )
                )
            )
            
            ;; Update reputation
            (map-set user-reputation user 
                (merge current-rep 
                    {
                        score: new-score,
                        tasks-completed: (if task-completed (+ (get tasks-completed current-rep) u1) (get tasks-completed current-rep)),
                        completion-rate: new-completion-rate,
                        average-rating: new-avg-rating,
                        last-updated: stacks-block-height
                    }
                )
            )
            
            ;; Check milestones
            (check-milestones user new-score)
            
            ;; Record activity
            (record-activity user "reputation-update" u0 quality-score reputation-change)
            
            ;; Update global counter
            (var-set reputation-updates (+ (var-get reputation-updates) u1))
            
            (ok new-score)
        )
    )
)

;; Update user statistics for task creation
(define-public (update-task-created (user principal) (bounty-amount uint))
    (begin
        ;; Initialize user if needed
        (initialize-user-if-needed user)
        
        (let 
            (
                (current-rep (unwrap! (map-get? user-reputation user) ERR_NOT_FOUND))
            )
            
            ;; Update statistics
            (map-set user-reputation user 
                (merge current-rep 
                    {
                        tasks-created: (+ (get tasks-created current-rep) u1),
                        total-paid: (+ (get total-paid current-rep) bounty-amount),
                        last-updated: stacks-block-height
                    }
                )
            )
            
            ;; Record activity
            (record-activity user "task-created" u0 u0 0)
            
            (ok true)
        )
    )
)

;; Update earnings when task is completed
(define-public (update-earnings (user principal) (earnings uint))
    (begin
        ;; Initialize user if needed
        (initialize-user-if-needed user)
        
        (let 
            (
                (current-rep (unwrap! (map-get? user-reputation user) ERR_NOT_FOUND))
            )
            
            ;; Update earnings
            (map-set user-reputation user 
                (merge current-rep 
                    {
                        total-earned: (+ (get total-earned current-rep) earnings),
                        last-updated: stacks-block-height
                    }
                )
            )
            
            (ok true)
        )
    )
)

;; Set user bio and profile information
(define-public (set-user-profile (bio (string-utf8 200)) (specialties (list 5 (string-ascii 20))))
    (begin
        ;; Initialize user if needed
        (initialize-user-if-needed tx-sender)
        
        (let 
            (
                (current-rep (unwrap! (map-get? user-reputation tx-sender) ERR_NOT_FOUND))
            )
            
            ;; Update profile
            (map-set user-reputation tx-sender 
                (merge current-rep 
                    {
                        bio: bio,
                        specialties: specialties,
                        last-updated: stacks-block-height
                    }
                )
            )
            
            (ok true)
        )
    )
)

;; Rate a task (can be called by task creator or worker)
(define-public (rate-task (task-id uint) (rating uint) (is-creator bool))
    (begin
        ;; Validation
        (asserts! (<= rating u100) ERR_INVALID_SCORE)
        
        (let 
            (
                (current-rating (default-to 
                    {creator-rating: none, worker-rating: none, avg-rating: u0, rated-by-creator: false, rated-by-worker: false}
                    (map-get? task-ratings task-id)
                ))
            )
            
            ;; Prevent double rating by same party
            (if is-creator
                (asserts! (not (get rated-by-creator current-rating)) ERR_ALREADY_EXISTS)
                (asserts! (not (get rated-by-worker current-rating)) ERR_ALREADY_EXISTS)
            )
            
            (let 
                (
                    (new-rating 
                        (if is-creator
                            (merge current-rating 
                                {
                                    creator-rating: (some rating),
                                    rated-by-creator: true
                                }
                            )
                            (merge current-rating 
                                {
                                    worker-rating: (some rating),
                                    rated-by-worker: true
                                }
                            )
                        )
                    )
                    (avg-rating
                        (match (get creator-rating new-rating)
                            creator-r (match (get worker-rating new-rating)
                                worker-r (/ (+ creator-r worker-r) u2)
                                rating
                            )
                            (match (get worker-rating new-rating)
                                worker-r worker-r
                                rating
                            )
                        )
                    )
                )
                
                ;; Update task rating
                (map-set task-ratings task-id 
                    (merge new-rating {avg-rating: avg-rating})
                )
                
                (ok avg-rating)
            )
        )
    )
)

;; Admin function to adjust reputation (emergency use only)
(define-public (admin-adjust-reputation (user principal) (new-score uint))
    (begin
        ;; Only admin can call this
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (asserts! (<= new-score MAX_REPUTATION) ERR_INVALID_SCORE)
        
        ;; Initialize user if needed
        (initialize-user-if-needed user)
        
        (let 
            (
                (current-rep (unwrap! (map-get? user-reputation user) ERR_NOT_FOUND))
            )
            
            ;; Update reputation
            (map-set user-reputation user 
                (merge current-rep 
                    {
                        score: new-score,
                        last-updated: stacks-block-height
                    }
                )
            )
            
            ;; Check milestones
            (check-milestones user new-score)
            
            (ok true)
        )
    )
)

;; Read-only Functions

;; Get user reputation score
(define-read-only (get-reputation (user principal))
    (match (map-get? user-reputation user)
        rep (get score rep)
        INITIAL_REPUTATION
    )
)

;; Get detailed user statistics
(define-read-only (get-user-stats (user principal))
    (default-to 
        {
            score: INITIAL_REPUTATION,
            tasks-completed: u0,
            tasks-created: u0,
            total-earned: u0,
            total-paid: u0,
            completion-rate: u100,
            average-rating: u75,
            last-updated: u0,
            bio: u"",
            specialties: (list)
        }
        (map-get? user-reputation user)
    )
)

;; Get user bio
(define-read-only (get-user-bio (user principal))
    (match (map-get? user-reputation user)
        rep (get bio rep)
        u""
    )
)

;; Get user specialties
(define-read-only (get-user-specialties (user principal))
    (match (map-get? user-reputation user)
        rep (get specialties rep)
        (list)
    )
)

;; Get user milestones
(define-read-only (get-user-milestones (user principal))
    (default-to 
        {bronze-achieved: false, silver-achieved: false, gold-achieved: false, platinum-achieved: false, milestone-rewards: u0}
        (map-get? reputation-milestones user)
    )
)

;; Get task rating
(define-read-only (get-task-rating (task-id uint))
    (map-get? task-ratings task-id)
)

;; Get user activity history (recent activities)
(define-read-only (get-user-activity (user principal) (activity-id uint))
    (map-get? user-activity {user: user, activity-id: activity-id})
)

;; Get user activity count
(define-read-only (get-user-activity-count (user principal))
    (default-to u0 (map-get? user-activity-counter user))
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-users: (var-get total-users),
        reputation-updates: (var-get reputation-updates),
        contract-admin: (var-get contract-admin)
    }
)

;; Check if user meets reputation requirement
(define-read-only (meets-reputation-requirement (user principal) (min-reputation uint))
    (>= (get-reputation user) min-reputation)
)

;; title: reputation-system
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

