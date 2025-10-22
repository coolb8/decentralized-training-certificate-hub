# Decentralized Training Certificate Hub

A blockchain-based system built on Stacks for issuing, verifying, and tracking aviation and technical training certificates as non-transferable NFTs.

## Overview

This system enables aviation schools, technical training organizations, and regulators to issue tamper-proof certificates that can be instantly verified through on-chain lookups or QR code scanning. Certificates are minted as non-transferable NFTs (Soulbound Tokens), providing an immutable, publicly verifiable history of training credentials.

## Key Features

- **Tamper-Proof Certificates**: All certificates are stored on-chain with cryptographic hashes ensuring authenticity
- **Instant Verification**: Verify certificate validity in seconds via QR code or on-chain lookup
- **Non-Transferable**: Certificates are bound to the holder's address and cannot be transferred
- **Lifecycle Management**: Support for expiry, renewal, and revocation workflows
- **Compliance Ready**: Built-in indexing and reporting for regulatory requirements
- **Decentralized Governance**: DAO-controlled issuer allowlist and policy management

## Problem Statement

Traditional training certificates suffer from:
- Manual verification processes taking days or weeks
- Susceptibility to fraud and tampering
- Lack of real-time status updates (expired/revoked credentials)
- Fragmented records across multiple institutions
- No standardized verification protocol

## Solution

A Stacks-based smart contract system that:
1. Issues certificates as non-transferable NFTs with metadata hashes
2. Provides instant public verification without revealing sensitive data
3. Maintains complete, immutable credential history
4. Enables regulatory oversight and compliance reporting
5. Supports lifecycle operations (issue, renew, revoke, expire)

## Architecture

### Smart Contracts

#### 1. certification-issuer.clar
Handles certificate issuance and lifecycle management:
- Mints non-transferable certificate NFTs with metadata (holder, issuer, course ID, grade, issue/expiry dates)
- Admin/DAO-gated issuer allowlist
- Revocation and expiry controls
- Renewal and re-issue flows with version tracking
- Event emission for all certificate state changes

#### 2. verifier.clar
Provides public verification endpoints:
- Instant validation of certificate authenticity and status
- Returns certificate metadata hash and validation details
- Status checks: valid, expired, revoked, superseded
- Signature verification for issuer-signed certificates
- Read-only, publicly accessible functions

#### 3. registry-index.clar
Maintains searchable indexes for queries and reporting:
- Index by holder address, issuing organization, course ID, and status
- Pagination support for large datasets
- Export helpers for compliance reporting
- Date range filtering
- Multi-dimensional lookups

#### 4. governance-dao.clar
Controls system policies and access:
- Issuer allowlist management (add/remove authorized issuers)
- Auditor and regulator access permissions
- Policy proposals and voting (expiry rules, revocation conditions)
- Schema version management
- Optional slashing/penalties for policy violations

## Data Model

### On-Chain (Immutable)
- **tokenId**: Unique certificate identifier
- **holder**: Principal address of certificate holder
- **issuer**: Principal address of issuing organization
- **courseId**: Course/training program identifier
- **issueDate**: Timestamp of certificate issuance
- **expiryDate**: Optional expiration timestamp
- **status**: valid | expired | revoked | superseded
- **metadataHash**: SHA-256 hash of off-chain metadata
- **metadataCID**: IPFS content identifier for metadata
- **prevTokenId**: Reference to previous certificate version (renewals)

### Off-Chain (IPFS/Filecoin)
- Full name, academy details
- Cohort and course information
- Detailed syllabus reference
- Grade/scores
- QR code artwork
- Optional signature PDF
- Extended holder information

*Note: Off-chain metadata is hashed, and only the hash is stored on-chain for verification*

## User Roles

- **Issuer**: Accredited organizations authorized to mint certificates (schools, training centers)
- **Holder**: Students/trainees receiving certificates in their wallets
- **Auditor/Regulator**: Read-only access for compliance verification
- **DAO Members**: Governance participants managing policies and issuer allowlist

## Workflows

### Certificate Issuance
1. Issuer prepares certificate metadata JSON
2. Compute SHA-256 hash of metadata
3. Pin metadata to IPFS and obtain CID
4. Call `mint` function with holder address, course details, dates, and hash/CID
5. Certificate NFT minted to holder's address
6. Event logged and registry updated

### Certificate Verification (QR Code)
1. User scans QR code on certificate
2. QR resolves to gateway URL with certificate ID
3. Gateway queries on-chain verifier contract
4. Returns status (valid/expired/revoked/superseded) with issuer details
5. Optionally fetches and displays metadata from IPFS
6. Validates issuer signature if present

### Certificate Revocation
1. Issuer (or DAO) calls revoke function with certificate ID and reason code
2. Status updated to "revoked" on-chain
3. Event emitted for tracking
4. Registry index updated
5. Future verification requests show revoked status

### Certificate Renewal
1. Issuer calls renewal function referencing previous certificate ID
2. New certificate minted with updated information
3. Previous certificate marked as "superseded"
4. New certificate links to previous version for history tracking
5. Verification returns latest valid certificate

## Security & Privacy

- **On-Chain Privacy**: Only hashes and non-sensitive identifiers stored on-chain
- **Off-Chain PII**: Personal information stored on IPFS with optional access controls
- **Integrity**: Append-only history; revocations never delete prior records
- **Issuer Keys**: Rotatable via DAO governance
- **Signature Verification**: Optional cryptographic signing of metadata

## Verification API

Public verification endpoint provides:
- Certificate exists: yes/no
- Current status: valid | expired | revoked | superseded
- Issuer information and principal
- Holder principal (without PII)
- Issue and expiry dates
- Metadata hash for integrity checking
- Link to latest version (for superseded certificates)

## Integration Points

- **Academy SIS/LMS**: Webhook triggers on course completion → automated minting
- **Regulatory Dashboards**: Read-only interfaces for auditors and compliance teams
- **Wallet Applications**: Display non-transferable certificates with verification links
- **Public Gateway**: Rate-limited API for QR code verifications with IPFS caching

## Expected Outcomes

- **Reduced Verification Time**: From days → seconds
- **Fraud Prevention**: Cryptographically secured, tamper-proof credentials
- **Regulatory Compliance**: Live ledger of all credentials with audit trails
- **Enhanced Mobility**: Portable, universally verifiable credentials across borders
- **Transparency**: Public verification without compromising privacy

## Technology Stack

- **Blockchain**: Stacks (Bitcoin-anchored smart contracts)
- **Smart Contract Language**: Clarity
- **Storage**: IPFS/Filecoin for off-chain metadata
- **Verification**: Public gateway + direct on-chain reads
- **Governance**: DAO with on-chain voting

## Development

### Prerequisites
- Clarinet CLI
- Node.js and npm
- Git

### Setup
```bash
git clone <repository-url>
cd decentralized-training-certificate-hub
npm install
```

### Testing
```bash
clarinet check
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## Future Enhancements

- **Selective Disclosure**: Zero-knowledge proofs for qualification verification without revealing full details
- **Cross-Border Recognition**: Multi-issuer endorsements for international accreditation
- **Skill Pathways**: Composable badges forming higher-level certifications
- **Automated Expiry Notifications**: Off-chain service for renewal reminders

## License

MIT

## Contact

For questions or support, please open an issue in this repository.
