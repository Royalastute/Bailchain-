// SPDX-License-Identifier: MIT
pragma solidity ^0.8.35;

import "forge-std/Test.sol";
import "../src/BailChain.sol";

contract BailChainTest is Test {

    BailChain public bailChain;

    address public admin     = makeAddr("admin");
    address public officer   = makeAddr("officer");
    address public judge     = makeAddr("judge");
    address public defendant = makeAddr("defendant");
    address public surety    = makeAddr("surety");

    string constant DEFENDANT_NAME = "Emeka Okafor";
    string constant ALLEGATIONS    = "Armed Robbery contrary to S.1 Robbery and Firearms Act";
    string constant CHARGES        = "Armed Robbery - Charge No. LAG/HC/2024/001";
    string constant STATION        = "Area F Police Station, Lagos";
    string constant COURT_NAME     = "Lagos State High Court";

    function setUp() public {
        vm.prank(admin);
        bailChain = new BailChain();

        vm.prank(admin);
        bailChain.registerOfficer(officer, "Sgt. Bello Musa", "NPF-2024-001", STATION);

        vm.prank(admin);
        bailChain.registerCourt(judge);

        deal(surety, 10 ether);
    }

    // ── GROUP 1: ROLES ───────────────────────────────────────

    function test_AdminHasDefaultAdminRole() public view {
        assertTrue(bailChain.hasRole(bailChain.DEFAULT_ADMIN_ROLE(), admin));
    }

    function test_OfficerHasOfficerRole() public view {
        assertTrue(bailChain.hasRole(bailChain.OFFICER_ROLE(), officer));
    }

    function test_JudgeHasCourtRole() public view {
        assertTrue(bailChain.hasRole(bailChain.COURT_ROLE(), judge));
    }

    function test_RandomWalletHasNoRole() public {
        address random = makeAddr("random");
        assertFalse(bailChain.hasRole(bailChain.OFFICER_ROLE(), random));
        assertFalse(bailChain.hasRole(bailChain.COURT_ROLE(), random));
    }

    function test_UnregisteredOfficerCannotLogArrest() public {
        address imposter = makeAddr("imposter");
        vm.prank(imposter);
        vm.expectRevert();
        bailChain.logArrest(
            DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears,
            BailChain.LocationType.Urban
        );
    }

    function test_DeactivatedOfficerCannotLogArrest() public {
        vm.prank(admin);
        bailChain.deactivateOfficer(officer);
        vm.prank(officer);
        vm.expectRevert();
        bailChain.logArrest(
            DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears,
            BailChain.LocationType.Urban
        );
    }

    // ── GROUP 2: ARRESTS ─────────────────────────────────────

    function test_OfficerCanLogArrest() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(
            DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears,
            BailChain.LocationType.Urban
        );
        assertEq(caseId, 1);
    }

    function test_ArrestRecordStoredCorrectly() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(
            DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears,
            BailChain.LocationType.Urban
        );
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.defendantName,    DEFENDANT_NAME);
        assertEq(rec.defendantWallet,  defendant);
        assertEq(rec.arrestingOfficer, officer);
        assertEq(uint(rec.status),     uint(BailChain.CaseStatus.Arrested));
        assertEq(uint(rec.location),   uint(BailChain.LocationType.Urban));
    }

    function test_ArrestTimestampCannotBeBackdated() public {
        uint256 timeBefore = block.timestamp;
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(
            DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears,
            BailChain.LocationType.Urban
        );
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.arrestTimestamp, timeBefore);
    }

    function test_TotalCasesIncrementsCorrectly() public {
        assertEq(bailChain.totalCases(), 0);
        vm.prank(officer);
        bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        assertEq(bailChain.totalCases(), 1);
        address def2 = makeAddr("defendant2");
        vm.prank(officer);
        bailChain.logArrest("Tunde Adeleke", def2, "Fraud", STATION,
            BailChain.OffenceCategory.UnderThreeYears, BailChain.LocationType.Urban);
        assertEq(bailChain.totalCases(), 2);
    }

    function test_DefendantCasesIndexedCorrectly() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        uint256[] memory dCases = bailChain.getCasesByDefendant(defendant);
        assertEq(dCases.length, 1);
        assertEq(dCases[0], caseId);
    }

    // ── GROUP 3: CONSTITUTION S.35(3) ───────────────────────

    function test_OfficerCanRecordDefendantInformed() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertTrue(rec.informedTimestamp > 0);
        assertEq(uint(rec.status), uint(BailChain.CaseStatus.ChargesInformed));
    }

    function test_ViolationIfNotInformedWithin24Hours() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.warp(block.timestamp + 25 hours);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertTrue(violated);
    }

    function test_NoViolationIfInformedWithin24Hours() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.warp(block.timestamp + 12 hours);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertFalse(violated);
    }

    // ── GROUP 4: URBAN vs RURAL S.35(5) ─────────────────────

    function test_UrbanViolationAfter1Day() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        vm.warp(block.timestamp + 25 hours);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertTrue(violated);
    }

    function test_RuralNoViolationAt25Hours() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Rural);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        vm.warp(block.timestamp + 25 hours);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertFalse(violated);
    }

    function test_RuralViolationAfter2Days() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Rural);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        vm.warp(block.timestamp + 49 hours);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertTrue(violated);
    }

    // ── GROUP 5: CHARGES ─────────────────────────────────────

    function test_OfficerCanFileCharges() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.prank(officer);
        bailChain.fileCharges(caseId, CHARGES, BailChain.OffenceCategory.OverThreeYears);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(uint(rec.status), uint(BailChain.CaseStatus.Charged));
        assertTrue(rec.chargeTimestamp > 0);
    }

    function test_RandomCannotFileCharges() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        address random = makeAddr("random");
        vm.prank(random);
        vm.expectRevert();
        bailChain.fileCharges(caseId, CHARGES, BailChain.OffenceCategory.OverThreeYears);
    }

    // ── HELPER ───────────────────────────────────────────────

    function _fullSetup() internal returns (uint256) {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.prank(officer);
        bailChain.recordDefendantInformed(caseId);
        vm.prank(officer);
        bailChain.fileCharges(caseId, CHARGES, BailChain.OffenceCategory.OverThreeYears);
        return caseId;
    }

    // ── GROUP 6: BAIL ────────────────────────────────────────

    function test_JudgeCanGrantBail() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.bailAmount, 1 ether);
        assertEq(uint(rec.bailStatus), uint(BailChain.BailStatus.Granted));
    }

    function test_OfficerCannotGrantBail() public {
        uint256 caseId = _fullSetup();
        vm.prank(officer);
        vm.expectRevert();
        bailChain.grantBail(caseId, 1 ether);
    }

    function test_JudgeCanDenyBail() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.denyBail(caseId, "Capital offence - ACJA S.161");
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(uint(rec.bailStatus), uint(BailChain.BailStatus.Denied));
    }

    function test_SuretyCanExecuteBail() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        vm.prank(surety);
        bailChain.executeBail{value: 1 ether}(caseId);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(uint(rec.bailStatus), uint(BailChain.BailStatus.Executed));
        assertEq(rec.bailDepositor, surety);
    }

    function test_WrongBailAmountReverts() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        vm.prank(surety);
        vm.expectRevert();
        bailChain.executeBail{value: 0.5 ether}(caseId);
    }

    function test_BailAutoRefundedOnRelease() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        vm.prank(surety);
        bailChain.executeBail{value: 1 ether}(caseId);
        uint256 before = surety.balance;
        vm.prank(judge);
        bailChain.releaseDefendant(caseId, "Acquitted");
        assertEq(surety.balance - before, 1 ether);
    }

    // ── GROUP 7: REMAND S.296 ────────────────────────────────

    function test_CourtCanRemandSuspect() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.remandSuspect(caseId);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.remandCount, 1);
        assertEq(uint(rec.status), uint(BailChain.CaseStatus.Remanded));
    }

    function test_CanRemandThreeTimes() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge); bailChain.remandSuspect(caseId);
        vm.prank(judge); bailChain.remandSuspect(caseId);
        vm.prank(judge); bailChain.remandSuspect(caseId);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.remandCount, 3);
    }

    function test_FourthRemandReverts() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge); bailChain.remandSuspect(caseId);
        vm.prank(judge); bailChain.remandSuspect(caseId);
        vm.prank(judge); bailChain.remandSuspect(caseId);
        vm.prank(judge);
        vm.expectRevert();
        bailChain.remandSuspect(caseId);
    }

    // ── GROUP 8: S.35(4) TRIAL LIMITS ───────────────────────

    function test_CustodyViolationAfter60Days() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.denyBail(caseId, "Flight risk");
        vm.warp(block.timestamp + 61 days);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertTrue(violated);
    }

    function test_BailViolationAfter90Days() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        vm.prank(surety);
        bailChain.executeBail{value: 1 ether}(caseId);
        vm.warp(block.timestamp + 91 days);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertTrue(violated);
    }

    function test_NoBailViolationBefore90Days() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.grantBail(caseId, 1 ether);
        vm.prank(surety);
        bailChain.executeBail{value: 1 ether}(caseId);
        vm.warp(block.timestamp + 89 days);
        (bool violated, , ) = bailChain.isInViolation(caseId);
        assertFalse(violated);
    }

    // ── GROUP 9: PUBLIC CHECKER ──────────────────────────────

    function test_PublicCanFlagViolation() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.warp(block.timestamp + 25 hours);
        address journalist = makeAddr("journalist");
        vm.prank(journalist);
        bailChain.checkAndFlagViolation(caseId);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertTrue(rec.constitutionalViolation);
        assertEq(uint(rec.status), uint(BailChain.CaseStatus.ConstitutionalViolation));
    }

    function test_TotalViolationsIncrement() public {
        assertEq(bailChain.totalViolations(), 0);
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.warp(block.timestamp + 25 hours);
        bailChain.checkAndFlagViolation(caseId);
        assertEq(bailChain.totalViolations(), 1);
    }

    // ── GROUP 10: EDGE CASES ─────────────────────────────────

    function test_CannotUpdateClosedCase() public {
        uint256 caseId = _fullSetup();
        vm.prank(judge);
        bailChain.releaseDefendant(caseId, "Released");
        vm.prank(officer);
        vm.expectRevert();
        bailChain.fileCharges(caseId, "New charges", BailChain.OffenceCategory.OverThreeYears);
    }

    function test_DirectETHTransferReverts() public {
        vm.expectRevert();
        (bool sent, ) = address(bailChain).call{value: 1 ether}("");
        sent;
    }

    function test_DetentionDurationAccurate() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        vm.warp(block.timestamp + 30 hours);
        assertEq(bailChain.getDetentionDuration(caseId), 30 hours);
    }

    function test_DashboardStatsAccurate() public {
        vm.prank(officer);
        bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        (uint256 total, uint256 violations, , uint256 active) = bailChain.getDashboardStats();
        assertEq(total,      1);
        assertEq(violations, 0);
        assertEq(active,     1);
    }

    function test_HearingCanBeScheduled() public {
        uint256 caseId = _fullSetup();
        uint256 futureDate = block.timestamp + 7 days;
        vm.prank(judge);
        bailChain.scheduleHearing(caseId, COURT_NAME, futureDate);
        BailChain.DetaineeRecord memory rec = bailChain.getCase(caseId);
        assertEq(rec.nextHearingDate, futureDate);
        assertEq(rec.courtName,       COURT_NAME);
    }

    function test_DeadlinesCalculatedCorrectly() public {
        vm.prank(officer);
        uint256 caseId = bailChain.logArrest(DEFENDANT_NAME, defendant, ALLEGATIONS, STATION,
            BailChain.OffenceCategory.OverThreeYears, BailChain.LocationType.Urban);
        (uint256 informDeadline, uint256 chargeDeadline, uint256 trialDeadline)
            = bailChain.getDeadlines(caseId);
        assertEq(informDeadline,  24 hours);
        assertEq(chargeDeadline,  1 days);
        assertEq(trialDeadline,   60 days);
    }
}
