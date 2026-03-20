;; Pasture - Meat Product Origin and Quality Assurance Protocol
;; Tracks breed, feed, processing, and cold-chain data on a single ledger

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-ANIMAL-NOT-FOUND        (err u101))
(define-constant ERR-ANIMAL-ALREADY-EXISTS   (err u102))
(define-constant ERR-BATCH-NOT-FOUND         (err u103))
(define-constant ERR-BATCH-ALREADY-EXISTS    (err u104))
(define-constant ERR-PRODUCT-NOT-FOUND       (err u105))
(define-constant ERR-PRODUCT-ALREADY-EXISTS  (err u106))
(define-constant ERR-INVALID-STATUS          (err u107))
(define-constant ERR-ALREADY-REGISTERED      (err u108))
(define-constant ERR-NOT-REGISTERED          (err u109))
(define-constant ERR-COLD-CHAIN-VIOLATION    (err u110))
(define-constant ERR-INVALID-TEMP            (err u111))
(define-constant ERR-BATCH-CLOSED            (err u112))
(define-constant ERR-PRODUCT-RECALLED        (err u113))

;; Animal lifecycle statuses
(define-constant STATUS-ALIVE       u1)
(define-constant STATUS-SLAUGHTERED u2)
(define-constant STATUS-PROCESSED   u3)

;; Product statuses
(define-constant PRODUCT-ACTIVE   u1)
(define-constant PRODUCT-SOLD     u2)
(define-constant PRODUCT-RECALLED u3)
(define-constant PRODUCT-EXPIRED  u4)

;; Actor roles
(define-constant ROLE-FARMER      u1)
(define-constant ROLE-PROCESSOR   u2)
(define-constant ROLE-DISTRIBUTOR u3)
(define-constant ROLE-RETAILER    u4)
(define-constant ROLE-INSPECTOR   u5)

;; Temperature safe-range stored as (celsius * 10) + 500 offset
;; This allows representing negatives as uints without signed arithmetic.
;; Examples: -1.0C = (-10 + 500) = 490, 0C = 500, 4.0C = 540
(define-constant TEMP-OFFSET          u500)
(define-constant MAX-SAFE-TEMP-STORED u540) ;; 4.0 C
(define-constant MIN-SAFE-TEMP-STORED u490) ;; -1.0 C

;; ============================================================
;; DATA MAPS AND VARS
;; ============================================================

;; Global counters
(define-data-var next-animal-id  uint u1)
(define-data-var next-batch-id   uint u1)
(define-data-var next-product-id uint u1)
(define-data-var total-animals   uint u0)
(define-data-var total-batches   uint u0)
(define-data-var total-products  uint u0)

;; Registered supply-chain participants
(define-map registered-actors
  principal
  {
    role:          uint,
    name:          (string-ascii 64),
    license-id:    (string-ascii 32),
    registered-at: uint,
    active:        bool
  }
)

;; Animal registry - birth to slaughter
(define-map animals
  uint  ;; animal-id
  {
    animal-id:       uint,
    owner:           principal,
    species:         (string-ascii 32),   ;; e.g. "cattle", "pig", "sheep"
    breed:           (string-ascii 64),   ;; e.g. "Angus", "Hereford"
    birth-date:      uint,                ;; block height at registration
    birth-location:  (string-ascii 128),
    ear-tag:         (string-ascii 32),   ;; physical identifier
    status:          uint,
    registered-at:   uint,
    slaughter-batch: (optional uint)
  }
)

;; Feed records per animal (multiple entries allowed)
(define-map feed-records
  { animal-id: uint, record-index: uint }
  {
    feed-type:       (string-ascii 64),   ;; e.g. "grass-fed", "grain-finished"
    feed-source:     (string-ascii 128),
    start-block:     uint,
    end-block:       (optional uint),
    antibiotic-free: bool,
    hormone-free:    bool,
    organic:         bool,
    recorded-by:     principal,
    recorded-at:     uint
  }
)

