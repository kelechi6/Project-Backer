# Decentralized Crowdfunding Platform

A trustless crowdfunding system built on the Stacks blockchain that enables campaign creation, contributions, automated fund distribution, and refund mechanisms using Clarity smart contracts.

## Overview

This smart contract provides a complete crowdfunding platform with built-in governance, fee management, and automated refund capabilities. Campaign creators can launch funding campaigns with specific goals and deadlines, while contributors can fund campaigns and receive automatic refunds if goals are not met.

## Key Features

- **Campaign Management**: Create and manage crowdfunding campaigns with customizable goals and deadlines
- **Secure Contributions**: Contributors can fund campaigns with automatic tracking and receipt generation
- **Automated Refunds**: Automatic refund eligibility when campaigns fail to meet their funding goals
- **Platform Fees**: Configurable platform fee system with maximum caps for sustainability
- **Emergency Controls**: Owner-controlled emergency deactivation for campaign security
- **Comprehensive Tracking**: Track contributor history, campaign statistics, and lifetime contributions
- **Flexible Duration**: Configurable minimum and maximum campaign durations

## Contract Architecture

### Constants

#### Error Codes
- `ERR-OWNER-ONLY (u100)`: Operation restricted to contract owner
- `ERR-NOT-FOUND (u101)`: Campaign or resource not found
- `ERR-UNAUTHORIZED (u102)`: User not authorized for operation
- `ERR-ALREADY-EXISTS (u103)`: Resource already exists
- `ERR-INVALID-AMOUNT (u104)`: Invalid amount provided
- `ERR-CAMPAIGN-ENDED (u105)`: Campaign has ended
- `ERR-CAMPAIGN-NOT-ENDED (u106)`: Campaign still active
- `ERR-GOAL-NOT-MET (u107)`: Funding goal not reached
- `ERR-GOAL-ALREADY-MET (u108)`: Funding goal already achieved
- `ERR-ALREADY-WITHDRAWN (u109)`: Funds already withdrawn
- `ERR-NO-CONTRIBUTIONS (u110)`: No contributions made
- `ERR-REFUND-NOT-AVAILABLE (u111)`: Refund conditions not met
- `ERR-INVALID-DEADLINE (u112)`: Invalid deadline specified
- `ERR-CAMPAIGN-ACTIVE (u113)`: Campaign still has active contributions
- `ERR-TRANSFER-FAILED (u114)`: Token transfer failed

#### Configuration
- `default-platform-fee-basis-points`: 250 basis points (2.5%)
- `maximum-platform-fee-basis-points`: 1000 basis points (10%)
- `fee-denominator`: 10000 (for basis point calculations)
- `one-day-in-blocks`: 144 blocks
- `one-year-in-blocks`: 52560 blocks

### Data Structures

#### Maps

**campaign-registry**
Stores complete campaign information:
- `creator`: Principal who created the campaign
- `title`: Campaign title (max 100 characters)
- `description`: Campaign description (max 500 characters)
- `funding-goal`: Target amount in microSTX
- `deadline-block`: Block height deadline
- `funds-raised`: Current amount raised
- `funds-withdrawn`: Whether creator has claimed funds
- `is-active`: Campaign active status
- `creation-block`: Block height when created

**contribution-ledger**
Tracks individual contributions per campaign and contributor.

**campaigns-by-contributor**
Lists all campaigns a user has contributed to (max 100).

**contributors-by-campaign**
Lists all contributors for a campaign (max 500).

**lifetime-contributions-by-user**
Tracks total lifetime contributions per user.

### Data Variables

- `next-campaign-id`: Counter for campaign IDs
- `platform-fee-basis-points`: Current platform fee rate
- `minimum-duration-blocks`: Minimum campaign duration
- `maximum-duration-blocks`: Maximum campaign duration

## Core Functions

### Read-Only Functions

#### get-campaign-details
```clarity
(get-campaign-details (campaign-id uint))
```
Returns complete campaign information for a given campaign ID.

#### get-contributor-amount
```clarity
(get-contributor-amount (campaign-id uint) (contributor principal))
```
Returns the contribution amount for a specific contributor to a campaign.

