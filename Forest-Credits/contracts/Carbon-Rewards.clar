;; Carbon Sequestration Rewards Platform Smart Contract
;; 
;; A blockchain-based platform that incentivizes environmental conservation by tracking
;; carbon capture on registered land parcels. Landowners record carbon measurements,
;; authorized validators verify the data, and participants earn STX rewards based on
;; verified sequestration performance. The system applies ecosystem-specific multipliers
;; and quality bonuses to encourage long-term environmental stewardship.

;; Contract administrator with governance privileges
(define-constant contract-administrator tx-sender)

;; Authorization and access control errors
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-VERIFIER (err u105))
(define-constant ERR-MEASUREMENT-ALREADY-VERIFIED (err u106))

;; Data validation and existence errors
(define-constant ERR-PROPERTY-NOT-FOUND (err u101))
(define-constant ERR-PROPERTY-ALREADY-REGISTERED (err u102))
(define-constant ERR-INVALID-INPUT-DATA (err u103))
(define-constant ERR-MEASUREMENT-RECORD-NOT-FOUND (err u104))
(define-constant ERR-GEOGRAPHIC-BOUNDS-EXCEEDED (err u110))
(define-constant ERR-INVALID-TIME-PERIOD (err u108))

;; Financial and calculation errors
(define-constant ERR-INSUFFICIENT-FUNDS (err u107))
(define-constant ERR-COMPUTATION-ERROR (err u109))

;; Minimum carbon sequestration threshold in tons per hectare per year
(define-constant minimum-sequestration-threshold u5)

;; Reward rate: STX tokens awarded per ton of carbon sequestered
(define-constant stx-tokens-per-carbon-ton u1000)

;; Compensation for validators per verification performed
(define-constant validator-compensation-amount u50)

;; Tracks the next available property identifier
(define-data-var next-property-identifier uint u1)

;; Tracks the next available measurement record identifier
(define-data-var next-measurement-identifier uint u1)

;; Cumulative carbon captured across all verified properties
(define-data-var cumulative-carbon-sequestered uint u0)

;; Available balance in the reward distribution pool
(define-data-var available-reward-funds uint u0)

;; Registry of land properties enrolled in the carbon tracking program
(define-map registered-properties
    { property-identifier: uint }
    {
        property-owner: principal,
        geographic-latitude: int,
        geographic-longitude: int,
        land-area-in-hectares: uint,
        environmental-ecosystem-type: (string-ascii 50),
        registration-block-height: uint,
        currently-active: bool
    }
)

;; Repository of carbon measurement records with verification metadata
(define-map measurement-records
    { measurement-identifier: uint }
    {
        associated-property-id: uint,
        measurement-recorder: principal,
        carbon-tons-per-hectare: uint,
        measurement-block-height: uint,
        measurement-methodology: (string-ascii 100),
        verification-status: bool,
        verifying-validator: (optional principal),
        verification-block-height: (optional uint)
    }
)

;; Directory of authorized carbon measurement validators
(define-map authorized-validators
    { validator-address: principal }
    {
        currently-active: bool,
        completed-verifications: uint,
        accumulated-earnings: uint
    }
)

;; Historical carbon measurement data for trend analysis
(define-map property-carbon-timeline
    { property-identifier: uint, timestamp-block: uint }
    { recorded-carbon-amount: uint }
)

;; Landowner reward accumulation and distribution tracking
(define-map landowner-reward-accounts
    { account-owner: principal }
    {
        lifetime-earnings: uint,
        last-claim-block: uint,
        unclaimed-balance: uint
    }
)

;; Returns the smaller of two unsigned integer values
(define-private (get-minimum-value (first-value uint) (second-value uint))
    (if (<= first-value second-value) first-value second-value))

;; Returns the larger of two unsigned integer values
(define-private (get-maximum-value (first-value uint) (second-value uint))
    (if (>= first-value second-value) first-value second-value))

