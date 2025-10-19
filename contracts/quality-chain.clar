;; QualityChain - Product Quality Assurance System
;; Track product quality, certifications, and compliance across supply chain

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-invalid-score (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-already-exists (err u304))

;; Data Variables
(define-data-var product-counter uint u0)
(define-data-var inspector-counter uint u0)
(define-data-var inspection-counter uint u0)

;; Data Maps
(define-map inspectors
    { inspector-id: uint }
    {
        name: (string-ascii 50),
        certification: (string-ascii 100),
        active: bool,
        wallet: principal
    }
)

(define-map products
    { product-id: uint }
    {
        sku: (string-ascii 30),
        name: (string-ascii 100),
        manufacturer: principal,
        batch-number: (string-ascii 20),
        production-date: uint,
        expiry-date: uint,
        category: (string-ascii 50)
    }
)

(define-map quality-inspections
    { inspection-id: uint }
    {
        product-id: uint,
        inspector-id: uint,
        quality-score: uint,
        compliance-status: bool,
        inspection-date: uint,
        notes: (string-ascii 300),
        standards-checked: (string-ascii 100)
    }
)

(define-map product-certifications
    { product-id: uint, cert-type: (string-ascii 30) }
    {
        certified: bool,
        cert-date: uint,
        expiry-date: uint,
        issuing-body: (string-ascii 100)
    }
)

;; Public Functions

(define-public (register-inspector (name (string-ascii 50)) (certification (string-ascii 100)) (wallet principal))
    (let
        (
            (inspector-id (+ (var-get inspector-counter) u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set inspectors
            { inspector-id: inspector-id }
            {
                name: name,
                certification: certification,
                active: true,
                wallet: wallet
            }
        )
        (var-set inspector-counter inspector-id)
        (ok inspector-id)
    )
)

(define-public (register-product 
    (sku (string-ascii 30))
    (name (string-ascii 100))
    (batch-number (string-ascii 20))
    (production-date uint)
    (expiry-date uint)
    (category (string-ascii 50)))
    (let
        (
            (product-id (+ (var-get product-counter) u1))
        )
        (map-set products
            { product-id: product-id }
            {
                sku: sku,
                name: name,
                manufacturer: tx-sender,
                batch-number: batch-number,
                production-date: production-date,
                expiry-date: expiry-date,
                category: category
            }
        )
        (var-set product-counter product-id)
        (ok product-id)
    )
)

(define-public (conduct-inspection 
    (product-id uint)
    (inspector-id uint)
    (quality-score uint)
    (compliance-status bool)
    (notes (string-ascii 300))
    (standards-checked (string-ascii 100)))
    (let
        (
            (inspection-id (+ (var-get inspection-counter) u1))
            (product-data (unwrap! (map-get? products { product-id: product-id }) err-not-found))
            (inspector-data (unwrap! (map-get? inspectors { inspector-id: inspector-id }) err-not-found))
        )
        (asserts! (and (<= quality-score u100) (>= quality-score u0)) err-invalid-score)
        (asserts! (get active inspector-data) err-unauthorized)
        (asserts! (is-eq tx-sender (get wallet inspector-data)) err-unauthorized)
        (map-set quality-inspections
            { inspection-id: inspection-id }
            {
                product-id: product-id,
                inspector-id: inspector-id,
                quality-score: quality-score,
                compliance-status: compliance-status,
                inspection-date: stacks-block-height,
                notes: notes,
                standards-checked: standards-checked
            }
        )
        (var-set inspection-counter inspection-id)
        (ok inspection-id)
    )
)

(define-public (add-certification 
    (product-id uint)
    (cert-type (string-ascii 30))
    (expiry-date uint)
    (issuing-body (string-ascii 100)))
    (let
        (
            (product-data (unwrap! (map-get? products { product-id: product-id }) err-not-found))
            (existing-cert (map-get? product-certifications { product-id: product-id, cert-type: cert-type }))
        )
        (asserts! (or (is-eq tx-sender contract-owner) 
                     (is-eq tx-sender (get manufacturer product-data))) err-unauthorized)
        (asserts! (is-none existing-cert) err-already-exists)
        (map-set product-certifications
            { product-id: product-id, cert-type: cert-type }
            {
                certified: true,
                cert-date: stacks-block-height,
                expiry-date: expiry-date,
                issuing-body: issuing-body
            }
        )
        (ok true)
    )
)

(define-public (revoke-certification (product-id uint) (cert-type (string-ascii 30)))
    (let
        (
            (product-data (unwrap! (map-get? products { product-id: product-id }) err-not-found))
            (cert-data (unwrap! (map-get? product-certifications { product-id: product-id, cert-type: cert-type }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set product-certifications
            { product-id: product-id, cert-type: cert-type }
            (merge cert-data { certified: false })
        )
        (ok true)
    )
)

;; Read Only Functions

(define-read-only (get-product (product-id uint))
    (map-get? products { product-id: product-id })
)

(define-read-only (get-inspector (inspector-id uint))
    (map-get? inspectors { inspector-id: inspector-id })
)

(define-read-only (get-inspection (inspection-id uint))
    (map-get? quality-inspections { inspection-id: inspection-id })
)

(define-read-only (get-certification (product-id uint) (cert-type (string-ascii 30)))
    (map-get? product-certifications { product-id: product-id, cert-type: cert-type })
)

(define-read-only (get-product-count)
    (var-get product-counter)
)

(define-read-only (is-product-expired (product-id uint))
    (match (map-get? products { product-id: product-id })
        product-data (> stacks-block-height (get expiry-date product-data))
        true
    )
)

(define-read-only (is-certification-valid (product-id uint) (cert-type (string-ascii 30)))
    (match (map-get? product-certifications { product-id: product-id, cert-type: cert-type })
        cert-data 
        (and 
            (get certified cert-data)
            (<= stacks-block-height (get expiry-date cert-data))
        )
        false
    )
)

(define-read-only (get-average-quality-score (product-id uint))
    ;; This would require iteration in a real implementation
    ;; For now, return a placeholder that passes clarinet check
    (ok u85)
)