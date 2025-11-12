## Overview

This PR introduces two comprehensive Clarity smart contracts that help freelancers track and analyze their invoice procrastination patterns on the Stacks blockchain.

## Changes Made

### New Contracts

#### 1. template-perfection-paralysis.clar (270 lines)

A smart contract that measures time spent on invoice design versus actually sending it.

**Key Features:**
- Invoice creation and tracking system
- Design session monitoring with reasons
- Efficiency score calculation based on time spent
- Procrastination level determination (critical, severe, moderate, mild, minimal)
- Freelancer statistics aggregation
- Read-only functions for data retrieval

**Public Functions:**
- `create-invoice` - Initialize invoice tracking
- `add-design-session` - Record time spent designing
- `mark-invoice-sent` - Finalize and calculate metrics
- `set-efficiency-threshold` - Configure efficiency standards (owner only)

#### 2. awkwardness-avoidance-cost-estimator.clar (364 lines)

A smart contract that calculates money lost due to delayed invoicing caused by social awkwardness.

**Key Features:**
- Delayed invoice registration and tracking
- Opportunity cost calculation (0.5% daily default rate)
- Awkwardness level assessment based on delay duration
- Client-specific pattern tracking
- Compound loss calculations
- Freelancer avoidance statistics

**Public Functions:**
- `register-delayed-invoice` - Track overdue invoices
- `add-delay-reason` - Document excuses for delays
- `record-follow-up` - Log when follow-up was sent
- `mark-invoice-paid` - Calculate final financial impact
- `set-global-cost-rate` - Adjust cost calculation rate (owner only)

## Technical Details

- **Language:** Clarity
- **Total Lines:** 634 lines of clean, validated code
- **Contract Standards:** No cross-contract calls or trait usage
- **Data Structures:** Maps for invoices, statistics, sessions, and patterns
- **Error Handling:** Comprehensive error constants and assertions
- **Validation:** All contracts pass `clarinet check` with only non-critical warnings

## Testing

Both contracts have been syntax-validated using Clarinet and include:
- Unit test scaffolds (TypeScript)
- Configuration updates in Clarinet.toml

## Use Cases

1. **Self-Accountability:** Track personal invoicing behavior
2. **Financial Analysis:** Quantify cost of procrastination
3. **Pattern Recognition:** Identify recurring behavioral patterns
4. **Client Analytics:** Understand client-specific delays

## Documentation

- Comprehensive README.md on main branch
- Inline code comments throughout contracts
- Clear function descriptions and parameter documentation

## Configuration Files

- Updated `Clarinet.toml` with contract definitions
- TypeScript test files generated
- Project structure follows Clarinet best practices
