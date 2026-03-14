;; InkDAO - Interactive Storytelling Governance
;; Writers and readers co-govern narrative direction on-chain.
;; Members stake INK tokens to vote on story arcs, chapters, and plot decisions.

;; =============================================================================
;; CONSTANTS
;; =============================================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-NOT-MEMBER              (err u101))
(define-constant ERR-ALREADY-MEMBER         (err u102))
(define-constant ERR-INSUFFICIENT-STAKE     (err u103))
(define-constant ERR-STORY-NOT-FOUND        (err u104))
(define-constant ERR-CHAPTER-NOT-FOUND      (err u105))
(define-constant ERR-PROPOSAL-NOT-FOUND     (err u106))
(define-constant ERR-PROPOSAL-EXPIRED       (err u107))
(define-constant ERR-PROPOSAL-ACTIVE        (err u108))
(define-constant ERR-ALREADY-VOTED          (err u109))
(define-constant ERR-VOTING-CLOSED          (err u110))
(define-constant ERR-QUORUM-NOT-MET         (err u111))
(define-constant ERR-INVALID-PARAM          (err u112))
(define-constant ERR-STORY-CLOSED           (err u113))
(define-constant ERR-CHAPTER-LOCKED         (err u114))
(define-constant ERR-ZERO-AMOUNT            (err u115))
(define-constant ERR-TRANSFER-FAILED        (err u116))
(define-constant ERR-ALREADY-SUBMITTED      (err u117))
(define-constant ERR-NOT-WRITER             (err u118))
(define-constant ERR-COOLDOWN-ACTIVE        (err u119))

;; Membership tiers
(define-constant TIER-READER  u1)  ;; 10   INK  - read + vote on open proposals
(define-constant TIER-WRITER  u2)  ;; 100  INK  - propose chapters + vote
(define-constant TIER-EDITOR  u3)  ;; 500  INK  - curate stories + veto minor proposals
(define-constant TIER-LORE-KEEPER u4) ;; 1000 INK - full governance rights

;; Minimum stake per tier (in micro-INK, 6 decimals)
(define-constant STAKE-READER      u10000000)    ;; 10 INK
(define-constant STAKE-WRITER      u100000000)   ;; 100 INK
(define-constant STAKE-EDITOR      u500000000)   ;; 500 INK
(define-constant STAKE-LORE-KEEPER u1000000000)  ;; 1000 INK

;; Governance parameters
(define-constant VOTING-PERIOD-BLOCKS    u1008)  ;; ~7 days at ~10 min/block
(define-constant QUORUM-PERCENT          u20)    ;; 20% of total staked weight
(define-constant APPROVAL-PERCENT        u51)    ;; simple majority
(define-constant EDITOR-APPROVAL-PERCENT u67)    ;; supermajority for editor proposals
(define-constant SUBMISSION-COOLDOWN     u144)   ;; ~1 day between chapter submissions per writer
(define-constant MAX-CHOICES-PER-PROPOSAL u5)
(define-constant MAX-TITLE-LEN           u64)
(define-constant MAX-SUMMARY-LEN         u256)
(define-constant TREASURY-FEE-BPS        u200)   ;; 2% of stakes go to treasury on unstake

;; Proposal types
(define-constant PROPOSAL-TYPE-ARC        u1)  ;; new story arc
(define-constant PROPOSAL-TYPE-CHAPTER    u2)  ;; competing chapter submissions
(define-constant PROPOSAL-TYPE-RETCON     u3)  ;; edit/correct past chapter
(define-constant PROPOSAL-TYPE-PARAM      u4)  ;; governance parameter change
(define-constant PROPOSAL-TYPE-TREASURY   u5)  ;; spend from treasury

;; =============================================================================
;; FUNGIBLE TOKEN - INK
;; =============================================================================

(define-fungible-token ink-token)

;; =============================================================================
;; DATA VARS
;; =============================================================================