(define-map feed-record-count
  uint  ;; animal-id
  uint  ;; count
)

;; Veterinary events per animal
(define-map vet-events
  { animal-id: uint, event-index: uint }
  {
    event-type:      (string-ascii 64),   ;; "vaccination", "treatment", "inspection"
    description:     (string-ascii 256),
    administered-by: (string-ascii 128),
    block-height:    uint,
    recorded-by:     principal
  }
)

(define-map vet-event-count
  uint  ;; animal-id
  uint  ;; count
)

;; Slaughter batches - group of animals processed together
(define-map slaughter-batches
  uint  ;; batch-id
  {
    batch-id:         uint,
    processor:        principal,
    facility-name:    (string-ascii 128),
    facility-license: (string-ascii 32),
    slaughter-date:   uint,
    inspection-pass:  bool,
    inspector:        (optional principal),
    inspection-notes: (string-ascii 256),
    closed:           bool,
    animal-count:     uint,
    created-at:       uint
  }
)

;; Indexed list of animals in each batch
(define-map batch-animals
  { batch-id: uint, index: uint }
  uint  ;; animal-id
)

;; Packaged meat products derived from a batch
(define-map products
  uint  ;; product-id
  {
    product-id:     uint,
    batch-id:       uint,
    animal-id:      uint,
    cut-type:       (string-ascii 64),   ;; e.g. "ribeye", "ground-beef", "loin"
    weight-grams:   uint,
    grade:          (string-ascii 16),   ;; e.g. "prime", "choice", "select"
    packaged-at:    uint,
    use-by-block:   uint,
    packaged-by:    principal,
    current-holder: principal,
    status:         uint,
    recall-reason:  (optional (string-ascii 256))
  }
)

;; Cold-chain temperature log per product
;; temp-stored encoding: (actual-celsius * 10) + 500
(define-map cold-chain-log
  { product-id: uint, log-index: uint }
  {
    temp-stored:  uint,
    location:     (string-ascii 128),
    holder:       principal,
    block-height: uint,
    within-range: bool
  }
)

(define-map cold-chain-log-count
  uint  ;; product-id
  uint  ;; count
)

(define-map cold-chain-violations
  uint  ;; product-id
  uint  ;; violation count
)

;; Custody transfer history
(define-map transfer-history
  { product-id: uint, transfer-index: uint }
  {
    from:          principal,
    to:            principal,
    block-height:  uint,
    transfer-type: (string-ascii 32)   ;; "distribution", "retail", "sale"
  }
)

(define-map transfer-count
  uint  ;; product-id
  uint  ;; count
)

;; Certifications for animals ("animal") or products ("product")
(define-map certifications
  { entity-type: (string-ascii 8), entity-id: uint, cert-index: uint }
  {
    cert-type:   (string-ascii 64),   ;; e.g. "organic", "grass-fed", "halal"
    issuer:      (string-ascii 128),
    issued-at:   uint,
    expires-at:  (optional uint),
    cert-hash:   (string-ascii 64),   ;; off-chain document hash
    recorded-by: principal
  }
)

(define-map certification-count
  { entity-type: (string-ascii 8), entity-id: uint }
  uint
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-registered-actor (actor principal))
  (match (map-get? registered-actors actor)
    entry (get active entry)
    false
  )
)

(define-private (has-role (actor principal) (role uint))
  (match (map-get? registered-actors actor)
    entry (and (is-eq (get role entry) role) (get active entry))
    false
  )
)

(define-private (is-farmer      (actor principal)) (has-role actor ROLE-FARMER))
(define-private (is-processor   (actor principal)) (has-role actor ROLE-PROCESSOR))
(define-private (is-distributor (actor principal)) (has-role actor ROLE-DISTRIBUTOR))
(define-private (is-retailer    (actor principal)) (has-role actor ROLE-RETAILER))
(define-private (is-inspector   (actor principal)) (has-role actor ROLE-INSPECTOR))