;; Validates that a string contains content and stays within length constraints
(define-private (is-valid-string? (text-input (string-ascii 100)) (maximum-length uint))
    (and (<= (len text-input) maximum-length) (> (len text-input) u0)))

;; Verifies that ecosystem classification matches approved categories
(define-private (is-valid-ecosystem-type? (ecosystem-classification (string-ascii 50)))
    (and (is-valid-string? ecosystem-classification u50)
         (or (is-eq ecosystem-classification "agricultural")
             (is-eq ecosystem-classification "forest")
             (is-eq ecosystem-classification "grassland")
             (is-eq ecosystem-classification "wetland")
             (is-eq ecosystem-classification "mixed"))))

;; Confirms measurement methodology is an approved technique
(define-private (is-valid-methodology? (methodology-name (string-ascii 100)))
    (and (is-valid-string? methodology-name u100)
         (or (is-eq methodology-name "soil-sampling")
             (is-eq methodology-name "remote-sensing")
             (is-eq methodology-name "laboratory-analysis")
             (is-eq methodology-name "field-measurement")
             (is-eq methodology-name "drone-survey"))))

;; Checks whether a property exists in registry and is active
(define-private (is-property-active? (property-id uint))
    (match (map-get? registered-properties { property-identifier: property-id })
        property-data (and (get currently-active property-data) true)
        false))

;; Verifies existence of a measurement record in the system
(define-private (does-measurement-exist? (measurement-id uint))
    (is-some (map-get? measurement-records { measurement-identifier: measurement-id })))

