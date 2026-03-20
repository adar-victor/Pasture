# Pasture

Meat product origin and quality assurance protocol built on the Stacks blockchain. Pasture records every stage of the meat supply chain — animal birth, feed, veterinary care, slaughter, inspection, packaging, cold-chain custody, and retail sale — on a single immutable ledger, giving producers, regulators, and consumers verifiable provenance for every product.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Actor Roles](#actor-roles)
- [Contract Functions](#contract-functions)
  - [Actor Registration](#actor-registration)
  - [Animal Lifecycle](#animal-lifecycle)
  - [Feed Records](#feed-records)
  - [Veterinary Events](#veterinary-events)
  - [Certifications](#certifications)
  - [Slaughter Batches](#slaughter-batches)
  - [Product Packaging](#product-packaging)
  - [Cold-Chain Management](#cold-chain-management)
  - [Product Transfer](#product-transfer)
  - [Recalls](#recalls)
  - [Read-Only Queries](#read-only-queries)
- [Temperature Encoding](#temperature-encoding)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [License](#license)

---

## Overview

Pasture is a Clarity smart contract deployed on the Stacks blockchain. It models the full lifecycle of meat products from farm to retail using five primary data entities:

- **Actors** — registered supply-chain participants with role-based permissions
- **Animals** — individual livestock tracked from birth through slaughter
- **Slaughter Batches** — groups of animals processed at a certified facility
- **Products** — packaged meat cuts derived from inspected batches
- **Cold-Chain Logs** — timestamped temperature readings for products in transit or storage

All state transitions are enforced on-chain, making tampering or retroactive falsification economically and computationally infeasible.

---

## Features

- Role-based access control covering farmers, processors, distributors, retailers, and inspectors
- Full animal lifecycle tracking: registration, ownership transfer, slaughter, and processing
- Granular feed records capturing feed type, source, antibiotic/hormone/organic status, and duration
- Veterinary event log for vaccinations, treatments, and field inspections
- Slaughter batch management with mandatory inspection gating before packaging is permitted
- Meat product registry with cut type, weight, grade, and block-height-based use-by dating
- Continuous cold-chain temperature logging with automatic out-of-range detection and violation counting
- Custody transfer history preserved for every product from processor to consumer
- Certification attachment for animals and products (organic, grass-fed, halal, and any custom type)
- Targeted product recall and batch flagging by inspectors or the contract owner
- Single-call provenance query that assembles product, batch, animal, violations, and transfer count
- Temperature decode utility converting the uint encoding back to signed Celsius

---

## Architecture

```
CONTRACT-OWNER (deployer)
       |
       |-- registers / deactivates actors
       |
REGISTERED ACTORS (by role)
       |
       |-- FARMER       -> register animals, add feed records, record vet events
       |-- PROCESSOR    -> open batches, add animals, package products
       |-- INSPECTOR    -> record inspection results, issue recalls, flag batches
       |-- DISTRIBUTOR  -> hold and transfer products, log cold-chain readings
       |-- RETAILER     -> hold and transfer products, mark products sold
```

Data flows through four sequential stages, each requiring the previous stage to be complete:

```
Animal Registration
       |
       v
Feed & Vet Records (ongoing while alive)
       |
       v
Slaughter Batch (inspection must pass)
       |
       v
Product Packaging -> Cold-Chain Logs -> Custody Transfers -> Sale / Expiry / Recall
```

---

## Actor Roles

| Role | Constant | Permissions |
|---|---|---|
| Farmer | `ROLE-FARMER` (u1) | Register animals, transfer ownership, add feed records, close feed records, record vet events |
| Processor | `ROLE-PROCESSOR` (u2) | Open/close slaughter batches, add animals to batches, register packaged products |
| Distributor | `ROLE-DISTRIBUTOR` (u3) | Hold products, log temperature readings, transfer custody |
| Retailer | `ROLE-RETAILER` (u4) | Hold products, log temperature readings, transfer custody, mark products sold |
| Inspector | `ROLE-INSPECTOR` (u5) | Record vet events, record batch inspection results, issue product recalls, flag batches unsafe |

The contract owner (deployer) can deactivate any actor and may issue recalls or flag batches directly.

---

## Contract Functions

### Actor Registration

#### `register-actor`

Registers the caller as a supply-chain participant.

| Parameter | Type | Description |
|---|---|---|
| `role` | `uint` | Role constant between u1 and u5 |
| `name` | `string-ascii 64` | Display name of the person or organization |
| `license-id` | `string-ascii 32` | Regulatory or business license identifier |

Returns `(ok true)` on success. Each principal may register only once. Reverts with `ERR-ALREADY-REGISTERED` if the caller is already registered, or `ERR-INVALID-STATUS` if the role value is out of range.

---

#### `deactivate-actor`

Deactivates a registered participant. Only callable by the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `actor` | `principal` | Address of the actor to deactivate |

Returns `(ok true)`. A deactivated actor cannot perform any role-restricted actions. Reverts with `ERR-NOT-AUTHORIZED` if the caller is not the contract owner, or `ERR-NOT-REGISTERED` if the actor does not exist.

---

### Animal Lifecycle

#### `register-animal`

Creates a new animal record. Callable only by registered farmers. The block height at the time of the call is recorded as the birth date.

| Parameter | Type | Description |
|---|---|---|
| `species` | `string-ascii 32` | Species name (e.g., "cattle", "pig", "sheep") |
| `breed` | `string-ascii 64` | Breed name (e.g., "Angus", "Hereford") |
| `birth-location` | `string-ascii 128` | Farm or location description |
| `ear-tag` | `string-ascii 32` | Physical ear-tag identifier |

Returns `(ok animal-id)` where `animal-id` is the auto-incremented on-chain identifier.

---

#### `transfer-animal-ownership`

Transfers ownership of a living animal to another registered farmer.

| Parameter | Type | Description |
|---|---|---|
| `animal-id` | `uint` | Identifier of the animal |
| `new-owner` | `principal` | Address of the receiving farmer |

Returns `(ok true)`. The caller must be the current owner. The animal must have `STATUS-ALIVE`. Reverts with `ERR-INVALID-STATUS` if the animal is already slaughtered or processed.

---

### Feed Records

#### `add-feed-record`

Opens a new feed record for an animal. Multiple records can be open simultaneously to represent mixed feeding regimes.

| Parameter | Type | Description |
|---|---|---|
| `animal-id` | `uint` | Identifier of the animal |
| `feed-type` | `string-ascii 64` | Descriptive type (e.g., "grass-fed", "grain-finished") |
| `feed-source` | `string-ascii 128` | Origin of the feed (farm, supplier, etc.) |
| `antibiotic-free` | `bool` | Whether the feed contains no antibiotics |
| `hormone-free` | `bool` | Whether the feed contains no added hormones |
| `organic` | `bool` | Whether the feed is certified organic |

Returns `(ok record-index)`. Only the animal's owner (a registered farmer) may add records. The animal must be alive.

---

#### `close-feed-record`

Stamps the current block height as the end of an open feed record.

| Parameter | Type | Description |
|---|---|---|
| `animal-id` | `uint` | Identifier of the animal |
| `record-index` | `uint` | Index of the feed record to close |

Returns `(ok true)`. Only the animal's owner may close records.

---

### Veterinary Events

#### `record-vet-event`

Appends a veterinary event to an animal's history. Callable by the animal's owner (farmer) or any registered inspector.

| Parameter | Type | Description |
|---|---|---|
| `animal-id` | `uint` | Identifier of the animal |
| `event-type` | `string-ascii 64` | Category (e.g., "vaccination", "treatment", "inspection") |
| `description` | `string-ascii 256` | Free-text details of the event |
| `administered-by` | `string-ascii 128` | Name of the veterinarian or official |

Returns `(ok event-index)`.

---

### Certifications

#### `add-certification`

Attaches a certification record to either an animal or a product. Any registered (active) actor may call this function.

| Parameter | Type | Description |
|---|---|---|
| `entity-type` | `string-ascii 8` | Either `"animal"` or `"product"` |
| `entity-id` | `uint` | Identifier of the target entity |
| `cert-type` | `string-ascii 64` | Certification label (e.g., "organic", "halal", "grass-fed") |
| `issuer` | `string-ascii 128` | Name of the certifying body |
| `expires-at` | `(optional uint)` | Block height at which the certificate expires, or `none` |
| `cert-hash` | `string-ascii 64` | SHA-256 or similar hash of the off-chain certificate document |

Returns `(ok cert-index)`.

---

### Slaughter Batches

#### `open-slaughter-batch`

Creates a new slaughter batch at a processing facility. Only registered processors may call this.

| Parameter | Type | Description |
|---|---|---|
| `facility-name` | `string-ascii 128` | Name of the processing facility |
| `facility-license` | `string-ascii 32` | Regulatory license number of the facility |

Returns `(ok batch-id)`. The batch starts open and unpasssed.

---

#### `add-animal-to-batch`

Adds a living animal to an open batch and marks it as slaughtered. Only the processor who opened the batch may add animals.

| Parameter | Type | Description |
|---|---|---|
| `batch-id` | `uint` | Identifier of the target batch |
| `animal-id` | `uint` | Identifier of the animal to add |

Returns `(ok true)`. Reverts with `ERR-BATCH-CLOSED` if the batch is already closed, or `ERR-INVALID-STATUS` if the animal is not alive.

---

#### `record-inspection`

Records the result of a slaughter and processing inspection. Only registered inspectors may call this.

| Parameter | Type | Description |
|---|---|---|
| `batch-id` | `uint` | Identifier of the batch |
| `passed` | `bool` | `true` if the batch passed inspection |
| `notes` | `string-ascii 256` | Inspector's notes or findings |

Returns `(ok true)`. A batch must pass inspection before any products can be packaged from it.

---

#### `close-slaughter-batch`

Closes the batch so no further animals can be added. Must be called by the processor who opened the batch.

| Parameter | Type | Description |
|---|---|---|
| `batch-id` | `uint` | Identifier of the batch to close |

Returns `(ok true)`.

---

### Product Packaging

#### `register-product`

Creates a packaged product record from a slaughtered animal in an inspected batch. Only the processor who owns the batch may package products, and the batch must have passed inspection.

| Parameter | Type | Description |
|---|---|---|
| `batch-id` | `uint` | Source slaughter batch |
| `animal-id` | `uint` | Source animal (must belong to this batch) |
| `cut-type` | `string-ascii 64` | Description of the cut (e.g., "ribeye", "ground-beef", "loin") |
| `weight-grams` | `uint` | Weight of the package in grams |
| `grade` | `string-ascii 16` | Quality grade (e.g., "prime", "choice", "select") |
| `use-by-blocks` | `uint` | Number of blocks from the current height until expiry |

Returns `(ok product-id)`. After packaging, the animal status advances to `STATUS-PROCESSED`.

---

### Cold-Chain Management

#### `log-temperature`

Records a temperature reading for a product. The caller must be the current holder of the product.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Identifier of the product |
| `temp-stored` | `uint` | Encoded temperature value (see [Temperature Encoding](#temperature-encoding)) |
| `location` | `string-ascii 128` | Description of the storage or transit location |

Returns `(ok true)` if the temperature was within the safe range, `(ok false)` if a violation was detected. Out-of-range readings increment the violation counter for the product but do not automatically change product status. Recalled products cannot receive new temperature logs.

The safe range is between -1.0 C (stored as 490) and 4.0 C (stored as 540) inclusive.

---

### Product Transfer

#### `transfer-product`

Transfers custody of an active product from the current holder to another registered actor.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Identifier of the product |
| `to` | `principal` | Address of the receiving actor |
| `transfer-type` | `string-ascii 32` | Label for the transfer (e.g., "distribution", "retail", "sale") |

Returns `(ok true)`. Only the current holder may initiate a transfer. The receiving principal must be a registered, active actor. The product must be in `PRODUCT-ACTIVE` status.

---

#### `mark-product-sold`

Marks an active product as sold at retail. Only the retailer who currently holds the product may call this.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Identifier of the product |

Returns `(ok true)`.

---

#### `mark-product-expired`

Marks an active product as expired. May only be called after the product's `use-by-block` has passed. The caller must be the current holder.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Identifier of the product |

Returns `(ok true)`. Reverts with `ERR-INVALID-STATUS` if the use-by block has not yet passed.

---

### Recalls

#### `issue-product-recall`

Issues a recall for a specific product. Callable by any registered inspector or the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Identifier of the product to recall |
| `reason` | `string-ascii 256` | Explanation of the safety concern |

Returns `(ok true)`. Sets the product status to `PRODUCT-RECALLED` and stores the reason. A product that is already recalled cannot be recalled again.

---

#### `flag-batch-unsafe`

Flags an entire slaughter batch as unsafe by marking its inspection as failed and recording a reason. This does not automatically recall individual products; each must be recalled via `issue-product-recall`. Callable by inspectors or the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `batch-id` | `uint` | Identifier of the batch |
| `reason` | `string-ascii 256` | Explanation of the safety concern |

Returns `(ok true)`.

---

### Read-Only Queries

All read-only functions are free to call and require no authentication.

| Function | Parameters | Returns |
|---|---|---|
| `get-animal` | `animal-id uint` | Full animal record or `none` |
| `get-animal-feed-record` | `animal-id uint`, `record-index uint` | Feed record or `none` |
| `get-animal-feed-count` | `animal-id uint` | Number of feed records |
| `get-vet-event` | `animal-id uint`, `event-index uint` | Vet event record or `none` |
| `get-vet-event-count` | `animal-id uint` | Number of vet events |
| `get-slaughter-batch` | `batch-id uint` | Batch record or `none` |
| `get-batch-animal` | `batch-id uint`, `index uint` | Animal ID at position or `none` |
| `get-product` | `product-id uint` | Product record or `none` |
| `get-cold-chain-entry` | `product-id uint`, `log-index uint` | Temperature log entry or `none` |
| `get-cold-chain-log-count` | `product-id uint` | Number of temperature readings |
| `get-cold-chain-violations` | `product-id uint` | Number of out-of-range readings |
| `get-transfer-entry` | `product-id uint`, `transfer-index uint` | Transfer record or `none` |
| `get-transfer-count` | `product-id uint` | Number of custody transfers |
| `get-actor` | `actor principal` | Actor registration record or `none` |
| `get-certification` | `entity-type string-ascii 8`, `entity-id uint`, `cert-index uint` | Certification record or `none` |
| `get-certification-count` | `entity-type string-ascii 8`, `entity-id uint` | Number of certifications |
| `get-protocol-stats` | none | Totals and next IDs for animals, batches, and products |
| `is-product-safe` | `product-id uint` | `true` if active, unrecalled, and within use-by window |
| `decode-temp` | `temp-stored uint` | `{ negative: bool, tenths-celsius: uint }` |
| `get-product-provenance` | `product-id uint` | Composite record: product, batch, animal, violations, transfer count |

---

## Temperature Encoding

Clarity does not natively support signed integers, so temperatures are stored using an offset encoding:

```
stored_value = (actual_celsius * 10) + 500
```

| Actual Temperature | Stored Value |
|---|---|
| -1.0 C | 490 |
| 0.0 C | 500 |
| 2.5 C | 525 |
| 4.0 C | 540 |

The safe cold-chain range is -1.0 C to 4.0 C (stored values 490 to 540 inclusive).

To decode a stored value off-chain:

```
if stored >= 500:
    celsius = (stored - 500) / 10.0
else:
    celsius = -((500 - stored) / 10.0)
```

The on-chain `decode-temp` read-only function returns `{ negative: bool, tenths-celsius: uint }`. For example, stored value `490` returns `{ negative: true, tenths-celsius: 10 }`, which represents -1.0 C.

---

## Error Codes

| Constant | Code | Cause |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | u100 | Caller lacks the required role or ownership |
| `ERR-ANIMAL-NOT-FOUND` | u101 | No animal exists for the given ID |
| `ERR-ANIMAL-ALREADY-EXISTS` | u102 | Reserved for future use |
| `ERR-BATCH-NOT-FOUND` | u103 | No batch exists for the given ID |
| `ERR-BATCH-ALREADY-EXISTS` | u104 | Reserved for future use |
| `ERR-PRODUCT-NOT-FOUND` | u105 | No product exists for the given ID |
| `ERR-PRODUCT-ALREADY-EXISTS` | u106 | Reserved for future use |
| `ERR-INVALID-STATUS` | u107 | Entity is not in the required status for this action |
| `ERR-ALREADY-REGISTERED` | u108 | Caller is already a registered actor |
| `ERR-NOT-REGISTERED` | u109 | Caller or target principal is not a registered actor |
| `ERR-COLD-CHAIN-VIOLATION` | u110 | Reserved for future use |
| `ERR-INVALID-TEMP` | u111 | Reserved for future use |
| `ERR-BATCH-CLOSED` | u112 | Batch is closed and cannot receive more animals |
| `ERR-PRODUCT-RECALLED` | u113 | Product has been recalled and cannot be further modified |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Node.js](https://nodejs.org/) v18 or later (optional, for off-chain tooling)
- [Stacks CLI](https://docs.stacks.co/docs/cli) (optional, for mainnet/testnet deployment)

### Set Up a New Clarinet Project

```bash
clarinet new pasture
cd pasture
```

### Add the Contract

Copy `pasture.clar` into the `contracts/` directory:

```bash
cp /path/to/pasture.clar contracts/pasture.clar
```

Register the contract in `Clarinet.toml`:

```toml
[contracts.pasture]
path = "contracts/pasture.clar"
clarity_version = 2
epoch = "3.0"
```

### Verify the Contract

```bash
clarinet check
```

A successful check will report no errors or warnings.

---

## Testing

Write tests in the `tests/` directory using Clarinet's Vitest integration.

```bash
clarinet test
```

A minimal test file outline is shown below:

```typescript
import { describe, it, expect } from "vitest";
import { Cl } from "@stacks/transactions";
import { initSimnet } from "@hirosystems/clarinet-sdk";

const simnet = await initSimnet();
const accounts = simnet.getAccounts();

const deployer    = accounts.get("deployer")!;
const farmer      = accounts.get("wallet_1")!;
const processor   = accounts.get("wallet_2")!;
const inspector   = accounts.get("wallet_3")!;
const distributor = accounts.get("wallet_4")!;
const retailer    = accounts.get("wallet_5")!;

describe("pasture", () => {
  it("registers a farmer and an animal", () => {
    // Register farmer
    const regResult = simnet.callPublicFn(
      "pasture",
      "register-actor",
      [Cl.uint(1), Cl.stringAscii("Green Meadow Farm"), Cl.stringAscii("FM-001")],
      farmer
    );
    expect(regResult.result).toBeOk(Cl.bool(true));

    // Register animal
    const animalResult = simnet.callPublicFn(
      "pasture",
      "register-animal",
      [
        Cl.stringAscii("cattle"),
        Cl.stringAscii("Angus"),
        Cl.stringAscii("Green Meadow Farm, Montana"),
        Cl.stringAscii("GM-0042")
      ],
      farmer
    );
    expect(animalResult.result).toBeOk(Cl.uint(1));
  });

  it("rejects packaging from an uninspected batch", () => {
    // ... setup batch, skip inspection, attempt register-product
    // expect ERR-NOT-AUTHORIZED (u100)
  });

  it("logs a cold-chain violation for an out-of-range reading", () => {
    // temp-stored = 560 represents 6.0 C, above the 4.0 C maximum
    // expect log-temperature to return (ok false)
    // expect get-cold-chain-violations to return u1
  });
});
```

Run with coverage:

```bash
clarinet test --coverage
```

---

## Deployment

### Local Development (Clarinet Console)

Start an interactive session against a local simnet:

```bash
clarinet console
```

Example session:

```clarity
;; Register as a farmer (wallet_1)
(contract-call? .pasture register-actor u1 "Green Meadow Farm" "FM-001")

;; Register an animal
(contract-call? .pasture register-animal "cattle" "Angus" "Montana, USA" "GM-0042")

;; Query the animal
(contract-call? .pasture get-animal u1)
```

### Testnet Deployment

1. Configure your testnet account in `settings/Testnet.toml`:

```toml
[network]
name = "testnet"

[accounts.deployer]
mnemonic = "YOUR MNEMONIC HERE"
```

2. Deploy:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

The deployment plan will be written to `deployments/` and applied against the Stacks testnet. The contract address will follow the pattern `ST<deployer-address>.pasture`.

### Mainnet Deployment

1. Configure your mainnet account in `settings/Mainnet.toml` using the same structure as above with a funded mainnet wallet.

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

Confirm you have sufficient STX in your deployer wallet to cover the contract deployment fee before applying.

### Post-Deployment Checklist

- Verify the contract is live using the Stacks Explorer at `https://explorer.hiro.so`
- Call `get-protocol-stats` to confirm the contract is initialized with zero animals, batches, and products
- Register at least one actor of each role for integration testing
- Document the deployed contract address for off-chain integrations

---

## License

MIT