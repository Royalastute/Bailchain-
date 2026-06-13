// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

// ─────────────────────────────────────────────────────────────────────────────
// BAILCHAIN - On-Chain Bail Registry & Detention Tracker for Nigeria
//
// Legal Basis:
//   • Constitution of the Federal Republic of Nigeria, 1999 (as amended)
//     - Section 35(3): Right to be informed of arrest within 24 hours
//     - Section 35(4)(a): Trial within 2 months for persons in custody
//     - Section 35(4)(b): Trial within 3 months for persons on bail
//     - Section 35(5)(a): Brought before court within 1 day (urban, court within 40km)
//     - Section 35(5)(b): Brought before court within 2 days (rural, no court within 40km)
//   • Administration of Criminal Justice Act (ACJA) 2015
//     - Section 14: Suspect taken immediately to police station
//     - Section 15(2): Arrest record completed within 48 hours
//     - Section 30(1): Released on bail or brought before court within 24 hours
//     - Section 32(1): Court notifiable if not bailed after 24 hours
//     - Section 161: Capital offences - bail only by High Court Judge
//     - Section 162: Offence > 3 years - bail discretionary
//     - Section 163: Other offences - bail as of right
//     - Section 296(1): First remand order - max 14 days
//     - Section 296(2): Extension of remand - max 14 days
//     - Section 296(5): Final extension - max 14 days, then mandatory release
// ─────────────────────────────────────────────────────────────────────────────

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract BailChain is AccessControl, ReentrancyGuard {

    // ─────────────────────────────────────────────────────────
    // ROLES
    // ─────────────────────────────────────────────────────────

    bytes32 public constant OFFICER_ROLE = keccak256("OFFICER_ROLE");
    // Nigerian Police Force officers and authorised agency officials.
    // ACJA S.14-15: They make arrests and must record them immediately.
    // Powers: logArrest, fileCharges, updateCaseStatus

    bytes32 public constant COURT_ROLE = keccak256("COURT_ROLE");
    // Magistrates and Judges of competent jurisdiction.
    // Constitution S.35(4); ACJA S.158-188: They grant/deny bail.
    // Powers: grantBail, remandSuspect, releaseDefendant,
    //         scheduleHearing, forfeitBail

    // ─────────────────────────────────────────────────────────
    // CONSTITUTIONAL & STATUTORY TIME LIMITS
    // Every constant below cites the exact legal provision.
    // ─────────────────────────────────────────────────────────

    // ACJA S.30(1): Police must release on bail OR bring before court
    // within 24 hours of arrest for non-capital offences.
    uint256 public constant ACJA_S30_BAIL_OR_COURT = 24 hours;

    // ACJA S.32(1): If not released on bail after 24 hours,
    // court may be notified. This is the threshold for a
    // "custody without bail" violation flag.
    uint256 public constant ACJA_S32_COURT_NOTIFY = 24 hours;

    // Constitution S.35(5)(a): Where a court of competent jurisdiction
    // is within a radius of 40km - suspect must be brought to court
    // within 1 day. Applies to all urban areas: Lagos, Abuja,
    // Port Harcourt, Kano, Ibadan, Enugu, etc.
    uint256 public constant CONST_S35_5A_URBAN = 1 days;

    // Constitution S.35(5)(b): Where no court within 40km (rural areas)
    // - suspect must be brought to court within 2 days.
    uint256 public constant CONST_S35_5B_RURAL = 2 days;

    // Constitution S.35(3): Every arrested person must be informed in
    // WRITING within 24 hours of the facts and grounds of their arrest.
    uint256 public constant CONST_S35_3_INFORM = 24 hours;

    // ACJA S.296(1): First remand order by court - maximum 14 days.
    // After 14 days, must return case to court or release.
    uint256 public constant ACJA_S296_FIRST_REMAND = 14 days;

    // ACJA S.296(2): Court may extend remand once for another 14 days
    // if good cause is shown in writing.
    uint256 public constant ACJA_S296_EXTENDED_REMAND = 14 days;

    // ACJA S.296(5): Final possible extension - another 14 days.
    // After this, court SHALL discharge and release unconditionally.
    // Total maximum remand without trial = 42 days (3 x 14 days).
    uint256 public constant ACJA_S296_FINAL_REMAND = 14 days;
    uint256 public constant ACJA_S296_MAX_TOTAL_REMAND = 42 days;

    // Constitution S.35(4)(a): Person in custody or denied bail -
    // must be tried within 2 months of arrest date or released.
    uint256 public constant CONST_S35_4A_CUSTODY_TRIAL = 60 days;

    // Constitution S.35(4)(b): Person released on bail -
    // must be tried within 3 months of arrest date or released.
    uint256 public constant CONST_S35_4B_BAIL_TRIAL = 90 days;

    // ACJA S.161: Capital offence (death penalty) - extraordinary delay
    // exceeding 1 year is "exceptional circumstance" allowing bail
    // even for capital offences. S.161(2)(b).
    uint256 public constant ACJA_S161_CAPITAL_DELAY = 365 days;

    // ─────────────────────────────────────────────────────────
    // ENUMS
    // ─────────────────────────────────────────────────────────

    // The progression of a criminal case through the Nigerian justice system
    enum CaseStatus {
        Arrested,               // 0 - Taken into custody, not yet processed
        InformationRecorded,    // 1 - ACJA S.15: Arrest recorded at station
        ChargesInformed,        // 2 - Constitution S.35(3): Informed in writing within 24hrs
        Charged,                // 3 - Formal charges filed before court
        BailGranted,            // 4 - Court grants bail (ACJA S.158-163)
        BailPaid,               // 5 - Bail/recognizance executed (ACJA S.171)
        Remanded,               // 6 - Court remands in custody (ACJA S.294-296)
        Released,               // 7 - Released from custody
        Discharged,             // 8 - Case dismissed / acquitted
        ConstitutionalViolation // 9 - Detention exceeds legal limits
    }

    // Bail category based on alleged offence - determines which
    // bail provisions apply under ACJA
    enum OffenceCategory {
        Unknown,         // 0 - Not yet determined
        Capital,         // 1 - ACJA S.161: Punishable by death - bail by High Court Judge only
        OverThreeYears,  // 2 - ACJA S.162: > 3 years - bail discretionary
        UnderThreeYears  // 3 - ACJA S.163: ≤ 3 years - bail as of right
    }

    // Whether the arrest is in an urban or rural area -
    // determines which "reasonable time" applies under S.35(5)
    enum LocationType {
        Urban, // Court within 40km - S.35(5)(a): 1 day limit
        Rural  // No court within 40km - S.35(5)(b): 2 day limit
    }

    enum BailStatus {
        NotApplicable, // 0 - Bail not yet considered
        Denied,        // 1 - Court denied bail (ACJA S.161/162)
        Granted,       // 2 - Bail granted, awaiting payment
        Executed,      // 3 - Recognizance executed, funds in escrow
        Discharged,    // 4 - Bail discharged, funds returned (ACJA S.165(3))
        Forfeited      // 5 - Defendant absconded, bail forfeited
    }

    // ─────────────────────────────────────────────────────────
    // STRUCTS
    // ─────────────────────────────────────────────────────────

    struct DetaineeRecord {

        // ── Identification ──────────────────────────────────
        uint256        caseId;
        string         defendantName;
        address        defendantWallet;
        string         allegations;       // Initial allegations at arrest
        string         formalCharges;     // Formal charges as filed in court
        OffenceCategory offenceCategory;
        LocationType   location;          // Urban or rural - determines S.35(5) limit

        // ── Custody Chain ───────────────────────────────────
        address        arrestingOfficer;
        string         policeStation;
        uint256        arrestTimestamp;   // ACJA S.14: Time taken to station
        uint256        recordingTimestamp;// ACJA S.15(2): Must be within 48hrs of arrest
        uint256        informedTimestamp; // Constitution S.35(3): Informed in writing within 24hrs
        uint256        chargeTimestamp;   // When formally charged before court
        uint256        releaseTimestamp;  // When released

        // ── Remand Tracking (ACJA S.296) ────────────────────
        uint256        firstRemandDate;   // Date of first remand order (S.296(1))
        uint256        remandExtension1;  // Date of first extension (S.296(2))
        uint256        remandExtension2;  // Date of final extension (S.296(5))
        uint8          remandCount;       // How many times remanded (max meaningful = 3)

        // ── Bail Details ─────────────────────────────────────
        BailStatus     bailStatus;
        uint256        bailAmount;        // In wei
        address        bailDepositor;     // Surety who deposited funds
        string         bailDenialReason;  // If court denies bail, reason recorded

        // ── Case Status ──────────────────────────────────────
        CaseStatus     status;
        string         courtName;
        uint256        nextHearingDate;

        // ── Violation Tracking ───────────────────────────────
        bool           constitutionalViolation;
        string         violationDetails;
        string         violationLegalRef;  // e.g. "Constitution S.35(4)(a)"
        uint256        violationFlaggedAt;
    }

    struct Officer {
        string  name;
        string  badgeNumber;
        string  station;
        bool    isActive;
        uint256 registeredAt;
    }

    // ─────────────────────────────────────────────────────────
    // STATE VARIABLES
    // ─────────────────────────────────────────────────────────

    uint256 private _caseCounter;

    mapping(uint256 => DetaineeRecord) public cases;
    mapping(address => uint256[]) public defendantCases;
    mapping(address => Officer) public officers;
    mapping(address => bool) public registeredOfficers;

    uint256[] public allCaseIds;
    uint256 public totalViolations;
    uint256 public totalBailEscrowed;

    // ─────────────────────────────────────────────────────────
    // EVENTS
    // ─────────────────────────────────────────────────────────

    event ArrestLogged(
        uint256 indexed caseId,
        address indexed defendant,
        string  name,
        address indexed officer,
        LocationType location,
        uint256 timestamp
    );

    event ArrestRecorded(
        uint256 indexed caseId,
        uint256 timestamp
    );

    // Constitution S.35(3) - defendant informed in writing within 24hrs
    event DefendantInformed(
        uint256 indexed caseId,
        uint256 timestamp
    );

    event ChargesFiled(
        uint256 indexed caseId,
        string  charges,
        OffenceCategory category,
        address filedBy,
        uint256 timestamp
    );

    event BailGranted(
        uint256 indexed caseId,
        uint256 amount,
        OffenceCategory category,
        address grantedBy,
        uint256 timestamp
    );

    event BailDenied(
        uint256 indexed caseId,
        string  reason,
        address deniedBy,
        uint256 timestamp
    );

    event BailExecuted(
        uint256 indexed caseId,
        address depositor,
        uint256 amount,
        uint256 timestamp
    );

    // ACJA S.294 - court remands suspect in custody
    event SuspectRemanded(
        uint256 indexed caseId,
        uint8   remandNumber,   // 1, 2, or 3
        uint256 remandExpiry,
        address remandedBy,
        uint256 timestamp
    );

    event DefendantReleased(
        uint256 indexed caseId,
        string  reason,
        uint256 timestamp
    );

    event BailRefunded(
        uint256 indexed caseId,
        address recipient,
        uint256 amount
    );

    event BailForfeited(
        uint256 indexed caseId,
        uint256 amount,
        string  reason
    );

    event ConstitutionalViolationFlagged(
        uint256 indexed caseId,
        string  violationType,
        string  legalReference,
        uint256 detentionDuration,
        uint256 timestamp
    );

    event OfficerRegistered(
        address indexed wallet,
        string  name,
        string  badgeNumber,
        uint256 timestamp
    );

    event HearingScheduled(
        uint256 indexed caseId,
        string  courtName,
        uint256 hearingDate
    );

    // ─────────────────────────────────────────────────────────
    // CONSTRUCTOR
    // ─────────────────────────────────────────────────────────

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(COURT_ROLE, msg.sender);
    }

    // ─────────────────────────────────────────────────────────
    // MODIFIERS
    // ─────────────────────────────────────────────────────────

    modifier onlyActiveOfficer() {
        require(hasRole(OFFICER_ROLE, msg.sender), "BailChain: Not a registered officer");
        require(officers[msg.sender].isActive, "BailChain: Officer is deactivated");
        _;
    }

    modifier caseExists(uint256 caseId) {
        require(caseId > 0 && caseId <= _caseCounter, "BailChain: Case does not exist");
        _;
    }

    modifier caseOpen(uint256 caseId) {
        CaseStatus s = cases[caseId].status;
        require(
            s != CaseStatus.Released &&
            s != CaseStatus.Discharged,
            "BailChain: Case is already closed"
        );
        _;
    }

    // ─────────────────────────────────────────────────────────
    // ADMIN FUNCTIONS
    // ─────────────────────────────────────────────────────────

    function registerOfficer(
        address wallet,
        string memory name,
        string memory badgeNumber,
        string memory station
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(wallet != address(0), "BailChain: Invalid address");
        require(!registeredOfficers[wallet], "BailChain: Already registered");

        _grantRole(OFFICER_ROLE, wallet);
        officers[wallet] = Officer({
            name: name,
            badgeNumber: badgeNumber,
            station: station,
            isActive: true,
            registeredAt: block.timestamp
        });
        registeredOfficers[wallet] = true;

        emit OfficerRegistered(wallet, name, badgeNumber, block.timestamp);
    }

    function deactivateOfficer(address wallet) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(registeredOfficers[wallet], "BailChain: Not registered");
        officers[wallet].isActive = false;
        _revokeRole(OFFICER_ROLE, wallet);
    }

    function registerCourt(address wallet) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(COURT_ROLE, wallet);
    }

    // ─────────────────────────────────────────────────────────
    // OFFICER FUNCTIONS
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Log a new arrest on-chain.
     * @dev ACJA S.14: Suspect must be taken immediately to police station.
     *      ACJA S.15: Arrest record created. Timer starts NOW.
     *      Constitution S.35(5): "Reasonable time" clock begins.
     *
     * @param location Urban = court within 40km (1 day limit per S.35(5)(a))
     *                 Rural = no court within 40km (2 day limit per S.35(5)(b))
     */
    function logArrest(
        string memory defendantName,
        address defendantWallet,
        string memory allegations,
        string memory policeStation,
        OffenceCategory offenceCategory,
        LocationType location
    ) external onlyActiveOfficer returns (uint256) {

        _caseCounter++;
        uint256 newCaseId = _caseCounter;

        DetaineeRecord memory rec;
        rec.caseId            = newCaseId;
        rec.defendantName     = defendantName;
        rec.defendantWallet   = defendantWallet;
        rec.allegations       = allegations;
        rec.offenceCategory   = offenceCategory;
        rec.location          = location;
        rec.arrestingOfficer  = msg.sender;
        rec.policeStation     = policeStation;
        rec.arrestTimestamp   = block.timestamp;
        rec.status            = CaseStatus.Arrested;
        rec.bailStatus        = BailStatus.NotApplicable;

        cases[newCaseId] = rec;
        defendantCases[defendantWallet].push(newCaseId);
        allCaseIds.push(newCaseId);

        emit ArrestLogged(
            newCaseId, defendantWallet, defendantName,
            msg.sender, location, block.timestamp
        );

        return newCaseId;
    }

    /**
     * @notice Confirm that arrest record has been formally recorded.
     * @dev ACJA S.15(2): Recording must be completed within 48 hours of arrest.
     *      This is NOT the same as filing charges - it is the administrative
     *      recording of the suspect's details at the station.
     */
    function confirmArrestRecorded(uint256 caseId)
        external
        onlyActiveOfficer
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];
        require(rec.recordingTimestamp == 0, "BailChain: Already recorded");

        // Check ACJA S.15(2) - recording must be within 48 hours
        uint256 elapsed = block.timestamp - rec.arrestTimestamp;
        require(
            elapsed <= 48 hours,
            "BailChain: ACJA S.15(2) violated - recording exceeds 48 hours from arrest"
        );

        rec.recordingTimestamp = block.timestamp;
        rec.status = CaseStatus.InformationRecorded;

        emit ArrestRecorded(caseId, block.timestamp);
    }

    /**
     * @notice Record that defendant has been informed in writing of charges.
     * @dev Constitution S.35(3): Every arrested person shall be informed
     *      IN WRITING within 24 hours of the facts and grounds of arrest,
     *      in a language they understand.
     */
    function recordDefendantInformed(uint256 caseId)
        external
        onlyActiveOfficer
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];
        require(rec.informedTimestamp == 0, "BailChain: Already informed");

        rec.informedTimestamp = block.timestamp;
        rec.status = CaseStatus.ChargesInformed;

        emit DefendantInformed(caseId, block.timestamp);
        _checkDetentionViolation(caseId);
    }

    /**
     * @notice File formal charges before a court of competent jurisdiction.
     * @dev Callable by officer or court. Records the formal charge timestamp.
     *      Under ACJA S.30(1): Non-capital suspects should be brought before
     *      court or released within 24 hours. This function records
     *      WHEN charges were formally filed - the immutable timestamp is
     *      the evidence that cannot be forged or backdated.
     */
    function fileCharges(
        uint256 caseId,
        string memory formalCharges,
        OffenceCategory offenceCategory
    )
        external
        caseExists(caseId)
        caseOpen(caseId)
    {
        require(
            hasRole(OFFICER_ROLE, msg.sender) || hasRole(COURT_ROLE, msg.sender),
            "BailChain: Not authorized"
        );

        DetaineeRecord storage rec = cases[caseId];
        rec.formalCharges    = formalCharges;
        rec.offenceCategory  = offenceCategory;
        rec.chargeTimestamp  = block.timestamp;
        rec.status           = CaseStatus.Charged;

        emit ChargesFiled(caseId, formalCharges, offenceCategory, msg.sender, block.timestamp);
        _checkDetentionViolation(caseId);
    }

    // ─────────────────────────────────────────────────────────
    // COURT FUNCTIONS
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Grant bail to defendant.
     * @dev ACJA S.161: Capital offence - bail only by High Court Judge
     *      in exceptional circumstances.
     *      ACJA S.162: Offence > 3 years - discretionary with listed exceptions.
     *      ACJA S.163: Other offences - bail as of right.
     *      ACJA S.165(1): Conditions at discretion of court, not excessive.
     */
    function grantBail(
        uint256 caseId,
        uint256 bailAmountInWei
    )
        external
        onlyRole(COURT_ROLE)
        caseExists(caseId)
        caseOpen(caseId)
    {
        require(bailAmountInWei > 0, "BailChain: Bail amount must be greater than zero");

        DetaineeRecord storage rec = cases[caseId];
        rec.bailAmount  = bailAmountInWei;
        rec.bailStatus  = BailStatus.Granted;
        rec.status      = CaseStatus.BailGranted;

        emit BailGranted(
            caseId, bailAmountInWei,
            rec.offenceCategory, msg.sender, block.timestamp
        );
    }

    /**
     * @notice Record court's denial of bail with reason.
     * @dev ACJA S.161/162: Court may deny bail for capital offences
     *      or offences > 3 years under specified circumstances.
     *      Recording the reason on-chain creates an immutable record
     *      that can be reviewed on appeal.
     */
    function denyBail(uint256 caseId, string memory reason)
        external
        onlyRole(COURT_ROLE)
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];
        rec.bailStatus      = BailStatus.Denied;
        rec.bailDenialReason = reason;

        emit BailDenied(caseId, reason, msg.sender, block.timestamp);
    }

    /**
     * @notice Remand suspect in custody.
     * @dev ACJA S.294: Court may remand if probable cause established.
     *      ACJA S.296(1): First remand - max 14 days.
     *      ACJA S.296(2): Second remand - max another 14 days.
     *      ACJA S.296(5): Third/final remand - max another 14 days.
     *      After 3 remand orders (42 days total) without trial commencing,
     *      court SHALL discharge the suspect. S.296(6).
     */
    function remandSuspect(uint256 caseId)
        external
        onlyRole(COURT_ROLE)
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];

        require(
            rec.remandCount < 3,
            "BailChain: ACJA S.296(6) - Maximum 3 remand orders reached. Suspect must be discharged."
        );

        rec.remandCount++;
        uint256 expiry = block.timestamp + ACJA_S296_FIRST_REMAND;

        if (rec.remandCount == 1) {
            rec.firstRemandDate = block.timestamp;
            // ACJA S.296(1): First remand - 14 days
        } else if (rec.remandCount == 2) {
            rec.remandExtension1 = block.timestamp;
            // ACJA S.296(2): Extension - another 14 days, good cause required
        } else if (rec.remandCount == 3) {
            rec.remandExtension2 = block.timestamp;
            // ACJA S.296(5): Final extension - 14 days, then SHALL release
        }

        rec.status = CaseStatus.Remanded;

        emit SuspectRemanded(caseId, rec.remandCount, expiry, msg.sender, block.timestamp);
        _checkDetentionViolation(caseId);
    }

    /**
     * @notice Schedule a court hearing.
     */
    function scheduleHearing(
        uint256 caseId,
        string memory courtName,
        uint256 hearingTimestamp
    )
        external
        onlyRole(COURT_ROLE)
        caseExists(caseId)
        caseOpen(caseId)
    {
        require(hearingTimestamp > block.timestamp, "BailChain: Hearing must be in the future");

        DetaineeRecord storage rec = cases[caseId];
        rec.courtName       = courtName;
        rec.nextHearingDate = hearingTimestamp;

        emit HearingScheduled(caseId, courtName, hearingTimestamp);
    }

    /**
     * @notice Release defendant and automatically refund bail.
     * @dev ACJA S.165(3): Money/security deposited shall be returned
     *      at conclusion of trial or on application by surety.
     *      This contract does it automatically - no application needed.
     */
    function releaseDefendant(uint256 caseId, string memory reason)
        external
        nonReentrant
        onlyRole(COURT_ROLE)
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];

        rec.status           = CaseStatus.Released;
        rec.releaseTimestamp = block.timestamp;

        // Auto-refund bail to surety - ACJA S.165(3)
        if (rec.bailStatus == BailStatus.Executed) {
            address depositor  = rec.bailDepositor;
            uint256 amount     = rec.bailAmount;

            rec.bailStatus     = BailStatus.Discharged;
            totalBailEscrowed -= amount;

            // Checks-Effects-Interactions pattern - state updated BEFORE transfer
            (bool success, ) = payable(depositor).call{value: amount}("");
            require(success, "BailChain: Refund failed");

            emit BailRefunded(caseId, depositor, amount);
        }

        emit DefendantReleased(caseId, reason, block.timestamp);
    }

    /**
     * @notice Forfeit bail when defendant absconds.
     * @dev ACJA S.184: Arrest on failure to appear.
     *      Forfeited funds go to the court (msg.sender) representing
     *      the state.
     */
    function forfeitBail(uint256 caseId, string memory reason)
        external
        nonReentrant
        onlyRole(COURT_ROLE)
        caseExists(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];
        require(rec.bailStatus == BailStatus.Executed, "BailChain: No bail in escrow");

        uint256 amount     = rec.bailAmount;
        rec.bailStatus     = BailStatus.Forfeited;
        totalBailEscrowed -= amount;

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "BailChain: Forfeiture transfer failed");

        emit BailForfeited(caseId, amount, reason);
    }

    // ─────────────────────────────────────────────────────────
    // PUBLIC FUNCTIONS - Callable by anyone
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Execute bail - deposit funds into escrow.
     * @dev ACJA S.171(1): As soon as recognizance executed, defendant released.
     *      ACJA S.165(2): Court may require deposit of money/security.
     *      Anyone can deposit bail - family member, lawyer, or the defendant.
     *      The exact amount must be sent. Held by this contract until
     *      the case resolves - eliminating the possibility of bail theft.
     */
    function executeBail(uint256 caseId)
        external
        payable
        nonReentrant
        caseExists(caseId)
        caseOpen(caseId)
    {
        DetaineeRecord storage rec = cases[caseId];

        require(rec.bailStatus == BailStatus.Granted, "BailChain: Bail not yet granted");
        require(msg.value == rec.bailAmount, "BailChain: Incorrect bail amount");

        rec.bailDepositor = msg.sender;
        rec.bailStatus    = BailStatus.Executed;
        rec.status        = CaseStatus.BailPaid;
        totalBailEscrowed += msg.value;

        emit BailExecuted(caseId, msg.sender, msg.value, block.timestamp);
    }

    /**
     * @notice Public violation checker - callable by anyone.
     * @dev A lawyer, journalist, NGO, family member, or human rights
     *      organisation can call this at any time to check and flag
     *      constitutional violations. No role required.
     *      This is the most powerful anti-corruption feature:
     *      no gatekeeper, no bribe possible, no permission needed.
     */
    function checkAndFlagViolation(uint256 caseId)
        external
        caseExists(caseId)
    {
        _checkDetentionViolation(caseId);
    }

    // ─────────────────────────────────────────────────────────
    // INTERNAL - Violation Detection Engine
    // ─────────────────────────────────────────────────────────

    /**
     * @dev The constitutional watchdog.
     *      Checks ALL relevant legal provisions in order of severity.
     *      First violation found is flagged and recorded permanently.
     *      Legal references are stored with each violation.
     */
    function _checkDetentionViolation(uint256 caseId) internal {
        DetaineeRecord storage rec = cases[caseId];

        // Skip if case is closed or already flagged
        if (
            rec.status == CaseStatus.Released   ||
            rec.status == CaseStatus.Discharged ||
            rec.constitutionalViolation
        ) return;

        uint256 elapsed = block.timestamp - rec.arrestTimestamp;
        string memory violationType;
        string memory legalRef;
        bool violated = false;

        // ── CHECK 1 ─────────────────────────────────────────
        // Constitution S.35(3): Informed in writing within 24 hours.
        // Has 24 hours passed without the informedTimestamp being set?
        if (
            rec.informedTimestamp == 0 &&
            elapsed > CONST_S35_3_INFORM
        ) {
            violationType = "Defendant not informed in writing of arrest grounds within 24 hours";
            legalRef      = "Constitution S.35(3)";
            violated      = true;
        }

        // ── CHECK 2 ─────────────────────────────────────────
        // ACJA S.30(1) + Constitution S.35(5)(a):
        // URBAN - No charge AND no bail within 1 day.
        else if (
            rec.location == LocationType.Urban  &&
            rec.chargeTimestamp == 0            &&
            rec.bailStatus == BailStatus.NotApplicable &&
            elapsed > CONST_S35_5A_URBAN
        ) {
            violationType = "Suspect not charged or released on bail within 1 day (urban area)";
            legalRef      = "ACJA S.30(1) + Constitution S.35(5)(a)";
            violated      = true;
        }

        // ── CHECK 3 ─────────────────────────────────────────
        // ACJA S.30(1) + Constitution S.35(5)(b):
        // RURAL - No charge AND no bail within 2 days.
        else if (
            rec.location == LocationType.Rural  &&
            rec.chargeTimestamp == 0            &&
            rec.bailStatus == BailStatus.NotApplicable &&
            elapsed > CONST_S35_5B_RURAL
        ) {
            violationType = "Suspect not charged or released on bail within 2 days (rural area)";
            legalRef      = "ACJA S.30(1) + Constitution S.35(5)(b)";
            violated      = true;
        }

        // ── CHECK 4 ─────────────────────────────────────────
        // ACJA S.296(6): Maximum 3 remand orders exceeded.
        // Total = 3 x 14 days = 42 days. After that: mandatory discharge.
        else if (
            rec.remandCount >= 3 &&
            elapsed > ACJA_S296_MAX_TOTAL_REMAND &&
            rec.chargeTimestamp == 0
        ) {
            violationType = "Maximum remand period (42 days, 3 x 14 days) exceeded without trial";
            legalRef      = "ACJA S.296(6)";
            violated      = true;
        }

        // ── CHECK 5 ─────────────────────────────────────────
        // Constitution S.35(4)(a): Person in custody or denied bail -
        // must be tried within 2 months (60 days) of arrest.
        else if (
            rec.chargeTimestamp > 0 &&
            (rec.bailStatus == BailStatus.Denied ||
             rec.bailStatus == BailStatus.NotApplicable) &&
            elapsed > CONST_S35_4A_CUSTODY_TRIAL
        ) {
            violationType = "Person in custody not tried within 2 months of arrest";
            legalRef      = "Constitution S.35(4)(a)";
            violated      = true;
        }

        // ── CHECK 6 ─────────────────────────────────────────
        // Constitution S.35(4)(b): Person on bail -
        // must be tried within 3 months (90 days) of arrest.
        else if (
            rec.chargeTimestamp > 0 &&
            rec.bailStatus == BailStatus.Executed &&
            elapsed > CONST_S35_4B_BAIL_TRIAL
        ) {
            violationType = "Person on bail not tried within 3 months of arrest";
            legalRef      = "Constitution S.35(4)(b)";
            violated      = true;
        }

        // ── CHECK 7 ─────────────────────────────────────────
        // ACJA S.161(2)(b): Capital offence with extraordinary delay
        // exceeding 1 year. Even capital suspects have rights.
        else if (
            rec.offenceCategory == OffenceCategory.Capital &&
            elapsed > ACJA_S161_CAPITAL_DELAY
        ) {
            violationType = "Capital offence suspect held over 1 year - extraordinary delay";
            legalRef      = "ACJA S.161(2)(b)";
            violated      = true;
        }

        if (violated) {
            rec.constitutionalViolation = true;
            rec.violationDetails        = violationType;
            rec.violationLegalRef       = legalRef;
            rec.violationFlaggedAt      = block.timestamp;
            rec.status                  = CaseStatus.ConstitutionalViolation;
            totalViolations++;

            emit ConstitutionalViolationFlagged(
                caseId, violationType, legalRef, elapsed, block.timestamp
            );
        }
    }

    // ─────────────────────────────────────────────────────────
    // VIEW FUNCTIONS - Read only, no gas cost
    // ─────────────────────────────────────────────────────────

    function getCase(uint256 caseId)
        external view caseExists(caseId)
        returns (DetaineeRecord memory)
    {
        return cases[caseId];
    }

    function getCasesByDefendant(address defendant)
        external view returns (uint256[] memory)
    {
        return defendantCases[defendant];
    }

    function getAllCases() external view returns (uint256[] memory) {
        return allCaseIds;
    }

    function totalCases() external view returns (uint256) {
        return _caseCounter;
    }

    function getDetentionDuration(uint256 caseId)
        external view caseExists(caseId)
        returns (uint256)
    {
        DetaineeRecord memory rec = cases[caseId];
        if (rec.releaseTimestamp > 0) return 0;
        return block.timestamp - rec.arrestTimestamp;
    }

    /**
     * @notice Live constitutional check - calculates current violation status.
     * @dev Returns whether a violation exists RIGHT NOW even if not yet flagged.
     *      Useful for frontend to show real-time countdown timers.
     */
    function isInViolation(uint256 caseId)
        external view caseExists(caseId)
        returns (bool, string memory, string memory)
    {
        DetaineeRecord memory rec = cases[caseId];

        if (rec.constitutionalViolation) {
            return (true, rec.violationDetails, rec.violationLegalRef);
        }

        if (rec.status == CaseStatus.Released || rec.status == CaseStatus.Discharged) {
            return (false, "Case closed", "N/A");
        }

        uint256 elapsed = block.timestamp - rec.arrestTimestamp;

        if (rec.informedTimestamp == 0 && elapsed > CONST_S35_3_INFORM)
            return (true,
                "Not informed in writing within 24 hours",
                "Constitution S.35(3)");

        if (rec.location == LocationType.Urban && rec.chargeTimestamp == 0
            && rec.bailStatus == BailStatus.NotApplicable
            && elapsed > CONST_S35_5A_URBAN)
            return (true,
                "Not charged/bailed within 1 day (urban)",
                "ACJA S.30(1) + Constitution S.35(5)(a)");

        if (rec.location == LocationType.Rural && rec.chargeTimestamp == 0
            && rec.bailStatus == BailStatus.NotApplicable
            && elapsed > CONST_S35_5B_RURAL)
            return (true,
                "Not charged/bailed within 2 days (rural)",
                "ACJA S.30(1) + Constitution S.35(5)(b)");

        if (rec.chargeTimestamp > 0
            && (rec.bailStatus == BailStatus.Denied || rec.bailStatus == BailStatus.NotApplicable)
            && elapsed > CONST_S35_4A_CUSTODY_TRIAL)
            return (true,
                "In custody over 2 months without trial",
                "Constitution S.35(4)(a)");

        if (rec.chargeTimestamp > 0
            && rec.bailStatus == BailStatus.Executed
            && elapsed > CONST_S35_4B_BAIL_TRIAL)
            return (true,
                "On bail over 3 months without trial",
                "Constitution S.35(4)(b)");

        return (false, "No violation detected", "");
    }

    /**
     * @notice Returns time remaining before each constitutional deadline.
     * @dev Frontend uses this to show countdown timers for each right.
     *      Returns 0 if deadline has already passed.
     */
    function getDeadlines(uint256 caseId)
        external view caseExists(caseId)
        returns (
            uint256 informDeadline,      // Constitution S.35(3)
            uint256 chargeDeadline,      // S.35(5)(a) or (b) depending on location
            uint256 trialDeadline        // S.35(4)(a) or (b) depending on bail status
        )
    {
        DetaineeRecord memory rec = cases[caseId];
        uint256 arrestTime = rec.arrestTimestamp;

        informDeadline = _timeRemaining(arrestTime + CONST_S35_3_INFORM);

        if (rec.location == LocationType.Urban) {
            chargeDeadline = _timeRemaining(arrestTime + CONST_S35_5A_URBAN);
        } else {
            chargeDeadline = _timeRemaining(arrestTime + CONST_S35_5B_RURAL);
        }

        if (rec.bailStatus == BailStatus.Executed) {
            trialDeadline = _timeRemaining(arrestTime + CONST_S35_4B_BAIL_TRIAL);
        } else {
            trialDeadline = _timeRemaining(arrestTime + CONST_S35_4A_CUSTODY_TRIAL);
        }
    }

    function _timeRemaining(uint256 deadline) internal view returns (uint256) {
        if (block.timestamp >= deadline) return 0;
        return deadline - block.timestamp;
    }

    function getDashboardStats()
        external view
        returns (
            uint256 _totalCases,
            uint256 _totalViolations,
            uint256 _totalBailEscrowed,
            uint256 _activeCases
        )
    {
        _totalCases        = _caseCounter;
        _totalViolations   = totalViolations;
        _totalBailEscrowed = totalBailEscrowed;

        uint256 active = 0;
        for (uint256 i = 1; i <= _caseCounter; i++) {
            CaseStatus s = cases[i].status;
            if (s != CaseStatus.Released && s != CaseStatus.Discharged) {
                active++;
            }
        }
        _activeCases = active;
    }

    receive() external payable {
        revert("BailChain: Use executeBail() to send funds");
    }
}