(define-data-var total-staked          uint u0)
(define-data-var total-members         uint u0)
(define-data-var story-counter         uint u0)
(define-data-var chapter-counter       uint u0)
(define-data-var proposal-counter      uint u0)
(define-data-var submission-counter    uint u0)
(define-data-var treasury-balance      uint u0)
(define-data-var dao-paused            bool false)

;; Mutable governance params (can be changed via PROPOSAL-TYPE-PARAM)
(define-data-var param-voting-period   uint VOTING-PERIOD-BLOCKS)
(define-data-var param-quorum-percent  uint QUORUM-PERCENT)
(define-data-var param-approval-pct    uint APPROVAL-PERCENT)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Member registry
(define-map members
  { member: principal }
  {
    tier:            uint,
    staked:          uint,
    joined-at:       uint,   ;; stacks-block-height at join time
    stories-started: uint,
    chapters-won:    uint,
    votes-cast:      uint,
    reputation:      uint    ;; earned through winning proposals
  }
)

;; Stories - top-level narrative containers
(define-map stories
  { story-id: uint }
  {
    title:          (string-ascii 64),
    summary:        (string-ascii 256),
    creator:        principal,
    created-at:     uint,
    active-chapter: uint,   ;; current chapter being written
    total-chapters: uint,
    status:         uint,   ;; 0=draft 1=active 2=completed 3=archived
    genre:          (string-ascii 32),
    total-votes:    uint
  }
)

;; Chapters - finalized narrative segments
(define-map chapters
  { chapter-id: uint }
  {
    story-id:       uint,
    chapter-num:    uint,
    title:          (string-ascii 64),
    summary:        (string-ascii 256),
    content-hash:   (buff 32),   ;; hash of off-chain content (IPFS CID or similar)
    author:         principal,
    finalized-at:   uint,
    votes-received: uint,
    locked:         bool         ;; locked chapters cannot be retconned without supermajority
  }
)

;; Chapter submissions - competing drafts for the next chapter
(define-map submissions
  { submission-id: uint }
  {
    story-id:       uint,
    chapter-num:    uint,
    title:          (string-ascii 64),
    summary:        (string-ascii 256),
    content-hash:   (buff 32),
    author:         principal,
    submitted-at:   uint,
    vote-count:     uint,
    active:         bool
  }
)

;; Governance proposals
(define-map proposals
  { proposal-id: uint }
  {
    proposal-type:  uint,
    story-id:       uint,   ;; 0 if DAO-wide
    title:          (string-ascii 64),
    summary:        (string-ascii 256),
    proposer:       principal,
    created-at:     uint,
    voting-ends-at: uint,
    status:         uint,   ;; 0=active 1=passed 2=failed 3=cancelled 4=executed
    votes-for:      uint,
    votes-against:  uint,
    quorum-weight:  uint,   ;; snapshot of total-staked at creation
    winning-choice: uint,   ;; for chapter votes, the winning submission-id
    param-key:      (string-ascii 32), ;; for PROPOSAL-TYPE-PARAM
    param-value:    uint               ;; for PROPOSAL-TYPE-PARAM
  }
)

;; Vote records - prevent double-voting
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    choice:  uint,    ;; 1=for/choice-id 2=against for binary; submission-id for chapter
    weight:  uint,    ;; staked amount at time of vote
    cast-at: uint
  }
)

;; Track which proposals exist for a story
(define-map story-proposals
  { story-id: uint, proposal-id: uint }
  { exists: bool }
)

;; Track submissions per story+chapter
(define-map story-chapter-submissions
  { story-id: uint, chapter-num: uint, submission-id: uint }
  { exists: bool }
)

;; Track last submission block per writer (cooldown)
(define-map writer-last-submission
  { writer: principal }
  { last-block: uint }
)

;; Treasury spending proposals
(define-map treasury-proposals
  { proposal-id: uint }
  {
    recipient: principal,
    amount:    uint,
    memo:      (string-ascii 64)
  }
)