;; Ensures principal address is not the zero/burn address
(define-private (is-valid-address? (wallet-address principal))
    (not (is-eq wallet-address 'ST000000000000000000002AMW42H)))

;; Validates monetary amounts are positive and within operational limits
(define-private (is-valid-amount? (token-amount uint))
    (and (> token-amount u0) (<= token-amount u1000000000000)))

;; Computes annualized carbon sequestration rate from measurement intervals
(define-private (compute-annual-sequestration-rate (baseline-carbon uint) (current-carbon uint) (elapsed-blocks uint))
    (let ((carbon-increase (if (> current-carbon baseline-carbon)
                          (- current-carbon baseline-carbon)
                          u0)))
        (if (> elapsed-blocks u0)
            (/ (* carbon-increase u365) elapsed-blocks)
            u0)))

;; Validates geographic coordinates fall within acceptable latitude/longitude ranges
(define-private (are-coordinates-valid? (latitude-value int) (longitude-value int))
    (and (and (>= latitude-value -90000000) (<= latitude-value 90000000))
         (and (>= longitude-value -180000000) (<= longitude-value 180000000))))

;; Enrolls a new land parcel in the carbon sequestration tracking program
(define-public (register-property-parcel (latitude-coordinate int) (longitude-coordinate int) (hectare-area uint) (ecosystem-type (string-ascii 50)))
    (let ((new-property-id (var-get next-property-identifier)))
        (asserts! (are-coordinates-valid? latitude-coordinate longitude-coordinate) ERR-GEOGRAPHIC-BOUNDS-EXCEEDED)
        (asserts! (> hectare-area u0) ERR-INVALID-INPUT-DATA)
        (asserts! (<= hectare-area u1000000) ERR-INVALID-INPUT-DATA)
        (asserts! (is-valid-ecosystem-type? ecosystem-type) ERR-INVALID-INPUT-DATA)
        (asserts! (is-none (map-get? registered-properties { property-identifier: new-property-id })) ERR-PROPERTY-ALREADY-REGISTERED)
        
        (map-set registered-properties 
            { property-identifier: new-property-id }
            {
                property-owner: tx-sender,
                geographic-latitude: latitude-coordinate,
                geographic-longitude: longitude-coordinate,
                land-area-in-hectares: hectare-area,
                environmental-ecosystem-type: ecosystem-type,
                registration-block-height: block-height,
                currently-active: true
            })
        
        (var-set next-property-identifier (+ new-property-id u1))
        (ok new-property-id)))

;; Creates a new carbon measurement record for a registered property
(define-public (submit-carbon-measurement (target-property-id uint) (measured-carbon-amount uint) (methodology-used (string-ascii 100)))
    (let ((new-measurement-id (var-get next-measurement-identifier))
          (property-data (unwrap! (map-get? registered-properties { property-identifier: target-property-id }) ERR-PROPERTY-NOT-FOUND)))
        
        (asserts! (is-property-active? target-property-id) ERR-PROPERTY-NOT-FOUND)
        (asserts! (is-valid-methodology? methodology-used) ERR-INVALID-INPUT-DATA)
        (asserts! (is-eq (get property-owner property-data) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get currently-active property-data) ERR-PROPERTY-NOT-FOUND)
        (asserts! (> measured-carbon-amount u0) ERR-INVALID-INPUT-DATA)
        (asserts! (<= measured-carbon-amount u10000) ERR-INVALID-INPUT-DATA)
        
        (map-set measurement-records 
            { measurement-identifier: new-measurement-id }
            {
                associated-property-id: target-property-id,
                measurement-recorder: tx-sender,
                carbon-tons-per-hectare: measured-carbon-amount,
                measurement-block-height: block-height,
                measurement-methodology: methodology-used,
                verification-status: false,
                verifying-validator: none,
                verification-block-height: none
            })
        
        (map-set property-carbon-timeline
            { property-identifier: target-property-id, timestamp-block: block-height }
            { recorded-carbon-amount: measured-carbon-amount })
        
        (var-set next-measurement-identifier (+ new-measurement-id u1))
        (ok new-measurement-id)))

;; Authorizes a validator to verify carbon measurements
(define-public (authorize-validator (validator-principal principal))
    (begin
        (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-address? validator-principal) ERR-INVALID-VERIFIER)
        (asserts! (not (is-eq validator-principal contract-administrator)) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set authorized-validators
            { validator-address: validator-principal }
            {
                currently-active: true,
                completed-verifications: u0,
                accumulated-earnings: u0
            })
        (ok true)))

;; Validates and marks a carbon measurement as verified by an authorized validator
(define-public (validate-carbon-measurement (target-measurement-id uint))
    (let ((measurement-data (unwrap! (map-get? measurement-records { measurement-identifier: target-measurement-id }) ERR-MEASUREMENT-RECORD-NOT-FOUND))
          (validator-credentials (unwrap! (map-get? authorized-validators { validator-address: tx-sender }) ERR-INVALID-VERIFIER)))
        
        (asserts! (does-measurement-exist? target-measurement-id) ERR-MEASUREMENT-RECORD-NOT-FOUND)
        (asserts! (get currently-active validator-credentials) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (get verification-status measurement-data)) ERR-MEASUREMENT-ALREADY-VERIFIED)
        (asserts! (not (is-eq (get measurement-recorder measurement-data) tx-sender)) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set measurement-records
            { measurement-identifier: target-measurement-id }
            (merge measurement-data {
                verification-status: true,
                verifying-validator: (some tx-sender),
                verification-block-height: (some block-height)
            }))
        
        (map-set authorized-validators
            { validator-address: tx-sender }
            (merge validator-credentials {
                completed-verifications: (+ (get completed-verifications validator-credentials) u1),
                accumulated-earnings: (+ (get accumulated-earnings validator-credentials) validator-compensation-amount)
            }))
        
        (var-set cumulative-carbon-sequestered 
                 (+ (var-get cumulative-carbon-sequestered) (get carbon-tons-per-hectare measurement-data)))
        
        (ok true)))

;; Locates the earliest verified measurement for baseline comparison
(define-private (find-baseline-measurement (target-property-id uint))
    (fold identify-earliest-measurement
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { property-identifier: target-property-id, earliest-measurement-id: u0, earliest-block: u999999999, carbon-value: u0 }))

;; Helper function to track earliest verified measurement during iteration
(define-private (identify-earliest-measurement 
                 (current-measurement-id uint) 
                 (accumulator { property-identifier: uint, earliest-measurement-id: uint, earliest-block: uint, carbon-value: uint }))
    (match (map-get? measurement-records { measurement-identifier: current-measurement-id })
        measurement-data
        (if (and (is-eq (get associated-property-id measurement-data) (get property-identifier accumulator))
                 (get verification-status measurement-data)
                 (< (get measurement-block-height measurement-data) (get earliest-block accumulator)))
            { 
                property-identifier: (get property-identifier accumulator),
                earliest-measurement-id: current-measurement-id,
                earliest-block: (get measurement-block-height measurement-data),
                carbon-value: (get carbon-tons-per-hectare measurement-data)
            }
            accumulator)
        accumulator))

;; Locates the most recent verified measurement for current status
(define-private (find-latest-measurement (target-property-id uint))
    (fold identify-latest-measurement
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { property-identifier: target-property-id, latest-measurement-id: u0, latest-block: u0, carbon-value: u0 }))

;; Helper function to track latest verified measurement during iteration
(define-private (identify-latest-measurement 
                 (current-measurement-id uint) 
                 (accumulator { property-identifier: uint, latest-measurement-id: uint, latest-block: uint, carbon-value: uint }))
    (match (map-get? measurement-records { measurement-identifier: current-measurement-id })
        measurement-data
        (if (and (is-eq (get associated-property-id measurement-data) (get property-identifier accumulator))
                 (get verification-status measurement-data)
                 (> (get measurement-block-height measurement-data) (get latest-block accumulator)))
            { 
                property-identifier: (get property-identifier accumulator),
                latest-measurement-id: current-measurement-id,
                latest-block: (get measurement-block-height measurement-data),
                carbon-value: (get carbon-tons-per-hectare measurement-data)
            }
            accumulator)
        accumulator))

;; Converts carbon sequestration over time into annual rate
(define-private (calculate-annualized-rate 
                 (initial-carbon-level uint) 
                 (final-carbon-level uint) 
                 (starting-block uint) 
                 (ending-block uint))
    (let ((block-difference (if (> ending-block starting-block) 
                               (- ending-block starting-block) 
                               u0))
          (years-passed (if (> block-difference u0)
                              (/ block-difference u52560)
                              u1)))
        (if (and (> years-passed u0) (> final-carbon-level initial-carbon-level))
            (/ (- final-carbon-level initial-carbon-level) years-passed)
            u0)))

;; Calculates data quality bonus based on tracking history and consistency
(define-private (calculate-quality-bonus (target-property-id uint))
    (let ((property-data (unwrap-panic (map-get? registered-properties { property-identifier: target-property-id })))
          (registration-block (get registration-block-height property-data))
          (tracking-duration (- block-height registration-block))
          (duration-bonus (get-minimum-value u25 (/ tracking-duration u5256))))
        (+ u100 duration-bonus)))

;; Counts the number of verified measurements for a property
(define-private (count-verified-measurements (target-property-id uint))
    (fold increment-verified-count 
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { property-identifier: target-property-id, verification-count: u0 }))

;; Helper function to increment count when measurement is verified
(define-private (increment-verified-count 
                 (current-measurement-id uint) 
                 (accumulator { property-identifier: uint, verification-count: uint }))
    (match (map-get? measurement-records { measurement-identifier: current-measurement-id })
        measurement-data
        (if (and (is-eq (get associated-property-id measurement-data) (get property-identifier accumulator))
                 (get verification-status measurement-data))
            { property-identifier: (get property-identifier accumulator), verification-count: (+ (get verification-count accumulator) u1) }
            accumulator)
        accumulator))

;; Applies ecosystem-specific reward multipliers based on environmental value
(define-private (calculate-ecosystem-multiplier (ecosystem-classification (string-ascii 50)) (annual-sequestration-rate uint))
    (let ((base-ecosystem-multiplier (if (is-eq ecosystem-classification "forest") 
                         u150
                         (if (is-eq ecosystem-classification "wetland") 
                             u125
                             (if (is-eq ecosystem-classification "grassland") 
                                 u110
                                 (if (is-eq ecosystem-classification "agricultural") 
                                     u105
                                     u100)))))
          (performance-incentive (if (>= annual-sequestration-rate (* minimum-sequestration-threshold u2))
                                u20
                                u0)))
        (+ base-ecosystem-multiplier performance-incentive)))

;; Computes total rewards with all applicable bonuses and multipliers
(define-public (compute-landowner-rewards (target-property-id uint))
    (let ((property-data (unwrap! (map-get? registered-properties { property-identifier: target-property-id }) ERR-PROPERTY-NOT-FOUND))
          (owner-principal (get property-owner property-data))
          (land-area (get land-area-in-hectares property-data))
          (ecosystem-classification (get environmental-ecosystem-type property-data)))
        
        (asserts! (is-property-active? target-property-id) ERR-PROPERTY-NOT-FOUND)
        (asserts! (get currently-active property-data) ERR-PROPERTY-NOT-FOUND)
        
        (let ((baseline-measurement (find-baseline-measurement target-property-id))
              (latest-measurement (find-latest-measurement target-property-id)))
            
            (asserts! (> (get earliest-measurement-id baseline-measurement) u0) ERR-MEASUREMENT-RECORD-NOT-FOUND)
            (asserts! (> (get latest-measurement-id latest-measurement) u0) ERR-MEASUREMENT-RECORD-NOT-FOUND)
            (asserts! (not (is-eq (get earliest-measurement-id baseline-measurement) 
                                  (get latest-measurement-id latest-measurement))) ERR-INVALID-TIME-PERIOD)
            
            (let ((baseline-carbon-level (get carbon-value baseline-measurement))
                  (current-carbon-level (get carbon-value latest-measurement))
                  (baseline-timestamp (get earliest-block baseline-measurement))
                  (current-timestamp (get latest-block latest-measurement))
                  (calculated-annual-rate (calculate-annualized-rate 
                                               baseline-carbon-level current-carbon-level 
                                               baseline-timestamp current-timestamp)))
                
                (asserts! (>= calculated-annual-rate minimum-sequestration-threshold) ERR-INVALID-INPUT-DATA)
                
                (let ((base-reward-amount (* calculated-annual-rate land-area stx-tokens-per-carbon-ton))
                      (quality-multiplier (calculate-quality-bonus target-property-id))
                      (ecosystem-multiplier (calculate-ecosystem-multiplier ecosystem-classification calculated-annual-rate))
                      (time-multiplier (get-minimum-value u200 (get-maximum-value u50 (/ (- current-timestamp baseline-timestamp) u2628))))
                      
                      (final-reward-amount (/ (* base-reward-amount 
                                         quality-multiplier 
                                         ecosystem-multiplier 
                                         time-multiplier) 
                                      u1000000)))
                    
                    (let ((existing-reward-data (default-to 
                                            { lifetime-earnings: u0, last-claim-block: u0, unclaimed-balance: u0 }
                                            (map-get? landowner-reward-accounts { account-owner: owner-principal }))))
                        
                        (map-set landowner-reward-accounts
                            { account-owner: owner-principal }
                            (merge existing-reward-data {
                                unclaimed-balance: (+ (get unclaimed-balance existing-reward-data) final-reward-amount),
                                last-claim-block: block-height
                            }))
                        
                        (ok { 
                            total-reward: final-reward-amount,
                            sequestration-rate: calculated-annual-rate,
                            baseline-carbon: baseline-carbon-level,
                            current-carbon: current-carbon-level,
                            quality-multiplier: quality-multiplier,
                            ecosystem-multiplier: ecosystem-multiplier,
                            time-multiplier: time-multiplier
                        })))))))

;; Allows landowners to withdraw their accumulated rewards
(define-public (withdraw-earned-rewards)
    (let ((reward-account-data (unwrap! (map-get? landowner-reward-accounts { account-owner: tx-sender }) ERR-INSUFFICIENT-FUNDS))
          (withdrawable-amount (get unclaimed-balance reward-account-data)))
        
        (asserts! (> withdrawable-amount u0) ERR-INSUFFICIENT-FUNDS)
        (asserts! (>= (var-get available-reward-funds) withdrawable-amount) ERR-INSUFFICIENT-FUNDS)
        
        (try! (stx-transfer? withdrawable-amount (as-contract tx-sender) tx-sender))
        
        (map-set landowner-reward-accounts
            { account-owner: tx-sender }
            (merge reward-account-data {
                lifetime-earnings: (+ (get lifetime-earnings reward-account-data) withdrawable-amount),
                last-claim-block: block-height,
                unclaimed-balance: u0
            }))
        
        (var-set available-reward-funds (- (var-get available-reward-funds) withdrawable-amount))
        
        (ok withdrawable-amount)))

;; Deposits funds into the reward pool for distribution
(define-public (deposit-to-reward-pool (deposit-amount uint))
    (begin
        (asserts! (is-valid-amount? deposit-amount) ERR-INVALID-INPUT-DATA)
        (asserts! (> deposit-amount u0) ERR-INVALID-INPUT-DATA)
        
        (try! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)))
        (var-set available-reward-funds (+ (var-get available-reward-funds) deposit-amount))
        (ok deposit-amount)))