#### get-user-lifetime-contributions
```clarity
(get-user-lifetime-contributions (user principal))
```
Returns total lifetime contributions for a user across all campaigns.

#### get-campaigns-contributed-by-user
```clarity
(get-campaigns-contributed-by-user (user principal))
```
Returns list of campaign IDs a user has contributed to.

#### get-contributors-for-campaign
```clarity
(get-contributors-for-campaign (campaign-id uint))
```
Returns list of all contributors for a specific campaign.

#### check-if-goal-reached
```clarity
(check-if-goal-reached (campaign-id uint))
```
Returns whether a campaign has reached its funding goal.

#### check-if-deadline-passed
```clarity
(check-if-deadline-passed (campaign-id uint))
```
Returns whether a campaign's deadline has passed.

#### check-refund-eligibility
```clarity
(check-refund-eligibility (campaign-id uint))
```
Returns whether contributors are eligible for refunds (deadline passed and goal not met).

#### get-current-platform-fee-rate
```clarity
(get-current-platform-fee-rate)
```
Returns current platform fee rate in basis points.

#### compute-platform-fee
```clarity
(compute-platform-fee (total-amount uint))
```
Calculates platform fee for a given amount.

#### get-comprehensive-campaign-status
```clarity
(get-comprehensive-campaign-status (campaign-id uint))
```
Returns detailed status including active state, deadline status, goal achievement, success status, and refund availability.

### Public Functions

#### launch-campaign
```clarity
(launch-campaign 
    (campaign-title (string-ascii 100))
    (campaign-description (string-ascii 500))
    (funding-target uint)
    (duration-in-blocks uint))
```
Creates a new crowdfunding campaign.

**Requirements:**
- Funding target must be greater than 0
- Duration must be between minimum and maximum duration limits
- Title and description must not be empty

**Returns:** Campaign ID on success

#### fund-campaign
```clarity
(fund-campaign (campaign-id uint) (contribution-amount uint))
```
Contribute funds to an active campaign.

**Requirements:**
- Campaign must exist and be active
- Campaign deadline must not have passed
- Contribution amount must be greater than 0
- Contributor must have sufficient STX balance

**Effects:**
- Transfers STX to contract
- Updates contribution records
- Updates campaign raised amount
- Updates lifetime contribution tracking

#### claim-campaign-funds
```clarity
(claim-campaign-funds (campaign-id uint))
```
Allows campaign creator to withdraw funds after successful campaign.

**Requirements:**
- Caller must be campaign creator
- Funds must not have been withdrawn already
- Campaign deadline must have passed
- Funding goal must have been reached
- Campaign must have contributions

**Effects:**
- Marks funds as withdrawn
- Deactivates campaign
- Transfers funds minus platform fee to creator
- Transfers platform fee to contract owner

#### claim-refund
```clarity
(claim-refund (campaign-id uint))
```
Allows contributors to claim refunds from failed campaigns.

**Requirements:**
- Contributor must have made contributions
- Campaign deadline must have passed
- Funding goal must not have been reached

**Effects:**
- Removes contribution record
- Updates lifetime contribution tracking
- Returns contributed STX to contributor

#### terminate-campaign
```clarity
(terminate-campaign (campaign-id uint))
```
Allows campaign creator to terminate a campaign with no contributions.

**Requirements:**
- Caller must be campaign creator
- Campaign must have no contributions
- Campaign must be active

#### update-platform-fee-rate
```clarity
(update-platform-fee-rate (new-fee-basis-points uint))
```
Updates the platform fee rate (owner only).

**Requirements:**
- Caller must be contract owner
- New fee must not exceed maximum platform fee

#### update-minimum-duration
```clarity
(update-minimum-duration (new-minimum-blocks uint))
```
Updates minimum campaign duration (owner only).

#### update-maximum-duration
```clarity
(update-maximum-duration (new-maximum-blocks uint))
```
Updates maximum campaign duration (owner only).

**Requirements:**
- New maximum must be greater than current minimum

#### emergency-deactivate-campaign
```clarity
(emergency-deactivate-campaign (campaign-id uint))
```
Emergency deactivation of a campaign (owner only).