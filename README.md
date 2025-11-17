
YardNet is a Clarity smart contract that registers vessels and certifies shipyard activities for new builds and refurbishments. It focuses on core functionality with simple, auditable state and no cross-contract calls or traits.

## Core Concepts
- Ship: A uniquely identified vessel with immutable build details and mutable ownership.
- Shipyard: A permissioned principal allowed to certify new builds and record refurbishments.
- Certification: On-chain attestations from approved shipyards for build completion and refurbishment events.

## Features
- Register new vessels with auto-incrementing IDs.
- Transfer vessel ownership.
- Admin-managed allowlist of shipyards.
- Certify builds and add refurbishment records (with descriptions and timestamps).
- Query ships, counts, and history.

## Roles
- Contract owner (deployer): Manages shipyard allowlist and can transfer contract ownership.
- Ship owner: Can transfer ownership.
- Approved shipyard: Can certify builds and refurbishments.

## Safety and Simplicity
- No cross-contract calls or traits.
- Clear error codes and precondition checks.
- Uses only core Clarity data types and patterns.

## Development
- Initialize: `clarinet new yardnet`
- New contract: `clarinet contract new yardnet`
- Lint/check: `clarinet check`

## File Structure
- `contracts/yardnet.clar` — main smart contract
- `Clarinet.toml` — project configuration
- `package.json` — project scripts
- `docs/` — PR templates and docs

## License
MIT