;; =============================================================================
;; PRIVATE HELPERS
;; =============================================================================

(define-private (is-dao-active)
  (not (var-get dao-paused))
)

(define-private (get-member-tier (staked-amount uint))
  (if (>= staked-amount STAKE-LORE-KEEPER)
    TIER-LORE-KEEPER
    (if (>= staked-amount STAKE-EDITOR)
      TIER-EDITOR
      (if (>= staked-amount STAKE-WRITER)
        TIER-WRITER
        (if (>= staked-amount STAKE-READER)
          TIER-READER
          u0)))))

(define-private (is-member (addr principal))
  (is-some (map-get? members { member: addr }))
)

(define-private (get-stake (addr principal))
  (match (map-get? members { member: addr })
    info (get staked info)
    u0)
)

(define-private (get-tier (addr principal))
  (match (map-get? members { member: addr })
    info (get tier info)
    u0)
)

(define-private (calculate-fee (amount uint))
  (/ (* amount TREASURY-FEE-BPS) u10000)
)

;; =============================================================================
;; MEMBERSHIP - STAKE / UNSTAKE
;; =============================================================================

;; Join InkDAO by staking INK tokens
(define-public (join-dao (stake-amount uint))
  (let
    (
      (caller tx-sender)
      (tier   (get-member-tier stake-amount))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-member caller)) ERR-ALREADY-MEMBER)
    (asserts! (>= stake-amount STAKE-READER) ERR-INSUFFICIENT-STAKE)
    (try! (ft-transfer? ink-token stake-amount caller (as-contract tx-sender)))
    (map-set members
      { member: caller }
      {
        tier:            tier,
        staked:          stake-amount,
        joined-at:       stacks-block-height,
        stories-started: u0,
        chapters-won:    u0,
        votes-cast:      u0,
        reputation:      u0
      }
    )
    (var-set total-staked  (+ (var-get total-staked) stake-amount))
    (var-set total-members (+ (var-get total-members) u1))
    (ok tier)
  )
)