;; Removes a property from active carbon tracking
(define-public (deactivate-property (target-property-id uint))
    (let ((property-data (unwrap! (map-get? registered-properties { property-identifier: target-property-id }) ERR-PROPERTY-NOT-FOUND)))
        (asserts! (is-property-active? target-property-id) ERR-PROPERTY-NOT-FOUND)
        (asserts! (is-eq (get property-owner property-data) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get currently-active property-data) ERR-PROPERTY-NOT-FOUND)
        
        (map-set registered-properties
            { property-identifier: target-property-id }
            (merge property-data { currently-active: false }))
        
        (ok true)))

;; Retrieves complete registration details for a property
(define-read-only (get-property-details (property-id uint))
    (map-get? registered-properties { property-identifier: property-id }))

;; Retrieves detailed information about a carbon measurement
(define-read-only (get-measurement-details (measurement-id uint))
    (map-get? measurement-records { measurement-identifier: measurement-id }))

;; Retrieves validator credentials and performance statistics
(define-read-only (get-validator-credentials (validator-principal principal))
    (map-get? authorized-validators { validator-address: validator-principal }))

;; Retrieves reward account information for a landowner
(define-read-only (get-reward-account-summary (owner-principal principal))
    (map-get? landowner-reward-accounts { account-owner: owner-principal }))