(define-private (temp-within-range (temp-stored uint))
  (and
    (>= temp-stored MIN-SAFE-TEMP-STORED)
    (<= temp-stored MAX-SAFE-TEMP-STORED)
  )
)

;; ============================================================
;; ACTOR REGISTRATION
;; ============================================================

;; Register a supply-chain participant (self-registration)
(define-public (register-actor
    (role       uint)
    (name       (string-ascii 64))
    (license-id (string-ascii 32)))
  (begin
    (asserts! (is-none (map-get? registered-actors tx-sender)) ERR-ALREADY-REGISTERED)
    (asserts! (and (>= role u1) (<= role u5)) ERR-INVALID-STATUS)
    (map-set registered-actors tx-sender {
      role:          role,
      name:          name,
      license-id:    license-id,
      registered-at: stacks-block-height,
      active:        true
    })
    (ok true)
  )
)

;; Deactivate an actor (contract owner only)
(define-public (deactivate-actor (actor principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? registered-actors actor)) ERR-NOT-REGISTERED)
    (map-set registered-actors actor
      (merge (unwrap-panic (map-get? registered-actors actor)) { active: false })
    )
    (ok true)
  )
)

;; ============================================================
;; ANIMAL REGISTRATION AND LIFECYCLE
;; ============================================================

;; Register a new animal on-chain
(define-public (register-animal
    (species        (string-ascii 32))
    (breed          (string-ascii 64))
    (birth-location (string-ascii 128))
    (ear-tag        (string-ascii 32)))
  (let ((animal-id (var-get next-animal-id)))
    (asserts! (is-farmer tx-sender) ERR-NOT-AUTHORIZED)
    (map-set animals animal-id {
      animal-id:       animal-id,
      owner:           tx-sender,
      species:         species,
      breed:           breed,
      birth-date:      stacks-block-height,
      birth-location:  birth-location,
      ear-tag:         ear-tag,
      status:          STATUS-ALIVE,
      registered-at:   stacks-block-height,
      slaughter-batch: none
    })
    (map-set feed-record-count animal-id u0)
    (map-set vet-event-count   animal-id u0)
    (var-set next-animal-id (+ animal-id u1))
    (var-set total-animals  (+ (var-get total-animals) u1))
    (ok animal-id)
  )
)

;; Transfer animal ownership between registered farmers
(define-public (transfer-animal-ownership (animal-id uint) (new-owner principal))
  (let ((animal (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner animal)) ERR-NOT-AUTHORIZED)
    (asserts! (is-farmer new-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status animal) STATUS-ALIVE) ERR-INVALID-STATUS)
    (map-set animals animal-id (merge animal { owner: new-owner }))
    (ok true)
  )
)

;; ============================================================
;; FEED RECORDS
;; ============================================================

;; Open a new feed record for an animal
(define-public (add-feed-record
    (animal-id       uint)
    (feed-type       (string-ascii 64))
    (feed-source     (string-ascii 128))
    (antibiotic-free bool)
    (hormone-free    bool)
    (organic         bool))
  (let (
    (animal    (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND))
    (rec-count (default-to u0 (map-get? feed-record-count animal-id)))
  )
    (asserts! (is-farmer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get owner animal)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status animal) STATUS-ALIVE) ERR-INVALID-STATUS)
    (map-set feed-records { animal-id: animal-id, record-index: rec-count } {
      feed-type:       feed-type,
      feed-source:     feed-source,
      start-block:     stacks-block-height,
      end-block:       none,
      antibiotic-free: antibiotic-free,
      hormone-free:    hormone-free,
      organic:         organic,
      recorded-by:     tx-sender,
      recorded-at:     stacks-block-height
    })
    (map-set feed-record-count animal-id (+ rec-count u1))
    (ok rec-count)
  )
)