;; Increase stake (upgrades tier if threshold crossed)
(define-public (add-stake (additional uint))
  (let
    (
      (caller    tx-sender)
      (info      (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (new-stake (+ (get staked info) additional))
      (new-tier  (get-member-tier new-stake))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (> additional u0) ERR-ZERO-AMOUNT)
    (try! (ft-transfer? ink-token additional caller (as-contract tx-sender)))
    (map-set members { member: caller }
      (merge info { staked: new-stake, tier: new-tier })
    )
    (var-set total-staked (+ (var-get total-staked) additional))
    (ok new-tier)
  )
)

;; Unstake and leave (or reduce stake). A small treasury fee is applied.
(define-public (unstake (amount uint))
  (let
    (
      (caller    tx-sender)
      (info      (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (staked    (get staked info))
      (fee       (calculate-fee amount))
      (net       (- amount fee))
      (remaining (- staked amount))
      (new-tier  (get-member-tier remaining))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (asserts! (<= amount staked) ERR-INSUFFICIENT-STAKE)
    (try! (as-contract (ft-transfer? ink-token net (as-contract tx-sender) caller)))
    (var-set treasury-balance (+ (var-get treasury-balance) fee))
    (var-set total-staked     (- (var-get total-staked) amount))
    (if (is-eq remaining u0)
      (begin
        (map-delete members { member: caller })
        (var-set total-members (- (var-get total-members) u1))
      )
      (map-set members { member: caller }
        (merge info { staked: remaining, tier: new-tier })
      )
    )
    (ok net)
  )
)

;; =============================================================================
;; TOKEN MINTING (owner only - for bootstrapping / future distribution)
;; =============================================================================

(define-public (mint-ink (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (ft-mint? ink-token amount recipient)
  )
)

;; Standard FT transfer
(define-public (transfer-ink
    (amount    uint)
    (sender    principal)
    (recipient principal)
    (memo      (optional (buff 34))))
  (begin
    (asserts! (is-eq tx-sender sender) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (try! (ft-transfer? ink-token amount sender recipient))
    (match memo m (print m) 0x)
    (ok true)
  )
)

;; =============================================================================
;; STORY MANAGEMENT
;; =============================================================================

;; Create a new story (requires WRITER tier or above)
(define-public (create-story
    (title   (string-ascii 64))
    (summary (string-ascii 256))
    (genre   (string-ascii 32)))
  (let
    (
      (caller tx-sender)
      (info   (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (sid    (+ (var-get story-counter) u1))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (>= (get tier info) TIER-WRITER) ERR-NOT-WRITER)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (var-set story-counter sid)
    (map-set stories { story-id: sid }
      {
        title:          title,
        summary:        summary,
        creator:        caller,
        created-at:     stacks-block-height,
        active-chapter: u1,
        total-chapters: u0,
        status:         u1,
        genre:          genre,
        total-votes:    u0
      }
    )
    (map-set members { member: caller }
      (merge info { stories-started: (+ (get stories-started info) u1) })
    )
    (ok sid)
  )
)

;; Archive a story (creator or LORE-KEEPER only)
(define-public (archive-story (story-id uint))
  (let
    (
      (caller tx-sender)
      (story  (unwrap! (map-get? stories { story-id: story-id }) ERR-STORY-NOT-FOUND))
    )
    (asserts!
      (or (is-eq caller (get creator story))
          (>= (get-tier caller) TIER-LORE-KEEPER))
      ERR-NOT-AUTHORIZED)
    (map-set stories { story-id: story-id }
      (merge story { status: u3 })
    )
    (ok true)
  )
)

;; =============================================================================
;; CHAPTER SUBMISSIONS
;; =============================================================================

;; Submit a draft chapter for community voting
(define-public (submit-chapter
    (story-id     uint)
    (chapter-num  uint)
    (title        (string-ascii 64))
    (summary      (string-ascii 256))
    (content-hash (buff 32)))
  (let
    (
      (caller   tx-sender)
      (info     (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (story    (unwrap! (map-get? stories { story-id: story-id }) ERR-STORY-NOT-FOUND))
      (last-sub (default-to { last-block: u0 }
                  (map-get? writer-last-submission { writer: caller })))
      (sub-id   (+ (var-get submission-counter) u1))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (>= (get tier info) TIER-WRITER) ERR-NOT-WRITER)
    (asserts! (is-eq (get status story) u1) ERR-STORY-CLOSED)
    (asserts! (is-eq chapter-num (get active-chapter story)) ERR-INVALID-PARAM)
    (asserts!
      (>= stacks-block-height
          (+ (get last-block last-sub) SUBMISSION-COOLDOWN))
      ERR-COOLDOWN-ACTIVE)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (var-set submission-counter sub-id)
    (map-set submissions { submission-id: sub-id }
      {
        story-id:     story-id,
        chapter-num:  chapter-num,
        title:        title,
        summary:      summary,
        content-hash: content-hash,
        author:       caller,
        submitted-at: stacks-block-height,
        vote-count:   u0,
        active:       true
      }
    )
    (map-set story-chapter-submissions
      { story-id: story-id, chapter-num: chapter-num, submission-id: sub-id }
      { exists: true }
    )
    (map-set writer-last-submission { writer: caller } { last-block: stacks-block-height })
    (ok sub-id)
  )
)

;; =============================================================================
;; GOVERNANCE PROPOSALS
;; =============================================================================

;; Create a binary (for/against) proposal - arc, retcon, param, treasury
(define-public (create-proposal
    (proposal-type uint)
    (story-id      uint)
    (title         (string-ascii 64))
    (summary       (string-ascii 256))
    (param-key     (string-ascii 32))
    (param-value   uint))
  (let
    (
      (caller  tx-sender)
      (info    (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (pid     (+ (var-get proposal-counter) u1))
      (end-blk (+ stacks-block-height (var-get param-voting-period)))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    ;; Retcon and governance changes require EDITOR+
    (if (or (is-eq proposal-type PROPOSAL-TYPE-RETCON)
            (is-eq proposal-type PROPOSAL-TYPE-PARAM)
            (is-eq proposal-type PROPOSAL-TYPE-TREASURY))
      (asserts! (>= (get tier info) TIER-EDITOR) ERR-NOT-AUTHORIZED)
      (asserts! (>= (get tier info) TIER-WRITER) ERR-NOT-AUTHORIZED)
    )
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts!
      (or (is-eq proposal-type PROPOSAL-TYPE-ARC)
          (is-eq proposal-type PROPOSAL-TYPE-RETCON)
          (is-eq proposal-type PROPOSAL-TYPE-PARAM)
          (is-eq proposal-type PROPOSAL-TYPE-TREASURY))
      ERR-INVALID-PARAM)
    (var-set proposal-counter pid)
    (map-set proposals { proposal-id: pid }
      {
        proposal-type:  proposal-type,
        story-id:       story-id,
        title:          title,
        summary:        summary,
        proposer:       caller,
        created-at:     stacks-block-height,
        voting-ends-at: end-blk,
        status:         u0,
        votes-for:      u0,
        votes-against:  u0,
        quorum-weight:  (var-get total-staked),
        winning-choice: u0,
        param-key:      param-key,
        param-value:    param-value
      }
    )
    (if (> story-id u0)
      (map-set story-proposals { story-id: story-id, proposal-id: pid } { exists: true })
      false
    )
    (ok pid)
  )
)

;; Create a chapter-selection proposal (multiple competing submissions go to a vote)
(define-public (create-chapter-proposal
    (story-id    uint)
    (chapter-num uint)
    (title       (string-ascii 64))
    (summary     (string-ascii 256)))
  (let
    (
      (caller  tx-sender)
      (info    (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (story   (unwrap! (map-get? stories { story-id: story-id }) ERR-STORY-NOT-FOUND))
      (pid     (+ (var-get proposal-counter) u1))
      (end-blk (+ stacks-block-height (var-get param-voting-period)))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (>= (get tier info) TIER-WRITER) ERR-NOT-WRITER)
    (asserts! (is-eq (get status story) u1) ERR-STORY-CLOSED)
    (asserts! (is-eq chapter-num (get active-chapter story)) ERR-INVALID-PARAM)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (var-set proposal-counter pid)
    (map-set proposals { proposal-id: pid }
      {
        proposal-type:  PROPOSAL-TYPE-CHAPTER,
        story-id:       story-id,
        title:          title,
        summary:        summary,
        proposer:       caller,
        created-at:     stacks-block-height,
        voting-ends-at: end-blk,
        status:         u0,
        votes-for:      u0,
        votes-against:  u0,
        quorum-weight:  (var-get total-staked),
        winning-choice: u0,
        param-key:      "",
        param-value:    u0
      }
    )
    (map-set story-proposals { story-id: story-id, proposal-id: pid } { exists: true })
    (ok pid)
  )
)

;; =============================================================================
;; VOTING
;; =============================================================================

;; Vote on a binary proposal (choice u1=for, u2=against)
(define-public (vote-binary (proposal-id uint) (choice uint))
  (let
    (
      (caller   tx-sender)
      (info     (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (weight   (get staked info))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) u0) ERR-VOTING-CLOSED)
    (asserts! (<= stacks-block-height (get voting-ends-at proposal)) ERR-PROPOSAL-EXPIRED)
    (asserts! (or (is-eq choice u1) (is-eq choice u2)) ERR-INVALID-PARAM)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: caller })) ERR-ALREADY-VOTED)
    (asserts! (not (is-eq (get proposal-type proposal) PROPOSAL-TYPE-CHAPTER)) ERR-INVALID-PARAM)
    (map-set votes { proposal-id: proposal-id, voter: caller }
      { choice: choice, weight: weight, cast-at: stacks-block-height }
    )
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal
        {
          votes-for:     (if (is-eq choice u1) (+ (get votes-for proposal) weight)     (get votes-for proposal)),
          votes-against: (if (is-eq choice u2) (+ (get votes-against proposal) weight) (get votes-against proposal))
        }
      )
    )
    (map-set members { member: caller }
      (merge info { votes-cast: (+ (get votes-cast info) u1) })
    )
    (ok true)
  )
)

;; Vote on a chapter proposal by picking a submission-id
(define-public (vote-chapter (proposal-id uint) (submission-id uint))
  (let
    (
      (caller     tx-sender)
      (info       (unwrap! (map-get? members { member: caller }) ERR-NOT-MEMBER))
      (proposal   (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (submission (unwrap! (map-get? submissions { submission-id: submission-id }) ERR-CHAPTER-NOT-FOUND))
      (weight     (get staked info))
    )
    (asserts! (is-dao-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-CHAPTER) ERR-INVALID-PARAM)
    (asserts! (is-eq (get status proposal) u0) ERR-VOTING-CLOSED)
    (asserts! (<= stacks-block-height (get voting-ends-at proposal)) ERR-PROPOSAL-EXPIRED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: caller })) ERR-ALREADY-VOTED)
    ;; Ensure the submission belongs to the same story as this proposal
    (asserts! (is-eq (get story-id submission) (get story-id proposal)) ERR-INVALID-PARAM)
    (asserts! (get active submission) ERR-INVALID-PARAM)
    (map-set votes { proposal-id: proposal-id, voter: caller }
      { choice: submission-id, weight: weight, cast-at: stacks-block-height }
    )
    ;; Accumulate vote weight on the submission
    (map-set submissions { submission-id: submission-id }
      (merge submission { vote-count: (+ (get vote-count submission) weight) })
    )
    ;; Track total participation and update leading choice
    (let ((updated-sub-count (+ (get vote-count submission) weight)))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal
          {
            votes-for: (+ (get votes-for proposal) weight),
            winning-choice:
              (let ((current-winner (get winning-choice proposal)))
                (if (is-eq current-winner u0)
                  submission-id
                  (let ((winner-count
                          (match (map-get? submissions { submission-id: current-winner })
                            ws (get vote-count ws)
                            u0)))
                    (if (> updated-sub-count winner-count)
                      submission-id
                      current-winner))))
          }
        )
      )
    )
    (map-set members { member: caller }
      (merge info { votes-cast: (+ (get votes-cast info) u1) })
    )
    (ok true)
  )
)

;; =============================================================================
;; FINALIZING PROPOSALS
;; =============================================================================

;; Finalize a binary proposal after voting period ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal      (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (quorum-weight (get quorum-weight proposal))
      (total-votes   (+ (get votes-for proposal) (get votes-against proposal)))
      (quorum-needed (/ (* quorum-weight (var-get param-quorum-percent)) u100))
    )
    (asserts! (is-eq (get status proposal) u0) ERR-VOTING-CLOSED)
    (asserts! (> stacks-block-height (get voting-ends-at proposal)) ERR-PROPOSAL-ACTIVE)
    (asserts! (not (is-eq (get proposal-type proposal) PROPOSAL-TYPE-CHAPTER)) ERR-INVALID-PARAM)
    (let
      (
        (passed (and
          (>= total-votes quorum-needed)
          (>= (* (get votes-for proposal) u100)
              (* total-votes (var-get param-approval-pct)))))
        (new-status (if passed u1 u2))
      )
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { status: new-status })
      )
      (ok passed)
    )
  )
)

;; Finalize and execute a chapter proposal - crowns winning submission as a new chapter
(define-public (finalize-chapter-proposal (proposal-id uint))
  (let
    (
      (proposal      (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (quorum-weight (get quorum-weight proposal))
      (total-votes   (get votes-for proposal))
      (quorum-needed (/ (* quorum-weight (var-get param-quorum-percent)) u100))
      (story-id      (get story-id proposal))
    )
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-CHAPTER) ERR-INVALID-PARAM)
    (asserts! (is-eq (get status proposal) u0) ERR-VOTING-CLOSED)
    (asserts! (> stacks-block-height (get voting-ends-at proposal)) ERR-PROPOSAL-ACTIVE)
    (asserts! (>= total-votes quorum-needed) ERR-QUORUM-NOT-MET)
    (let
      (
        (winning-sub-id (get winning-choice proposal))
        (winning-sub    (unwrap! (map-get? submissions { submission-id: winning-sub-id }) ERR-CHAPTER-NOT-FOUND))
        (story          (unwrap! (map-get? stories { story-id: story-id }) ERR-STORY-NOT-FOUND))
        (new-chapter-id (+ (var-get chapter-counter) u1))
        (author-info    (unwrap! (map-get? members { member: (get author winning-sub) }) ERR-NOT-MEMBER))
      )
      (var-set chapter-counter new-chapter-id)
      ;; Commit the winning submission as a finalized chapter
      (map-set chapters { chapter-id: new-chapter-id }
        {
          story-id:       story-id,
          chapter-num:    (get chapter-num winning-sub),
          title:          (get title winning-sub),
          summary:        (get summary winning-sub),
          content-hash:   (get content-hash winning-sub),
          author:         (get author winning-sub),
          finalized-at:   stacks-block-height,
          votes-received: (get vote-count winning-sub),
          locked:         false
        }
      )
      ;; Advance story to next chapter
      (map-set stories { story-id: story-id }
        (merge story
          {
            active-chapter: (+ (get active-chapter story) u1),
            total-chapters: (+ (get total-chapters story) u1),
            total-votes:    (+ (get total-votes story) total-votes)
          }
        )
      )
      ;; Award reputation to the winning author
      (map-set members { member: (get author winning-sub) }
        (merge author-info
          {
            chapters-won: (+ (get chapters-won author-info) u1),
            reputation:   (+ (get reputation author-info) u10)
          }
        )
      )
      ;; Mark proposal as executed
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { status: u4 })
      )
      (ok new-chapter-id)
    )
  )
)

