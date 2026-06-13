 BailChain 

An On-Chain Bail Registry and Constitutional Rights Tracker for Nigeria

Built on Ethereum (Sepolia Testnet) using Solidity, Foundry, and Next.js.

🔗 Live App: https://bailchain-frontend.vercel.app
🔗 Smart Contract (Etherscan): https://sepolia.etherscan.io/address/0xbf0fc1a1ba06c8739c5d763c2bd948ab5d461e1b
🔗 Contract Address: `0xbF0fc1a1Ba06C8739c5D763C2bd948aB5d461E1B`

---

 The Problem

Nigeria's pre-trial detention system is in crisis.

- As of January 2024, Nigeria's prisons held 77,350 inmates, of whom 54,092 - about 70% - were awaiting trial and had never been convicted of any crime. Some have been held for over 15 years.
- Corruption in the justice sector is severe: bribery of judges and magistrates is among the most common forms of corruption reported in Nigeria.
- Bail funds deposited by families frequently disappear due to lack of transparent escrow systems.
- Arrest records are kept on paper, can be lost, altered, or never recorded at all - leaving detainees with no proof of when they were arrested or what rights have already been violated.

The Nigerian Constitution (1999, as amended) and the Administration of Criminal Justice Act (ACJA) 2015 already guarantee strong protections against indefinite detention. The problem is not the law - it is enforcement.

---

 The Solution

BailChain is a smart contract system that encodes these legal protections directly into self-enforcing code, deployed on a public blockchain.

- Arrests are logged immutably - once recorded, an arrest timestamp can never be altered, backdated, or deleted by anyone, including police, courts, or the contract admin.
- Bail funds are held in escrow by the smart contract itself - no officer, clerk, or judge ever has custody of the money. Funds are released automatically and only under conditions defined in the contract.
- Constitutional violations are detected automatically and permanently recorded. Any person - a lawyer, journalist, NGO worker, or family member - can call a public function to check whether a detainee's rights have been violated, with zero gatekeeping and zero cost beyond network gas.

 Legal Provisions Encoded

Every time limit and rule in the smart contract is taken directly from the Constitution of the Federal Republic of Nigeria (1999, as amended) and the Administration of Criminal Justice Act (ACJA) 2015.

| Provision | Rule | Enforced In Contract |
|---|---|---|
| Constitution S.35(3) | Arrested person must be informed in writing of the grounds for arrest within 24 hours | `CONST_S35_3_INFORM` |
| Constitution S.35(5)(a) | Where a court is within 40km (urban), suspect must be brought before a court within 1 day | `CONST_S35_5A_URBAN` |
| Constitution S.35(5)(b)| Where no court is within 40km (rural), suspect must be brought before a court within 2 days | `CONST_S35_5B_RURAL` |
| Constitution S.35(4)(a)| Person in custody or denied bail must be tried within 2 months of arrest or released | `CONST_S35_4A_CUSTODY_TRIAL` (60 days) |
| Constitution S.35(4)(b) | Person released on bail must be tried within 3 months of arrest or released | `CONST_S35_4B_BAIL_TRIAL` (90 days) |
| ACJA S.14 and S.15(2) | Arrested suspect taken immediately to police station; arrest record completed within 48 hours | `confirmArrestRecorded()` |
| ACJA S.30(1)| Suspect released on bail or brought before a court within 24 hours of arrest (non-capital offences) | Combined with S.35(5) checks |
| ACJA S.161| Capital offences - bail only by a High Court Judge in exceptional circumstances; extraordinary delay over 1 year is itself an exceptional circumstance | `OffenceCategory.Capital`, `ACJA_S161_CAPITAL_DELAY` |
| ACJA S.162 | Offences carrying more than 3 years imprisonment - bail discretionary | `OffenceCategory.OverThreeYears` |
| ACJA S.163 | All other offences - bail as of right | `OffenceCategory.UnderThreeYears` |
| ACJA S.165(3) | Money or security deposited as bail shall be returned at the conclusion of trial | `releaseDefendant()` auto-refunds bail to depositor |
| ACJA S.184 | Bail may be forfeited on failure to appear | `forfeitBail()` |
| ACJA S.294-296 | Court may remand a suspect; each remand order limited to 14 days, maximum of 3 orders (42 days total) before mandatory discharge | `remandSuspect()`, `ACJA_S296_MAX_TOTAL_REMAND` |

System Architecture

Smart Contract (BailChain.sol)

Written in Solidity ^0.8.35, using OpenZeppelin's AccessControl for role management and ReentrancyGuard for safe ETH handling. Deployed and verified on Sepolia testnet.

Roles

- DEFAULT_ADMIN_ROLE - registers officers and courts
- OFFICER_ROLE - logs arrests, confirms records, files charges
- COURT_ROLE - grants/denies bail, remands, releases, schedules hearings
- Public (no role) - deposits bail, checks for constitutional violations, reads all case data

Frontend (Next.js + wagmi + viem)

Three pages, all reading and writing directly to the deployed contract:

- Officer Dashboard (/officer) - log arrests, confirm records, file charges
- Court Dashboard (/court) - grant/deny bail, remand, schedule hearings, release/forfeit
- Public Tracker (/tracker) - search any case, view live detention duration, see real-time countdowns to each constitutional deadline, view violation flags with exact legal citations, and deposit bail (no wallet required to search; wallet required to deposit)

Testing

The contract has 39 passing tests written in Solidity using Foundry, covering:

- Role-based access control (officers cannot grant bail, random wallets cannot log arrests)
- Immutable arrest timestamps
- All 7 constitutional violation checks, using vm.warp() to simulate the passage of hours, days, and months
- Full bail lifecycle: grant, deposit, auto-refund on release
- Bail denial and forfeiture
- Remand limits (3 orders maximum, 42 days total)
- Edge cases: closed cases cannot be modified, double deposits rejected, deactivated officers blocked


forge test -vv

Running Locally
Smart contract:
cd bailchain
forge install
forge build
forge test -vv

Frontend:
cd bailchain-frontend
npm install
npm run dev


Visit http://localhost:3000. Requires MetaMask connected to Sepolia testnet with test ETH (available from https://sepoliafaucet.com).

Why This Matters

BailChain does not claim to fix Nigeria's justice system by itself - no software can force a corrupt officer to log an arrest. But it demonstrates something important: once an arrest is logged, every subsequent step becomes transparent, time-stamped, and tamper-proof. Bail money cannot be stolen. Violations cannot be hidden. And for the first time, a family member with nothing but a smartphone can check, in real time, whether their relative's constitutional rights are being honoured - and have a permanent, court-admissible record if they are not.

 Author's Note

This project was built as a capstone for Techcrush blockchain development course by Aderinola Temitope, a Law student of the University of Ibadan, combining legal research directly from the 1999 Constitution and the Administration of Criminal Justice Act 2015 with smart contract development in Solidity. Every constant in the contract traces back to a specific section of these two documents.