;; Close a feed record by stamping its end block
(define-public (close-feed-record (animal-id uint) (record-index uint))
  (let (
    (animal (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND))
    (record (unwrap! (map-get? feed-records { animal-id: animal-id, record-index: record-index }) ERR-ANIMAL-NOT-FOUND))
  )
    (asserts! (is-farmer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get owner animal)) ERR-NOT-AUTHORIZED)
    (map-set feed-records { animal-id: animal-id, record-index: record-index }
      (merge record { end-block: (some stacks-block-height) })
    )
    (ok true)
  )
)

;; ============================================================
;; VETERINARY EVENTS
;; ============================================================

(define-public (record-vet-event
    (animal-id       uint)
    (event-type      (string-ascii 64))
    (description     (string-ascii 256))
    (administered-by (string-ascii 128)))
  (let (
    (animal    (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND))
    (evt-count (default-to u0 (map-get? vet-event-count animal-id)))
  )
    (asserts! (or (is-farmer tx-sender) (is-inspector tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq tx-sender (get owner animal)) (is-inspector tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set vet-events { animal-id: animal-id, event-index: evt-count } {
      event-type:      event-type,
      description:     description,
      administered-by: administered-by,
      block-height:    stacks-block-height,
      recorded-by:     tx-sender
    })
    (map-set vet-event-count animal-id (+ evt-count u1))
    (ok evt-count)
  )
)

;; ============================================================
;; CERTIFICATIONS
;; ============================================================

;; Attach a certification to an animal or product
(define-public (add-certification
    (entity-type (string-ascii 8))
    (entity-id   uint)
    (cert-type   (string-ascii 64))
    (issuer      (string-ascii 128))
    (expires-at  (optional uint))
    (cert-hash   (string-ascii 64)))
  (let (
    (cert-key { entity-type: entity-type, entity-id: entity-id })
    (cert-idx (default-to u0 (map-get? certification-count cert-key)))
  )
    (asserts! (is-registered-actor tx-sender) ERR-NOT-REGISTERED)
    (map-set certifications
      { entity-type: entity-type, entity-id: entity-id, cert-index: cert-idx }
      {
        cert-type:   cert-type,
        issuer:      issuer,
        issued-at:   stacks-block-height,
        expires-at:  expires-at,
        cert-hash:   cert-hash,
        recorded-by: tx-sender
      }
    )
    (map-set certification-count cert-key (+ cert-idx u1))
    (ok cert-idx)
  )
)

;; ============================================================
;; SLAUGHTER BATCHES
;; ============================================================

;; Open a new slaughter batch at a processing facility
(define-public (open-slaughter-batch
    (facility-name    (string-ascii 128))
    (facility-license (string-ascii 32)))
  (let ((batch-id (var-get next-batch-id)))
    (asserts! (is-processor tx-sender) ERR-NOT-AUTHORIZED)
    (map-set slaughter-batches batch-id {
      batch-id:         batch-id,
      processor:        tx-sender,
      facility-name:    facility-name,
      facility-license: facility-license,
      slaughter-date:   stacks-block-height,
      inspection-pass:  false,
      inspector:        none,
      inspection-notes: "",
      closed:           false,
      animal-count:     u0,
      created-at:       stacks-block-height
    })
    (var-set next-batch-id (+ batch-id u1))
    (var-set total-batches (+ (var-get total-batches) u1))
    (ok batch-id)
  )
)

;; Add a live animal to an open slaughter batch
(define-public (add-animal-to-batch (batch-id uint) (animal-id uint))
  (let (
    (batch  (unwrap! (map-get? slaughter-batches batch-id) ERR-BATCH-NOT-FOUND))
    (animal (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND))
  )
    (asserts! (is-processor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get processor batch)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get closed batch)) ERR-BATCH-CLOSED)
    (asserts! (is-eq (get status animal) STATUS-ALIVE) ERR-INVALID-STATUS)
    ;; Mark the animal slaughtered and link to batch
    (map-set animals animal-id (merge animal {
      status:          STATUS-SLAUGHTERED,
      slaughter-batch: (some batch-id)
    }))
    ;; Index the animal inside the batch
    (map-set batch-animals { batch-id: batch-id, index: (get animal-count batch) } animal-id)
    (map-set slaughter-batches batch-id
      (merge batch { animal-count: (+ (get animal-count batch) u1) })
    )
    (ok true)
  )
)

