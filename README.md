# InkDAO

InkDAO is an on-chain governance protocol for collaborative, interactive storytelling. Writers and readers co-govern narrative direction by staking INK tokens to propose story arcs, submit competing chapter drafts, and vote on which direction a story takes next. Every narrative decision — from high-level arcs to individual chapter selections and retcons — is resolved transparently through token-weighted governance on the Stacks blockchain.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [INK Token](#ink-token)
- [Membership Tiers](#membership-tiers)
- [Governance Parameters](#governance-parameters)
- [Proposal Types](#proposal-types)
- [Contract Architecture](#contract-architecture)
- [Contract Functions](#contract-functions)
  - [Membership](#membership)
  - [Token](#token)
  - [Story Management](#story-management)
  - [Chapter Submissions](#chapter-submissions)
  - [Governance Proposals](#governance-proposals)
  - [Voting](#voting)
  - [Finalizing and Executing Proposals](#finalizing-and-executing-proposals)
  - [Admin and Emergency](#admin-and-emergency)
  - [Read-Only Queries](#read-only-queries)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [Security Considerations](#security-considerations)

---

## Overview

InkDAO replaces traditional editorial control with decentralized community governance. Any holder of INK tokens can stake their tokens to join the DAO and participate in shaping ongoing narratives. The tier a member occupies determines what governance actions they may take — from simply voting as a Reader up to curating stories and proposing governance parameter changes as a Lore-Keeper.

Narratives are organized as Stories containing sequential Chapters. Writers submit competing chapter drafts, and the community votes to determine which draft becomes the canonical next chapter. Finalized chapters are stored on-chain (by content hash) and can be locked against future modification by Editors.

---

## Features

- **Token-weighted governance** — voting power is proportional to staked INK
- **Four membership tiers** — Reader, Writer, Editor, and Lore-Keeper, each unlocking additional capabilities
- **Collaborative storytelling** — multiple writers can submit competing chapter drafts; the community chooses the winner
- **Five proposal types** — story arcs, chapter selection, retcons, governance parameter changes, and treasury spending
- **On-chain content integrity** — chapters are anchored to off-chain content via a 32-byte hash (suitable for IPFS CIDs)
- **Reputation system** — winning authors accumulate on-chain reputation and chapter win counts
- **Mutable governance parameters** — voting period, quorum, and approval thresholds can be changed via passed proposals
- **Writer submission cooldown** — prevents spam by enforcing a ~1-day gap between submissions per writer
- **Treasury management** — a 2% fee on unstaking builds a DAO treasury that can be spent via approved proposals
- **Chapter locking** — Editors can lock finalized chapters to protect canonical narrative from retcons
- **Emergency pause** — the contract owner can halt all DAO operations if needed

---

## INK Token

INK is the native SIP-010-compatible fungible token of InkDAO. It is defined using `define-fungible-token` and uses 6 decimal places (micro-INK). All stake thresholds in the contract are expressed in micro-INK.

| Unit | Value |
|------|-------|
| 1 micro-INK | 0.000001 INK |
| 1 INK | 1,000,000 micro-INK |

Tokens are minted by the contract owner for bootstrapping and future distribution. Standard transfers are available to any holder.

---

## Membership Tiers

Joining InkDAO requires staking a minimum amount of INK. The tier is automatically calculated from the total staked balance and upgrades or downgrades as stake changes.

| Tier | Constant | Minimum Stake | Capabilities |
|------|----------|---------------|--------------|
| Reader | `TIER-READER` (u1) | 10 INK | Vote on open binary proposals |
| Writer | `TIER-WRITER` (u2) | 100 INK | Submit chapters, create arc and chapter proposals, vote |
| Editor | `TIER-EDITOR` (u3) | 500 INK | All Writer rights, propose retcons/param/treasury changes, curate stories, lock chapters, veto minor proposals |
| Lore-Keeper | `TIER-LORE-KEEPER` (u4) | 1,000 INK | Full governance rights, archive any story |

---

## Governance Parameters

The following parameters govern voting behavior. The default values are set as constants, but the mutable copies can be updated through a passed `PROPOSAL-TYPE-PARAM` proposal.

| Parameter | Default | Description |
|-----------|---------|-------------|
| Voting period | 1,008 blocks (~7 days) | How long voting remains open after proposal creation |
| Quorum | 20% | Minimum share of total staked weight that must participate for a result to be valid |
| Approval threshold | 51% | Share of participating votes that must be in favor for a binary proposal to pass |
| Editor approval threshold | 67% | Supermajority required for Editor-class proposals (constant, not mutable) |
| Submission cooldown | 144 blocks (~1 day) | Minimum gap between chapter submissions by the same writer |
| Treasury fee | 2% (200 bps) | Fee taken from unstaked amounts and credited to the DAO treasury |

---

## Proposal Types

| Type | Constant | Required Tier | Description |
|------|----------|---------------|-------------|
| Arc | `PROPOSAL-TYPE-ARC` (u1) | Writer | Propose a new story arc or major narrative direction |
| Chapter | `PROPOSAL-TYPE-CHAPTER` (u2) | Writer | Vote among competing chapter submissions |
| Retcon | `PROPOSAL-TYPE-RETCON` (u3) | Editor | Edit or correct a previously finalized chapter |
| Parameter | `PROPOSAL-TYPE-PARAM` (u4) | Editor | Change a mutable governance parameter |
| Treasury | `PROPOSAL-TYPE-TREASURY` (u5) | Editor | Spend INK from the DAO treasury |

---

## Contract Architecture

### Data Variables

| Variable | Type | Description |
|----------|------|-------------|
| `total-staked` | uint | Sum of all staked INK across all members |
| `total-members` | uint | Current active member count |
| `story-counter` | uint | Auto-incrementing ID for stories |
| `chapter-counter` | uint | Auto-incrementing ID for finalized chapters |
| `proposal-counter` | uint | Auto-incrementing ID for proposals |
| `submission-counter` | uint | Auto-incrementing ID for chapter submissions |
| `treasury-balance` | uint | Accumulated treasury balance in micro-INK |
| `dao-paused` | bool | Emergency pause flag |
| `param-voting-period` | uint | Mutable copy of the voting period in blocks |
| `param-quorum-percent` | uint | Mutable quorum threshold |
| `param-approval-pct` | uint | Mutable approval threshold |

### Data Maps

| Map | Key | Description |
|-----|-----|-------------|
| `members` | `{ member: principal }` | Member profile including tier, stake, statistics, and reputation |
| `stories` | `{ story-id: uint }` | Top-level narrative container |
| `chapters` | `{ chapter-id: uint }` | Finalized, canonical narrative segments |
| `submissions` | `{ submission-id: uint }` | Competing chapter drafts pending a vote |
| `proposals` | `{ proposal-id: uint }` | Governance proposals of any type |
| `votes` | `{ proposal-id: uint, voter: principal }` | Individual vote records (prevents double voting) |
| `story-proposals` | `{ story-id: uint, proposal-id: uint }` | Index of proposals associated with a story |
| `story-chapter-submissions` | `{ story-id: uint, chapter-num: uint, submission-id: uint }` | Index of submissions per story chapter |
| `writer-last-submission` | `{ writer: principal }` | Tracks last submission block height for cooldown enforcement |
| `treasury-proposals` | `{ proposal-id: uint }` | Additional metadata for treasury spend proposals |

---

## Contract Functions

### Membership

#### `join-dao`

```
(join-dao (stake-amount uint)) -> (response uint uint)
```

Joins InkDAO by staking `stake-amount` micro-INK. The caller must not already be a member, and `stake-amount` must be at least `STAKE-READER` (10,000,000 micro-INK). INK tokens are transferred from the caller to the contract. Returns the assigned tier number on success.

| Parameter | Type | Description |
|-----------|------|-------------|
| `stake-amount` | uint | Amount of micro-INK to stake |

---

#### `add-stake`

```
(add-stake (additional uint)) -> (response uint uint)
```

Increases an existing member's stake by `additional` micro-INK. Automatically recalculates and updates the member's tier if a new threshold is crossed. Returns the updated tier number.

| Parameter | Type | Description |
|-----------|------|-------------|
| `additional` | uint | Additional micro-INK to stake |

---

#### `unstake`

```
(unstake (amount uint)) -> (response uint uint)
```

Withdraws `amount` micro-INK from the caller's stake. A 2% treasury fee is deducted from the withdrawn amount; the net amount is returned to the caller. If the remaining stake drops to zero, the member is removed from the registry. Returns the net amount received after fee deduction.

| Parameter | Type | Description |
|-----------|------|-------------|
| `amount` | uint | Amount of micro-INK to withdraw |

---

### Token

#### `mint-ink`

```
(mint-ink (amount uint) (recipient principal)) -> (response bool uint)
```

Mints `amount` micro-INK to `recipient`. Callable only by the contract owner. Intended for bootstrapping and future distribution mechanics.

| Parameter | Type | Description |
|-----------|------|-------------|
| `amount` | uint | Amount of micro-INK to mint |
| `recipient` | principal | Address to receive the minted tokens |

---

#### `transfer-ink`

```
(transfer-ink (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34)))) -> (response bool uint)
```

Transfers `amount` micro-INK from `sender` to `recipient`. The transaction sender must equal `sender`. Optionally prints a memo on-chain.

| Parameter | Type | Description |
|-----------|------|-------------|
| `amount` | uint | Amount of micro-INK to transfer |
| `sender` | principal | Source address (must equal `tx-sender`) |
| `recipient` | principal | Destination address |
| `memo` | `(optional (buff 34))` | Optional on-chain memo |

---

### Story Management

#### `create-story`

```
(create-story (title (string-ascii 64)) (summary (string-ascii 256)) (genre (string-ascii 32))) -> (response uint uint)
```

Creates a new story with the calling member as creator. Requires Writer tier or above. The story begins in active status (`u1`) with `active-chapter` set to `u1`. Returns the new story ID.

| Parameter | Type | Description |
|-----------|------|-------------|
| `title` | `(string-ascii 64)` | Story title (must be non-empty, max 64 chars) |
| `summary` | `(string-ascii 256)` | Short story summary (max 256 chars) |
| `genre` | `(string-ascii 32)` | Story genre label (max 32 chars) |

---

#### `archive-story`

```
(archive-story (story-id uint)) -> (response bool uint)
```

Sets the story status to archived (`u3`). Only the story's creator or a Lore-Keeper may call this function.

| Parameter | Type | Description |
|-----------|------|-------------|
| `story-id` | uint | ID of the story to archive |

---

### Chapter Submissions

#### `submit-chapter`

```
(submit-chapter (story-id uint) (chapter-num uint) (title (string-ascii 64)) (summary (string-ascii 256)) (content-hash (buff 32))) -> (response uint uint)
```

Submits a draft chapter for community voting. The submission must target the story's current `active-chapter`. The writer must satisfy the submission cooldown period (~1 day between submissions). `content-hash` should be a 32-byte hash of the full off-chain content (e.g., an IPFS CID digest). Returns the new submission ID.

| Parameter | Type | Description |
|-----------|------|-------------|
| `story-id` | uint | ID of the target story |
| `chapter-num` | uint | Chapter number being submitted (must match `active-chapter`) |
| `title` | `(string-ascii 64)` | Chapter title |
| `summary` | `(string-ascii 256)` | Chapter summary |
| `content-hash` | `(buff 32)` | 32-byte hash of the full chapter content |

---

### Governance Proposals

#### `create-proposal`

```
(create-proposal (proposal-type uint) (story-id uint) (title (string-ascii 64)) (summary (string-ascii 256)) (param-key (string-ascii 32)) (param-value uint)) -> (response uint uint)
```

Creates a binary (for/against) governance proposal. Valid proposal types for this function are `PROPOSAL-TYPE-ARC` (u1), `PROPOSAL-TYPE-RETCON` (u3), `PROPOSAL-TYPE-PARAM` (u4), and `PROPOSAL-TYPE-TREASURY` (u5). Retcon, parameter, and treasury proposals require Editor tier or above; arc proposals require Writer tier. The quorum weight is snapshotted from `total-staked` at creation time. Returns the new proposal ID.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-type` | uint | One of the valid binary proposal type constants |
| `story-id` | uint | Associated story ID; pass `u0` for DAO-wide proposals |
| `title` | `(string-ascii 64)` | Proposal title |
| `summary` | `(string-ascii 256)` | Proposal description |
| `param-key` | `(string-ascii 32)` | Parameter name to change (for `PROPOSAL-TYPE-PARAM`; pass `""` otherwise) |
| `param-value` | uint | New parameter value (for `PROPOSAL-TYPE-PARAM`; pass `u0` otherwise) |

---

#### `create-chapter-proposal`

```
(create-chapter-proposal (story-id uint) (chapter-num uint) (title (string-ascii 64)) (summary (string-ascii 256))) -> (response uint uint)
```

Creates a chapter-selection proposal that pits competing submissions against each other. Voting is done by choosing a specific submission ID rather than a binary for/against choice. The story must be active and `chapter-num` must equal the story's `active-chapter`. Requires Writer tier or above. Returns the new proposal ID.

| Parameter | Type | Description |
|-----------|------|-------------|
| `story-id` | uint | ID of the story whose next chapter is being decided |
| `chapter-num` | uint | Chapter number to decide (must equal `active-chapter`) |
| `title` | `(string-ascii 64)` | Proposal title |
| `summary` | `(string-ascii 256)` | Proposal description |

---

#### `attach-treasury-details`

```
(attach-treasury-details (proposal-id uint) (recipient principal) (amount uint) (memo (string-ascii 64))) -> (response bool uint)
```

Attaches spend details to an active treasury proposal. Must be called by the proposal's creator while the proposal is still in active status (`u0`). This must be called before voting ends in order for `execute-treasury-proposal` to succeed.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the treasury proposal |
| `recipient` | principal | Address that will receive the funds |
| `amount` | uint | Amount of micro-INK to send |
| `memo` | `(string-ascii 64)` | Short memo describing the spend |

---

### Voting

#### `vote-binary`

```
(vote-binary (proposal-id uint) (choice uint)) -> (response bool uint)
```

Casts a vote on a binary proposal. `choice` must be `u1` (for) or `u2` (against). Vote weight equals the caller's current staked amount. Each member may vote only once per proposal. Cannot be used on chapter proposals.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the proposal to vote on |
| `choice` | uint | `u1` for approval, `u2` for rejection |

---

#### `vote-chapter`

```
(vote-chapter (proposal-id uint) (submission-id uint)) -> (response bool uint)
```

Casts a vote on a chapter proposal by selecting a specific submission. Vote weight equals the caller's current staked amount and is accumulated on the chosen submission's `vote-count`. The leading submission (by total staked weight) is tracked in `winning-choice` on the proposal in real time.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the chapter proposal |
| `submission-id` | uint | ID of the chapter submission to vote for |

---

### Finalizing and Executing Proposals

#### `finalize-proposal`

```
(finalize-proposal (proposal-id uint)) -> (response bool uint)
```

Finalizes a binary proposal after its voting period has ended. Checks whether quorum was met and whether the approval threshold was reached. Sets proposal status to `u1` (passed) or `u2` (failed). Cannot be used on chapter proposals. Returns `true` if the proposal passed.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the binary proposal to finalize |

---

#### `finalize-chapter-proposal`

```
(finalize-chapter-proposal (proposal-id uint)) -> (response uint uint)
```

Finalizes and immediately executes a chapter proposal after its voting period ends. Verifies quorum, then commits the winning submission as a new finalized chapter entry, advances the story's `active-chapter` counter, and awards reputation (`+10`) and a chapter win to the winning author. Sets the proposal status to `u4` (executed). Returns the new chapter ID.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the chapter proposal to finalize and execute |

---

#### `execute-param-proposal`

```
(execute-param-proposal (proposal-id uint)) -> (response bool uint)
```

Executes a passed (`u1`) parameter proposal by updating the corresponding mutable governance variable. Supported keys are `"voting-period"`, `"quorum-percent"` (must be between 5 and 51), and `"approval-pct"` (must be between 51 and 90).

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the passed parameter proposal to execute |

---

#### `execute-treasury-proposal`

```
(execute-treasury-proposal (proposal-id uint)) -> (response uint uint)
```

Executes a passed (`u1`) treasury proposal by transferring the specified INK amount from the DAO treasury to the designated recipient. Verifies that the treasury balance is sufficient. Sets proposal status to `u4` (executed). Returns the amount transferred.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | uint | ID of the passed treasury proposal to execute |

---

### Admin and Emergency

#### `set-dao-paused`

```
(set-dao-paused (paused bool)) -> (response bool uint)
```

Pauses or unpauses the DAO. When paused, all state-changing public functions that call `is-dao-active` will reject with `ERR-NOT-AUTHORIZED`. Callable only by the contract owner.

| Parameter | Type | Description |
|-----------|------|-------------|
| `paused` | bool | `true` to pause, `false` to resume |

---

#### `lock-chapter`

```
(lock-chapter (chapter-id uint)) -> (response bool uint)
```

Permanently marks a finalized chapter as locked, signaling that it cannot be retconned without a supermajority. Requires Editor tier or above. Locking is irreversible through this interface.

| Parameter | Type | Description |
|-----------|------|-------------|
| `chapter-id` | uint | ID of the chapter to lock |

---

### Read-Only Queries

#### `get-member-info`

```
(get-member-info (addr principal)) -> (optional { tier, staked, joined-at, stories-started, chapters-won, votes-cast, reputation })
```

Returns the full member profile for `addr`, or `none` if the address is not a member.

---

#### `get-story`

```
(get-story (story-id uint)) -> (optional { title, summary, creator, created-at, active-chapter, total-chapters, status, genre, total-votes })
```

Returns story metadata for the given `story-id`.

---

#### `get-chapter`

```
(get-chapter (chapter-id uint)) -> (optional { story-id, chapter-num, title, summary, content-hash, author, finalized-at, votes-received, locked })
```

Returns the finalized chapter record for the given `chapter-id`.

---

#### `get-proposal`

```
(get-proposal (proposal-id uint)) -> (optional { proposal-type, story-id, title, summary, proposer, created-at, voting-ends-at, status, votes-for, votes-against, quorum-weight, winning-choice, param-key, param-value })
```

Returns all proposal data for the given `proposal-id`.

---

#### `get-submission`

```
(get-submission (submission-id uint)) -> (optional { story-id, chapter-num, title, summary, content-hash, author, submitted-at, vote-count, active })
```

Returns chapter submission data for the given `submission-id`.

---

#### `get-vote`

```
(get-vote (proposal-id uint) (voter principal)) -> (optional { choice, weight, cast-at })
```

Returns the vote record cast by `voter` on `proposal-id`, or `none` if no vote was cast.

---

#### `get-treasury-proposal`

```
(get-treasury-proposal (proposal-id uint)) -> (optional { recipient, amount, memo })
```

Returns treasury spend details attached to a treasury proposal.

---

#### `get-dao-stats`

```
(get-dao-stats) -> { total-staked, total-members, story-count, chapter-count, proposal-count, treasury, paused }
```

Returns a snapshot of aggregate DAO statistics.

---

#### `get-governance-params`

```
(get-governance-params) -> { voting-period, quorum-percent, approval-pct }
```

Returns the current mutable governance parameter values.

---

#### `get-ink-balance`

```
(get-ink-balance (addr principal)) -> uint
```

Returns the total INK token balance (staked and unstaked) held by `addr`.

---

#### `is-proposal-passing`

```
(is-proposal-passing (proposal-id uint)) -> (response { quorum-met, majority, votes-for, votes-against, total-votes, quorum-needed } uint)
```

Returns live vote tallies and a boolean status indicating whether the current vote count meets quorum and the approval threshold. Useful for monitoring proposals before voting closes.

---

#### `blocks-until-vote-ends`

```
(blocks-until-vote-ends (proposal-id uint)) -> (response uint uint)
```

Returns the number of blocks remaining before voting closes on the given proposal. Returns `u0` if voting has already ended.

---

#### `writer-cooldown-remaining`

```
(writer-cooldown-remaining (writer principal)) -> uint
```

Returns the number of blocks a writer must still wait before they can submit another chapter. Returns `u0` if the writer is free to submit immediately.

---

## Error Codes

| Code | Constant | Meaning |
|------|----------|---------|
| u100 | `ERR-NOT-AUTHORIZED` | Caller lacks permission or DAO is paused |
| u101 | `ERR-NOT-MEMBER` | Caller is not a registered DAO member |
| u102 | `ERR-ALREADY-MEMBER` | Caller has already joined the DAO |
| u103 | `ERR-INSUFFICIENT-STAKE` | Stake amount is too low or treasury balance is insufficient |
| u104 | `ERR-STORY-NOT-FOUND` | No story exists with the given ID |
| u105 | `ERR-CHAPTER-NOT-FOUND` | No chapter or submission exists with the given ID |
| u106 | `ERR-PROPOSAL-NOT-FOUND` | No proposal exists with the given ID |
| u107 | `ERR-PROPOSAL-EXPIRED` | Voting period has ended |
| u108 | `ERR-PROPOSAL-ACTIVE` | Proposal voting is still ongoing; cannot finalize yet |
| u109 | `ERR-ALREADY-VOTED` | Caller has already voted on this proposal |
| u110 | `ERR-VOTING-CLOSED` | Proposal is not in active status |
| u111 | `ERR-QUORUM-NOT-MET` | Total votes did not reach quorum threshold |
| u112 | `ERR-INVALID-PARAM` | A parameter value is out of range or invalid |
| u113 | `ERR-STORY-CLOSED` | Story is not in active status |
| u114 | `ERR-CHAPTER-LOCKED` | Chapter is locked and cannot be modified |
| u115 | `ERR-ZERO-AMOUNT` | Amount must be greater than zero |
| u116 | `ERR-TRANSFER-FAILED` | Token transfer failed |
| u117 | `ERR-ALREADY-SUBMITTED` | Submission already exists (reserved) |
| u118 | `ERR-NOT-WRITER` | Caller does not hold Writer tier or above |
| u119 | `ERR-COOLDOWN-ACTIVE` | Writer must wait before submitting again |

---

## Installation

InkDAO is developed and tested using [Clarinet](https://github.com/hirosystems/clarinet), Hiro's Clarity development toolchain.

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet/releases) v2.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for Clarinet's test runner)
- Git

### Clone and Initialize

```bash
git clone https://github.com/your-org/inkdao.git
cd inkdao
```

### Project Structure

```
inkdao/
├── contracts/
│   └── inkdao.clar          # Main contract
├── tests/
│   └── inkdao.test.ts       # Clarinet test suite
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
└── Clarinet.toml
```

### Configure Clarinet.toml

Ensure your `Clarinet.toml` includes the contract entry:

```toml
[contracts.inkdao]
path = "contracts/inkdao.clar"
clarity_version = 2
epoch = "2.5"
```

### Run Tests

```bash
clarinet test
```

### Open the REPL

```bash
clarinet console
```

Once inside the REPL you can interact with the contract directly:

```clarity
;; Mint some INK to a test address
(contract-call? .inkdao mint-ink u5000000000 tx-sender)

;; Join as a Writer (stake 100 INK)
(contract-call? .inkdao join-dao u100000000)

;; Check your member info
(contract-call? .inkdao get-member-info tx-sender)
```

---

## Deployment

### Devnet (local)

Start a local Stacks devnet and deploy all contracts:

```bash
clarinet integrate
```

This launches a local Bitcoin and Stacks node pair as defined in `settings/Devnet.toml`, mines initial blocks, and deploys the contract automatically.

### Testnet

1. Fund a Stacks testnet wallet from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Add your deployer key to `settings/Testnet.toml`:

```toml
[accounts.deployer]
mnemonic = "your twenty four word mnemonic phrase goes here ..."
```

3. Deploy using the Clarinet CLI:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

Clarinet generates a deployment plan in `deployments/` and submits the contract transaction to the Stacks testnet. The deployment will be confirmed once the transaction is anchored in a Stacks block.

4. Note the deployed contract address from the CLI output. It will be in the form:

```
ST1XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX.inkdao
```

### Mainnet

1. Ensure your deployer wallet holds sufficient STX to cover deployment fees (approximately 2–5 STX depending on contract size).

2. Update `settings/Mainnet.toml` with your mainnet deployer mnemonic.

3. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

4. Inspect the generated plan in `deployments/default.mainnet-plan.yaml` and confirm the contract source hash and fee estimates.

5. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

### Post-Deployment: Bootstrap INK Supply

After deployment, the contract owner must mint an initial INK supply and distribute tokens to founding members before the DAO can be used:

```clarity
;; Mint initial supply to deployer (e.g., 10,000,000 INK)
(contract-call? .inkdao mint-ink u10000000000000 tx-sender)

;; Distribute to founding members
(contract-call? .inkdao transfer-ink u1000000000 tx-sender 'SP... none)
```

---

## Usage Examples

### Joining as a Writer

```clarity
;; Approve the contract to spend your INK, then join with 100 INK
(contract-call? .inkdao join-dao u100000000)
```

### Creating a Story

```clarity
(contract-call? .inkdao create-story
  "The Hollow Meridian"
  "A city that folds time discovers its architect never died."
  "Science Fiction")
```

### Submitting a Chapter Draft

```clarity
;; content-hash is a 32-byte IPFS CID digest (Qm... or bafy... sha256)
(contract-call? .inkdao submit-chapter
  u1       ;; story-id
  u1       ;; chapter-num (must match active-chapter)
  "The First Fold"
  "Engineers breach the meridian barrier for the first time."
  0x9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08)
```

### Creating and Voting on a Chapter Proposal

```clarity
;; Create the proposal (Writer+ only)
(contract-call? .inkdao create-chapter-proposal
  u1 u1
  "Choose Chapter 1: The First Fold"
  "Vote for the chapter draft that best opens the story.")

;; Vote for submission u1 on proposal u1
(contract-call? .inkdao vote-chapter u1 u1)

;; After the voting period, finalize and commit the winner
(contract-call? .inkdao finalize-chapter-proposal u1)
```

### Checking Live Vote Status

```clarity
(contract-call? .inkdao is-proposal-passing u1)
;; => (ok { quorum-met: true, majority: true, votes-for: u500000000, votes-against: u50000000, total-votes: u550000000, quorum-needed: u110000000 })
```

### Proposing a Governance Parameter Change

```clarity
;; Editor+ only: propose changing quorum to 25%
(contract-call? .inkdao create-proposal
  u4      ;; PROPOSAL-TYPE-PARAM
  u0      ;; DAO-wide
  "Raise quorum to 25%"
  "Increase participation requirement for stronger legitimacy."
  "quorum-percent"
  u25)

;; After passing, execute it
(contract-call? .inkdao execute-param-proposal u2)
```

---

## Security Considerations

- **Stake-at-vote-time weighting** — vote weight is taken from `staked` at the moment of casting. Members who unstake after voting do not have their influence retroactively reduced, and the quorum weight is snapshotted at proposal creation time. Be aware that large coordinated unstaking before finalization could affect quorum calculations.
- **No timelock on execution** — passed proposals can be executed immediately after `finalize-proposal`. Integrators building front-ends should consider adding an off-chain delay for high-impact proposals.
- **Content hash integrity** — the contract stores a 32-byte `content-hash` for chapters but does not verify the hash against any on-chain content. The DAO must maintain social consensus that off-chain content (e.g., IPFS) corresponds to the stored hash.
- **Owner privileges** — the contract owner retains the ability to mint unlimited INK and to pause the DAO. For full decentralization, ownership should be transferred to a multisig or renounced after the initial token distribution is complete.
- **Winning-choice tracking** — during chapter voting, `winning-choice` is updated incrementally using the vote count at the time of each cast. If two submissions receive identical weighted votes, the first to reach that count retains the lead. Auditors should review the tie-breaking logic in `vote-chapter` for edge cases.
- **Cooldown bypass** — the submission cooldown applies per writer address. Multiple wallets controlled by one party could circumvent this limit. Consider complementary off-chain moderation for high-stakes story governance.
- **Clarity version** — this contract targets Clarity 2. Deploying under Clarity 1 will fail due to syntax differences. Confirm the `clarity_version` in `Clarinet.toml` before deployment.