;; Returns aggregate statistics for the entire platform
(define-read-only (get-platform-metrics)
    {
        total-registered-properties: (- (var-get next-property-identifier) u1),
        total-recorded-measurements: (- (var-get next-measurement-identifier) u1),
        total-carbon-sequestered: (var-get cumulative-carbon-sequestered),
        available-reward-balance: (var-get available-reward-funds)
    })

;; Provides comprehensive carbon performance analysis for a property
(define-read-only (analyze-property-performance (target-property-id uint))
    (match (map-get? registered-properties { property-identifier: target-property-id })
        property-data
        (let ((baseline-measurement (find-baseline-measurement target-property-id))
              (latest-measurement (find-latest-measurement target-property-id)))
            (if (and (> (get earliest-measurement-id baseline-measurement) u0)
                     (> (get latest-measurement-id latest-measurement) u0))
                (ok {
                    property-id: target-property-id,
                    baseline-carbon-level: (get carbon-value baseline-measurement),
                    current-carbon-level: (get carbon-value latest-measurement),
                    baseline-timestamp: (get earliest-block baseline-measurement),
                    current-timestamp: (get latest-block latest-measurement),
                    annual-sequestration-rate: (calculate-annualized-rate 
                                                (get carbon-value baseline-measurement)
                                                (get carbon-value latest-measurement)
                                                (get earliest-block baseline-measurement)
                                                (get latest-block latest-measurement)),
                    verified-measurement-count: (get verification-count (count-verified-measurements target-property-id)),
                    quality-score: (calculate-quality-bonus target-property-id),
                    ecosystem-multiplier: (calculate-ecosystem-multiplier (get environmental-ecosystem-type property-data) 
                                                               (calculate-annualized-rate 
                                                                (get carbon-value baseline-measurement)
                                                                (get carbon-value latest-measurement)
                                                                (get earliest-block baseline-measurement)
                                                                (get latest-block latest-measurement)))
                })
                ERR-MEASUREMENT-RECORD-NOT-FOUND))
        ERR-PROPERTY-NOT-FOUND))

