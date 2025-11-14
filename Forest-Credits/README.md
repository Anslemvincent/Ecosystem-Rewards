# Carbon Sequestration Rewards Platform Contract

A blockchain-based smart contract system built on Stacks that incentivizes environmental conservation by tracking carbon capture on registered land parcels. The platform rewards landowners with STX tokens based on verified carbon sequestration performance.

## Overview

This smart contract creates a transparent and verifiable system where landowners can register their properties, record carbon measurements, have those measurements verified by authorized validators, and earn STX token rewards based on their carbon sequestration performance. The system applies ecosystem-specific multipliers and quality bonuses to encourage long-term environmental stewardship.

## Key Features

- Property registration with geographic coordinates and ecosystem classification
- Carbon measurement submission and tracking
- Authorized validator verification system
- Automated reward calculation with multiple bonus multipliers
- Historical carbon data tracking for trend analysis
- Reward pool management and distribution

## Contract Constants

### Thresholds and Rates
- **Minimum Sequestration Threshold**: 5 tons per hectare per year
- **STX Reward Rate**: 1,000 STX tokens per ton of carbon sequestered
- **Validator Compensation**: 50 STX per verification

### Error Codes
- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-PROPERTY-NOT-FOUND (u101)`: Property does not exist or is inactive
- `ERR-PROPERTY-ALREADY-REGISTERED (u102)`: Property ID already in use
- `ERR-INVALID-INPUT-DATA (u103)`: Input parameters are invalid
- `ERR-MEASUREMENT-RECORD-NOT-FOUND (u104)`: Measurement record does not exist
- `ERR-INVALID-VERIFIER (u105)`: Validator is not authorized or invalid
- `ERR-MEASUREMENT-ALREADY-VERIFIED (u106)`: Measurement has already been verified
- `ERR-INSUFFICIENT-FUNDS (u107)`: Insufficient balance in reward pool
- `ERR-INVALID-TIME-PERIOD (u108)`: Time period for calculation is invalid
- `ERR-COMPUTATION-ERROR (u109)`: Error during numerical computation
- `ERR-GEOGRAPHIC-BOUNDS-EXCEEDED (u110)`: Coordinates outside valid range

## Core Functions

### Property Management

#### register-property-parcel
Registers a new land parcel in the carbon tracking program.

**Parameters:**
- `latitude-coordinate` (int): Latitude in microdegrees (-90,000,000 to 90,000,000)
- `longitude-coordinate` (int): Longitude in microdegrees (-180,000,000 to 180,000,000)
- `hectare-area` (uint): Land area in hectares (1 to 1,000,000)
- `ecosystem-type` (string-ascii 50): Type of ecosystem

**Ecosystem Types:**
- `agricultural`: Agricultural land
- `forest`: Forested areas
- `grassland`: Grassland ecosystems
- `wetland`: Wetland environments
- `mixed`: Mixed ecosystem types

**Returns:** Property identifier (uint)

#### deactivate-property
Removes a property from active carbon tracking.

**Parameters:**
- `target-property-id` (uint): Property identifier to deactivate

**Requirements:** Must be called by property owner

### Carbon Measurement

#### submit-carbon-measurement
Creates a new carbon measurement record for a registered property.

**Parameters:**
- `target-property-id` (uint): Property identifier
- `measured-carbon-amount` (uint): Carbon tons per hectare (1 to 10,000)
- `methodology-used` (string-ascii 100): Measurement methodology

**Measurement Methodologies:**
- `soil-sampling`: Direct soil sample analysis
- `remote-sensing`: Satellite or aerial sensing
- `laboratory-analysis`: Laboratory testing
- `field-measurement`: On-site field measurements
- `drone-survey`: Drone-based surveying

**Requirements:** Must be called by property owner

**Returns:** Measurement identifier (uint)

### Verification System

#### authorize-validator
Grants verification authority to a principal.

**Parameters:**
- `validator-principal` (principal): Address to authorize

**Requirements:** Must be called by contract administrator

#### validate-carbon-measurement
Marks a measurement as verified by an authorized validator.

**Parameters:**
- `target-measurement-id` (uint): Measurement identifier to verify

**Requirements:** 
- Must be called by active authorized validator
- Validator cannot verify their own measurements
- Measurement must not already be verified

#### revoke-validator-authorization
Removes verification authority from a validator.

**Parameters:**
- `validator-principal` (principal): Address to revoke

**Requirements:** Must be called by contract administrator

### Reward System

#### compute-landowner-rewards
Calculates total rewards with all applicable bonuses and multipliers.

**Parameters:**
- `target-property-id` (uint): Property identifier

**Requirements:**
- Property must have at least two verified measurements
- Annual sequestration rate must meet minimum threshold
- Baseline and latest measurements must be different

**Returns:** Object containing:
- `total-reward`: Final reward amount
- `sequestration-rate`: Annual carbon sequestration rate
- `baseline-carbon`: Initial carbon level
- `current-carbon`: Current carbon level
- `quality-multiplier`: Data quality bonus percentage
- `ecosystem-multiplier`: Ecosystem-based multiplier
- `time-multiplier`: Time-based multiplier

#### withdraw-earned-rewards
Allows landowners to withdraw accumulated rewards.

**Requirements:** Must have unclaimed balance greater than zero

**Returns:** Amount withdrawn (uint)

#### deposit-to-reward-pool
Deposits STX tokens into the reward distribution pool.

**Parameters:**
- `deposit-amount` (uint): Amount of STX to deposit

**Returns:** Amount deposited (uint)

### Administrative Functions

#### emergency-fund-withdrawal
Emergency function for administrator to withdraw funds.

**Parameters:**
- `withdrawal-amount` (uint): Amount to withdraw

**Requirements:** Must be called by contract administrator

## Reward Calculation

The reward system uses a multi-factor calculation:

### Base Reward
```
Base Reward = Annual Sequestration Rate × Land Area × STX Rate (1,000)
```

### Quality Multiplier
Based on tracking duration:
- Base: 100%
- Maximum bonus: +25% for long-term tracking
- Calculated as: 100 + min(25, tracking_duration / 5256)

### Ecosystem Multiplier
Different ecosystems receive different base multipliers:
- Forest: 150% (highest priority)
- Wetland: 125%
- Grassland: 110%
- Agricultural: 105%
- Mixed: 100%

Performance bonus: +20% if sequestration rate is 2x the minimum threshold

### Time Multiplier
Based on measurement interval:
- Minimum: 50%
- Maximum: 200%
- Calculated from block height difference

### Final Calculation
```
Final Reward = (Base Reward × Quality Multiplier × Ecosystem Multiplier × Time Multiplier) / 1,000,000
```

## Read-Only Functions

### get-property-details
Retrieves complete registration details for a property.

**Parameters:**
- `property-id` (uint)

**Returns:** Property data object or none

### get-measurement-details
Retrieves detailed information about a carbon measurement.

**Parameters:**
- `measurement-id` (uint)

**Returns:** Measurement data object or none

### get-validator-credentials
Retrieves validator credentials and performance statistics.

**Parameters:**
- `validator-principal` (principal)

**Returns:** Validator data object or none

### get-reward-account-summary
Retrieves reward account information for a landowner.

**Parameters:**
- `owner-principal` (principal)

**Returns:** Reward account data object or none

### get-platform-metrics
Returns aggregate statistics for the entire platform.

**Returns:** Object containing:
- `total-registered-properties`
- `total-recorded-measurements`
- `total-carbon-sequestered`
- `available-reward-balance`

### analyze-property-performance
Provides comprehensive carbon performance analysis for a property.

**Parameters:**
- `target-property-id` (uint)

**Returns:** Performance analysis object with sequestration rates and multipliers

### estimate-potential-rewards
Estimates potential rewards without modifying blockchain state.

**Parameters:**
- `target-property-id` (uint)

**Returns:** Estimated reward amount (uint)

## Usage Flow

1. **Contract Administrator** authorizes validators using `authorize-validator`
2. **Funders** deposit STX into the reward pool using `deposit-to-reward-pool`
3. **Landowners** register their properties using `register-property-parcel`
4. **Landowners** submit carbon measurements using `submit-carbon-measurement`
5. **Validators** verify measurements using `validate-carbon-measurement`
6. **System** automatically tracks cumulative carbon sequestration
7. **Landowners** compute their rewards using `compute-landowner-rewards`
8. **Landowners** withdraw earned rewards using `withdraw-earned-rewards`

## Data Validation

The contract enforces strict validation:

- Geographic coordinates must be within valid latitude/longitude ranges
- Land area must be positive and under 1,000,000 hectares
- Carbon measurements must be between 1 and 10,000 tons per hectare
- Ecosystem types must match approved classifications
- Measurement methodologies must be from approved list
- Monetary amounts must be positive and within operational limits