;; Inspector records the outcome of a slaughter inspection
(define-public (record-inspection
    (batch-id uint)
    (passed   bool)
    (notes    (string-ascii 256)))
  (let ((batch (unwrap! (map-get? slaughter-batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts! (is-inspector tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get closed batch)) ERR-BATCH-CLOSED)
    (map-set slaughter-batches batch-id (merge batch {
      inspection-pass:  passed,
      inspector:        (some tx-sender),
      inspection-notes: notes
    }))
    (ok true)
  )
)

;; Close a batch so no further animals can be added
(define-public (close-slaughter-batch (batch-id uint))
  (let ((batch (unwrap! (map-get? slaughter-batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts! (is-processor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get processor batch)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get closed batch)) ERR-BATCH-CLOSED)
    (map-set slaughter-batches batch-id (merge batch { closed: true }))
    (ok true)
  )
)

;; ============================================================
;; PRODUCT PACKAGING
;; ============================================================

;; Register a packaged cut of meat derived from a slaughtered animal
(define-public (register-product
    (batch-id      uint)
    (animal-id     uint)
    (cut-type      (string-ascii 64))
    (weight-grams  uint)
    (grade         (string-ascii 16))
    (use-by-blocks uint))
  (let (
    (product-id (var-get next-product-id))
    (batch      (unwrap! (map-get? slaughter-batches batch-id) ERR-BATCH-NOT-FOUND))
    (animal     (unwrap! (map-get? animals animal-id) ERR-ANIMAL-NOT-FOUND))
  )
    (asserts! (is-processor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get processor batch)) ERR-NOT-AUTHORIZED)
    ;; Batch must have passed inspection before packaging is allowed
    (asserts! (get inspection-pass batch) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status animal) STATUS-SLAUGHTERED) ERR-INVALID-STATUS)
    (asserts! (is-eq (get slaughter-batch animal) (some batch-id)) ERR-INVALID-STATUS)
    (map-set products product-id {
      product-id:     product-id,
      batch-id:       batch-id,
      animal-id:      animal-id,
      cut-type:       cut-type,
      weight-grams:   weight-grams,
      grade:          grade,
      packaged-at:    stacks-block-height,
      use-by-block:   (+ stacks-block-height use-by-blocks),
      packaged-by:    tx-sender,
      current-holder: tx-sender,
      status:         PRODUCT-ACTIVE,
      recall-reason:  none
    })
    ;; Advance animal to fully-processed state
    (map-set animals animal-id (merge animal { status: STATUS-PROCESSED }))
    (map-set cold-chain-log-count product-id u0)
    (map-set cold-chain-violations product-id u0)
    (map-set transfer-count product-id u0)
    (var-set next-product-id (+ product-id u1))
    (var-set total-products  (+ (var-get total-products) u1))
    (ok product-id)
  )
)

;; ============================================================
;; COLD-CHAIN MANAGEMENT
;; ============================================================

;; Log a temperature reading for a product in transit or storage.
;; Encode temperature as: (actual-celsius * 10) + 500
;; Examples: -1.0C -> 490, 0.0C -> 500, 2.5C -> 525, 4.0C -> 540
(define-public (log-temperature
    (product-id  uint)
    (temp-stored uint)
    (location    (string-ascii 128)))
  (let (
    (product    (unwrap! (map-get? products product-id) ERR-PRODUCT-NOT-FOUND))
    (log-count  (default-to u0 (map-get? cold-chain-log-count product-id)))
    (in-range   (temp-within-range temp-stored))
    (violations (default-to u0 (map-get? cold-chain-violations product-id)))
  )
    (asserts! (is-registered-actor tx-sender) ERR-NOT-REGISTERED)
    (asserts! (is-eq tx-sender (get current-holder product)) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status product) PRODUCT-RECALLED)) ERR-PRODUCT-RECALLED)
    (map-set cold-chain-log { product-id: product-id, log-index: log-count } {
      temp-stored:  temp-stored,
      location:     location,
      holder:       tx-sender,
      block-height: stacks-block-height,
      within-range: in-range
    })
    (map-set cold-chain-log-count product-id (+ log-count u1))
    (if (not in-range)
      (map-set cold-chain-violations product-id (+ violations u1))
      true
    )
    (ok in-range)
  )
)