;; Estimates potential rewards without modifying blockchain state
(define-read-only (estimate-potential-rewards (target-property-id uint))
    (match (map-get? registered-properties { property-identifier: target-property-id })
        property-data
        (let ((baseline-measurement (find-baseline-measurement target-property-id))
              (latest-measurement (find-latest-measurement target-property-id))
              (land-area (get land-area-in-hectares property-data))
              (ecosystem-classification (get environmental-ecosystem-type property-data)))
            
            (if (and (> (get earliest-measurement-id baseline-measurement) u0)
                     (> (get latest-measurement-id latest-measurement) u0)
                     (not (is-eq (get earliest-measurement-id baseline-measurement) 
                                 (get latest-measurement-id latest-measurement))))
                (let ((baseline-carbon-level (get carbon-value baseline-measurement))
                      (current-carbon-level (get carbon-value latest-measurement))
                      (baseline-timestamp (get earliest-block baseline-measurement))
                      (current-timestamp (get latest-block latest-measurement))
                      (calculated-annual-rate (calculate-annualized-rate 
                                                   baseline-carbon-level current-carbon-level 
                                                   baseline-timestamp current-timestamp)))
                    
                    (if (>= calculated-annual-rate minimum-sequestration-threshold)
                        (let ((base-reward-amount (* calculated-annual-rate land-area stx-tokens-per-carbon-ton))
                              (quality-multiplier (calculate-quality-bonus target-property-id))
                              (ecosystem-multiplier (calculate-ecosystem-multiplier ecosystem-classification calculated-annual-rate))
                              (time-multiplier (get-minimum-value u200 (get-maximum-value u50 (/ (- current-timestamp baseline-timestamp) u2628))))
                              (estimated-total (/ (* base-reward-amount 
                                                     quality-multiplier 
                                                     ecosystem-multiplier 
                                                     time-multiplier) 
                                                  u1000000)))
                            (ok estimated-total))
                        (ok u0)))
                ERR-MEASUREMENT-RECORD-NOT-FOUND))
        ERR-PROPERTY-NOT-FOUND))

;; Emergency function for administrator to withdraw funds in critical situations
(define-public (emergency-fund-withdrawal (withdrawal-amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (>= (var-get available-reward-funds) withdrawal-amount) ERR-INSUFFICIENT-FUNDS)
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender contract-administrator)))
        (var-set available-reward-funds (- (var-get available-reward-funds) withdrawal-amount))
        (ok withdrawal-amount)))

;; Removes verification authority from a validator
(define-public (revoke-validator-authorization (validator-principal principal))
    (let ((validator-credentials (unwrap! (map-get? authorized-validators { validator-address: validator-principal }) ERR-INVALID-VERIFIER)))
        (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-address? validator-principal) ERR-INVALID-VERIFIER)
        (asserts! (get currently-active validator-credentials) ERR-INVALID-VERIFIER)
        
        (map-set authorized-validators
            { validator-address: validator-principal }
            (merge validator-credentials { currently-active: false }))
        
        (ok true)))