;; Execute a passed PARAM proposal to update mutable governance parameters
(define-public (execute-param-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-PARAM) ERR-INVALID-PARAM)
    (asserts! (is-eq (get status proposal) u1) ERR-VOTING-CLOSED) ;; must be "passed"
    (let
      (
        (key (get param-key proposal))
        (val (get param-value proposal))
      )
      (if (is-eq key "voting-period")
        (begin (var-set param-voting-period val) (ok true))
        (if (is-eq key "quorum-percent")
          (begin
            (asserts! (and (>= val u5) (<= val u51)) ERR-INVALID-PARAM)
            (var-set param-quorum-percent val)
            (ok true)
          )
          (if (is-eq key "approval-pct")
            (begin
              (asserts! (and (>= val u51) (<= val u90)) ERR-INVALID-PARAM)
              (var-set param-approval-pct val)
              (ok true)
            )
            ERR-INVALID-PARAM
          )
        )
      )
    )
  )
)

;; Attach treasury spend details when creating a TREASURY proposal
(define-public (attach-treasury-details
    (proposal-id uint)
    (recipient   principal)
    (amount      uint)
    (memo        (string-ascii 64)))
  (let
    (
      (caller   tx-sender)
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts! (is-eq caller (get proposer proposal)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-TREASURY) ERR-INVALID-PARAM)
    (asserts! (is-eq (get status proposal) u0) ERR-VOTING-CLOSED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (map-set treasury-proposals { proposal-id: proposal-id }
      { recipient: recipient, amount: amount, memo: memo }
    )
    (ok true)
  )
)

;; Execute a passed TREASURY proposal - send INK from DAO treasury to recipient
(define-public (execute-treasury-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (t-prop   (unwrap! (map-get? treasury-proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (amount   (get amount t-prop))
    )
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-TREASURY) ERR-INVALID-PARAM)
    (asserts! (is-eq (get status proposal) u1) ERR-VOTING-CLOSED)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-STAKE)
    (try! (as-contract (ft-transfer? ink-token amount (as-contract tx-sender) (get recipient t-prop))))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal { status: u4 })
    )
    (ok amount)
  )
)