;; ============================================================
;; PRODUCT TRANSFER
;; ============================================================

;; Transfer custody of a product to another registered actor
(define-public (transfer-product
    (product-id     uint)
    (to             principal)
    (transfer-type  (string-ascii 32)))
  (let (
    (product      (unwrap! (map-get? products product-id) ERR-PRODUCT-NOT-FOUND))
    (transfer-idx (default-to u0 (map-get? transfer-count product-id)))
  )
    (asserts! (is-eq tx-sender (get current-holder product)) ERR-NOT-AUTHORIZED)
    (asserts! (is-registered-actor to) ERR-NOT-REGISTERED)
    (asserts! (is-eq (get status product) PRODUCT-ACTIVE) ERR-INVALID-STATUS)
    (map-set transfer-history { product-id: product-id, transfer-index: transfer-idx } {
      from:          tx-sender,
      to:            to,
      block-height:  stacks-block-height,
      transfer-type: transfer-type
    })
    (map-set transfer-count product-id (+ transfer-idx u1))
    (map-set products product-id (merge product { current-holder: to }))
    (ok true)
  )
)

;; Mark a product as sold at retail (final active state)
(define-public (mark-product-sold (product-id uint))
  (let ((product (unwrap! (map-get? products product-id) ERR-PRODUCT-NOT-FOUND)))
    (asserts! (is-retailer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender (get current-holder product)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status product) PRODUCT-ACTIVE) ERR-INVALID-STATUS)
    (map-set products product-id (merge product { status: PRODUCT-SOLD }))
    (ok true)
  )
)

;; Mark a product as expired (only allowed after use-by-block has passed)
(define-public (mark-product-expired (product-id uint))
  (let ((product (unwrap! (map-get? products product-id) ERR-PRODUCT-NOT-FOUND)))
    (asserts! (is-registered-actor tx-sender) ERR-NOT-REGISTERED)
    (asserts! (is-eq tx-sender (get current-holder product)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status product) PRODUCT-ACTIVE) ERR-INVALID-STATUS)
    (asserts! (> stacks-block-height (get use-by-block product)) ERR-INVALID-STATUS)
    (map-set products product-id (merge product { status: PRODUCT-EXPIRED }))
    (ok true)
  )
)

;; ============================================================
;; RECALLS
;; ============================================================

;; Issue a recall for a specific product
(define-public (issue-product-recall
    (product-id uint)
    (reason     (string-ascii 256)))
  (let ((product (unwrap! (map-get? products product-id) ERR-PRODUCT-NOT-FOUND)))
    (asserts! (or (is-inspector tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status product) PRODUCT-RECALLED)) ERR-PRODUCT-RECALLED)
    (map-set products product-id (merge product {
      status:        PRODUCT-RECALLED,
      recall-reason: (some reason)
    }))
    (ok true)
  )
)