;; =============================================================================
;; ADMIN / EMERGENCY
;; =============================================================================

;; Pause or unpause the DAO (contract owner only)
(define-public (set-dao-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set dao-paused paused)
    (ok true)
  )
)

;; Lock a finalized chapter against retcons (EDITOR+ only)
(define-public (lock-chapter (chapter-id uint))
  (let
    (
      (caller  tx-sender)
      (chapter (unwrap! (map-get? chapters { chapter-id: chapter-id }) ERR-CHAPTER-NOT-FOUND))
    )
    (asserts! (>= (get-tier caller) TIER-EDITOR) ERR-NOT-AUTHORIZED)
    (map-set chapters { chapter-id: chapter-id }
      (merge chapter { locked: true })
    )
    (ok true)
  )
)

;; =============================================================================
;; READ-ONLY QUERIES
;; =============================================================================

(define-read-only (get-member-info (addr principal))
  (map-get? members { member: addr })
)

(define-read-only (get-story (story-id uint))
  (map-get? stories { story-id: story-id })
)

(define-read-only (get-chapter (chapter-id uint))
  (map-get? chapters { chapter-id: chapter-id })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-submission (submission-id uint))
  (map-get? submissions { submission-id: submission-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-treasury-proposal (proposal-id uint))
  (map-get? treasury-proposals { proposal-id: proposal-id })
)

(define-read-only (get-dao-stats)
  {
    total-staked:   (var-get total-staked),
    total-members:  (var-get total-members),
    story-count:    (var-get story-counter),
    chapter-count:  (var-get chapter-counter),
    proposal-count: (var-get proposal-counter),
    treasury:       (var-get treasury-balance),
    paused:         (var-get dao-paused)
  }
)

(define-read-only (get-governance-params)
  {
    voting-period:  (var-get param-voting-period),
    quorum-percent: (var-get param-quorum-percent),
    approval-pct:   (var-get param-approval-pct)
  }
)

(define-read-only (get-ink-balance (addr principal))
  (ft-get-balance ink-token addr)
)

;; Returns live vote tallies and quorum status for any proposal
(define-read-only (is-proposal-passing (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (let
        (
          (total-votes   (+ (get votes-for proposal) (get votes-against proposal)))
          (quorum-needed (/ (* (get quorum-weight proposal) (var-get param-quorum-percent)) u100))
        )
        (ok {
          quorum-met:    (>= total-votes quorum-needed),
          majority:      (if (> total-votes u0)
                           (>= (* (get votes-for proposal) u100)
                               (* total-votes (var-get param-approval-pct)))
                           false),
          votes-for:     (get votes-for proposal),
          votes-against: (get votes-against proposal),
          total-votes:   total-votes,
          quorum-needed: quorum-needed
        })
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; How many blocks remain before voting closes (0 if already ended)
(define-read-only (blocks-until-vote-ends (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (let ((ends-at (get voting-ends-at proposal)))
        (ok (if (> ends-at stacks-block-height)
              (- ends-at stacks-block-height)
              u0)))
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; How many blocks a writer must wait before their next submission (0 if ready)
(define-read-only (writer-cooldown-remaining (writer principal))
  (let
    (
      (last         (default-to { last-block: u0 }
                     (map-get? writer-last-submission { writer: writer })))
      (available-at (+ (get last-block last) SUBMISSION-COOLDOWN))
    )
    (if (> available-at stacks-block-height)
      (- available-at stacks-block-height)
      u0)
  )
)