;; Flag an entire batch as unsafe (marks inspection as failed).
;; Individual product recalls must be issued separately since
;; Clarity does not support iteration over unbounded collections.
(define-public (flag-batch-unsafe
    (batch-id uint)
    (reason   (string-ascii 256)))
  (let ((batch (unwrap! (map-get? slaughter-batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts! (or (is-inspector tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (map-set slaughter-batches batch-id (merge batch {
      inspection-pass:  false,
      inspection-notes: reason
    }))
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY QUERIES
;; ============================================================

(define-read-only (get-animal (animal-id uint))
  (map-get? animals animal-id)
)

(define-read-only (get-animal-feed-record (animal-id uint) (record-index uint))
  (map-get? feed-records { animal-id: animal-id, record-index: record-index })
)

(define-read-only (get-animal-feed-count (animal-id uint))
  (default-to u0 (map-get? feed-record-count animal-id))
)

(define-read-only (get-vet-event (animal-id uint) (event-index uint))
  (map-get? vet-events { animal-id: animal-id, event-index: event-index })
)

(define-read-only (get-vet-event-count (animal-id uint))
  (default-to u0 (map-get? vet-event-count animal-id))
)

(define-read-only (get-slaughter-batch (batch-id uint))
  (map-get? slaughter-batches batch-id)
)

(define-read-only (get-batch-animal (batch-id uint) (index uint))
  (map-get? batch-animals { batch-id: batch-id, index: index })
)

(define-read-only (get-product (product-id uint))
  (map-get? products product-id)
)

(define-read-only (get-cold-chain-entry (product-id uint) (log-index uint))
  (map-get? cold-chain-log { product-id: product-id, log-index: log-index })
)

(define-read-only (get-cold-chain-log-count (product-id uint))
  (default-to u0 (map-get? cold-chain-log-count product-id))
)

(define-read-only (get-cold-chain-violations (product-id uint))
  (default-to u0 (map-get? cold-chain-violations product-id))
)

(define-read-only (get-transfer-entry (product-id uint) (transfer-index uint))
  (map-get? transfer-history { product-id: product-id, transfer-index: transfer-index })
)

(define-read-only (get-transfer-count (product-id uint))
  (default-to u0 (map-get? transfer-count product-id))
)

(define-read-only (get-actor (actor principal))
  (map-get? registered-actors actor)
)

(define-read-only (get-certification
    (entity-type (string-ascii 8))
    (entity-id   uint)
    (cert-index  uint))
  (map-get? certifications
    { entity-type: entity-type, entity-id: entity-id, cert-index: cert-index })
)

(define-read-only (get-certification-count
    (entity-type (string-ascii 8))
    (entity-id   uint))
  (default-to u0
    (map-get? certification-count { entity-type: entity-type, entity-id: entity-id }))
)

(define-read-only (get-protocol-stats)
  {
    total-animals:   (var-get total-animals),
    total-batches:   (var-get total-batches),
    total-products:  (var-get total-products),
    next-animal-id:  (var-get next-animal-id),
    next-batch-id:   (var-get next-batch-id),
    next-product-id: (var-get next-product-id)
  }
)

;; Returns true when a product is active, unrecalled, and within its use-by window
(define-read-only (is-product-safe (product-id uint))
  (match (map-get? products product-id)
    product (and
      (is-eq (get status product) PRODUCT-ACTIVE)
      (<= stacks-block-height (get use-by-block product))
    )
    false
  )
)

;; Decode a stored temperature value back to human-readable form.
;; Returns { negative: bool, tenths-celsius: uint }
;; e.g. stored 540 -> { negative: false, tenths-celsius: 40 } meaning +4.0 C
;;      stored 490 -> { negative: true,  tenths-celsius: 10 } meaning -1.0 C
(define-read-only (decode-temp (temp-stored uint))
  (if (>= temp-stored TEMP-OFFSET)
    { negative: false, tenths-celsius: (- temp-stored TEMP-OFFSET) }
    { negative: true,  tenths-celsius: (- TEMP-OFFSET temp-stored) }
  )
)

;; Return a full provenance summary for a product in one call
(define-read-only (get-product-provenance (product-id uint))
  (match (map-get? products product-id)
    product (some {
      product:    product,
      batch:      (map-get? slaughter-batches (get batch-id product)),
      animal:     (map-get? animals (get animal-id product)),
      violations: (default-to u0 (map-get? cold-chain-violations product-id)),
      transfers:  (default-to u0 (map-get? transfer-count product-id))
    })
    none
  )
)
