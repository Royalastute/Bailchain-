"use client";

import { useState, useEffect } from "react";
import { useReadContract, useAccount, useWriteContract, useWaitForTransactionReceipt } from "wagmi";
import { BAILCHAIN_ADDRESS, BAILCHAIN_ABI } from "../../contract";

const CASE_STATUS_LABELS = [
  "Arrested",
  "Information Recorded",
  "Charges Informed",
  "Charged",
  "Bail Granted",
  "Bail Paid",
  "Remanded",
  "Released",
  "Discharged",
  "Constitutional Violation",
];

const OFFENCE_CATEGORY_LABELS = [
  "Unknown",
  "Capital Offence (S.161)",
  "Over 3 Years (S.162)",
  "Under 3 Years (S.163)",
];

const LOCATION_LABELS = ["Urban (1 day limit)", "Rural (2 day limit)"];

const BAIL_STATUS_LABELS = [
  "Not Applicable",
  "Denied",
  "Granted",
  "Executed",
  "Discharged",
  "Forfeited",
];

function formatDuration(seconds: number): string {
  if (seconds <= 0) return "0 seconds";
  const days = Math.floor(seconds / 86400);
  const hours = Math.floor((seconds % 86400) / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const parts = [];
  if (days > 0) parts.push(`${days}d`);
  if (hours > 0) parts.push(`${hours}h`);
  if (minutes > 0) parts.push(`${minutes}m`);
  return parts.length > 0 ? parts.join(" ") : "less than 1 minute";
}

export default function PublicTracker() {
  const [mounted, setMounted] = useState(false);
  useEffect(() => {
    setMounted(true);
  }, []);

  const { isConnected } = useAccount();
  const { writeContract, data: depositHash, isPending: depositPending } = useWriteContract();
  const { isLoading: depositConfirming, isSuccess: depositSuccess } = useWaitForTransactionReceipt({ hash: depositHash });

  function handleDepositBail(caseIdToDeposit: bigint, amountInWei: bigint) {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "executeBail",
      args: [caseIdToDeposit],
      value: amountInWei,
    });
  }

  const [searchCaseId, setSearchCaseId] = useState("");
  const [activeCaseId, setActiveCaseId] = useState<bigint | null>(null);

  const { data: caseData, isLoading: caseLoading, refetch: refetchCase } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "getCase",
    args: activeCaseId !== null ? [activeCaseId] : undefined,
    query: { enabled: activeCaseId !== null },
  });

  const { data: violationData, refetch: refetchViolation } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "isInViolation",
    args: activeCaseId !== null ? [activeCaseId] : undefined,
    query: { enabled: activeCaseId !== null },
  });

  const { data: deadlinesData, refetch: refetchDeadlines } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "getDeadlines",
    args: activeCaseId !== null ? [activeCaseId] : undefined,
    query: { enabled: activeCaseId !== null },
  });

  const { data: detentionDuration, refetch: refetchDuration } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "getDetentionDuration",
    args: activeCaseId !== null ? [activeCaseId] : undefined,
    query: { enabled: activeCaseId !== null },
  });

  const { data: dashboardStats } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "getDashboardStats",
  });

  function handleSearch() {
    if (searchCaseId && Number(searchCaseId) > 0) {
      setActiveCaseId(BigInt(searchCaseId));
    }
  }

  function handleRefresh() {
    refetchCase();
    refetchViolation();
    refetchDeadlines();
    refetchDuration();
  }

  if (!mounted) {
    return null;
  }

  const stats = dashboardStats as unknown as bigint[] | undefined;
  const record = caseData as unknown as any;
  const violation = violationData as unknown as [boolean, string, string] | undefined;
  const deadlines = deadlinesData as unknown as bigint[] | undefined;
  const duration = detentionDuration as unknown as bigint | undefined;

  return (
    <main style={pageStyle}>
      <h1 style={titleStyle}>Public Tracker</h1>
      <p style={{ textAlign: "center", color: "#666", fontSize: "13px", marginBottom: "30px" }}>
        No wallet required. Anyone can check any case for constitutional violations.
      </p>

      {/* Dashboard Stats */}
      {stats && (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(140px, 1fr))", gap: "12px", marginBottom: "30px" }}>
          <StatCard label="Total Cases" value={Number(stats[0])} color="#3C3489" bg="#EEEDFE" />
          <StatCard label="Violations" value={Number(stats[1])} color="#791F1F" bg="#FCEBEB" />
          <StatCard label="Active Detainees" value={Number(stats[3])} color="#633806" bg="#FAEEDA" />
        </div>
      )}

      {/* Search */}
      <section style={sectionStyle}>
        <label style={labelStyle}>Search by Case ID</label>
        <div style={{ display: "flex", gap: "10px" }}>
          <input
            style={{ ...inputStyle, flex: 1 }}
            value={searchCaseId}
            onChange={(e) => setSearchCaseId(e.target.value)}
            placeholder="e.g. 1"
            type="number"
          />
          <button style={searchButtonStyle} onClick={handleSearch}>
            Search
          </button>
        </div>
      </section>

      {/* Results */}
      {activeCaseId !== null && (
        <>
          {caseLoading ? (
            <p style={{ textAlign: "center" }}>Loading case data from blockchain...</p>
          ) : record ? (
            <>
              {/* Violation Banner */}
              {violation && violation[0] && (
                <div style={violationBannerStyle}>
                  <div style={{ fontSize: "14px", fontWeight: 700, marginBottom: "4px" }}>
                    CONSTITUTIONAL VIOLATION DETECTED
                  </div>
                  <div style={{ fontSize: "13px", marginBottom: "4px" }}>{violation[1]}</div>
                  <div style={{ fontSize: "12px", fontStyle: "italic" }}>Legal Reference: {violation[2]}</div>
                </div>
              )}

              {/* Case Details */}
              <section style={sectionStyle}>
                <h2 style={sectionTitleStyle}>Case #{record.caseId?.toString()}</h2>

                <DetailRow label="Defendant Name" value={record.defendantName} />
                <DetailRow label="Defendant Wallet" value={record.defendantWallet} mono />
                <DetailRow label="Allegations" value={record.allegations} />
                <DetailRow label="Formal Charges" value={record.formalCharges || "Not yet charged"} />
                <DetailRow label="Offence Category" value={OFFENCE_CATEGORY_LABELS[Number(record.offenceCategory)]} />
                <DetailRow label="Location Type" value={LOCATION_LABELS[Number(record.location)]} />
                <DetailRow label="Police Station" value={record.policeStation} />
                <DetailRow label="Case Status" value={CASE_STATUS_LABELS[Number(record.status)]} highlight />
                <DetailRow label="Bail Status" value={BAIL_STATUS_LABELS[Number(record.bailStatus)]} />
              {Number(record.bailAmount) > 0 && (
                  <DetailRow label="Bail Amount" value={`${Number(record.bailAmount) / 1e18} ETH`} />
                )}

                {Number(record.bailStatus) === 2 && (
                  <div style={{ marginTop: "16px" }}>
                    {!isConnected ? (
                      <p style={{ fontSize: "12px", color: "#666", textAlign: "center" }}>
                        Connect a wallet on the home page to deposit bail for this defendant.
                      </p>
                    ) : (
                      <button
                        style={depositButtonStyle}
                        onClick={() => handleDepositBail(record.caseId, record.bailAmount)}
                        disabled={depositPending || depositConfirming}
                      >
                        {depositPending || depositConfirming
                          ? "Processing..."
                          : `Deposit Bail (${Number(record.bailAmount) / 1e18} ETH)`}
                      </button>
                    )}
                  </div>
                )}

                {depositSuccess && (
                  <div style={{ ...successBoxStyle, marginTop: "12px" }}>
                    Bail deposited successfully! Click "Refresh Case Data" below to update status.
                  </div>
                )}
                {record.bailDenialReason && (
                  <DetailRow label="Bail Denial Reason" value={record.bailDenialReason} />
                )}
                <DetailRow label="Remand Count" value={`${record.remandCount} / 3`} />
                {record.courtName && (
                  <DetailRow label="Court" value={record.courtName} />
                )}
              </section>

              {/* Detention Duration */}
              <section style={sectionStyle}>
                <h2 style={sectionTitleStyle}>Detention Duration</h2>
                <div style={{ fontSize: "24px", fontWeight: 700, textAlign: "center", color: "#4A9E6B" }}>
                  {duration !== undefined ? formatDuration(Number(duration)) : "..."}
                </div>
                <p style={{ fontSize: "12px", color: "#666", textAlign: "center", marginTop: "4px" }}>
                  {Number(duration) === 0 ? "Defendant has been released" : "Time since arrest"}
                </p>
              </section>

              {/* Constitutional Deadlines */}
              {deadlines && Number(record.status) !== 7 && Number(record.status) !== 8 && (
                <section style={sectionStyle}>
                  <h2 style={sectionTitleStyle}>Constitutional Deadlines</h2>
                  <DeadlineRow
                    label="Right to be informed (S.35(3))"
                    seconds={Number(deadlines[0])}
                  />
                  <DeadlineRow
                    label={`Right to charge/bail (${LOCATION_LABELS[Number(record.location)]})`}
                    seconds={Number(deadlines[1])}
                  />
                  <DeadlineRow
                    label="Right to trial"
                    seconds={Number(deadlines[2])}
                  />
                </section>
              )}

              <button style={refreshButtonStyle} onClick={handleRefresh}>
                Refresh Case Data
              </button>
            </>
          ) : (
            <p style={{ textAlign: "center", color: "#A32D2D" }}>Case not found.</p>
          )}
        </>
      )}

      <div style={{ textAlign: "center", marginTop: "30px" }}>
        <a href="/" style={linkStyle}>Back to Home</a>
      </div>
    </main>
  );
}

function StatCard({ label, value, color, bg }: { label: string; value: number; color: string; bg: string }) {
  const style = { background: bg, borderRadius: "12px", padding: "16px", textAlign: "center" as const };
  return (
    <div style={style}>
      <div style={{ fontSize: "22px", fontWeight: 700, color: color }}>{value}</div>
      <div style={{ fontSize: "11px", color: color, marginTop: "4px" }}>{label}</div>
    </div>
  );
}

function DetailRow({ label, value, mono, highlight }: { label: string; value: any; mono?: boolean; highlight?: boolean }) {
  const valueStyle = {
    fontSize: "13px",
    fontWeight: highlight ? 700 : 400,
    color: highlight ? "#4A9E6B" : "#333",
    fontFamily: mono ? "monospace" : "inherit",
    wordBreak: "break-all" as const,
  };
  return (
    <div style={{ display: "flex", justifyContent: "space-between", padding: "8px 0", borderBottom: "1px solid #f0f0f0", gap: "10px" }}>
      <span style={{ fontSize: "12px", color: "#999", flexShrink: 0 }}>{label}</span>
      <span style={valueStyle}>{value}</span>
    </div>
  );
}

function DeadlineRow({ label, seconds }: { label: string; seconds: number }) {
  const expired = seconds === 0;
  return (
    <div style={{ marginBottom: "12px" }}>
      <div style={{ fontSize: "12px", color: "#666", marginBottom: "4px" }}>{label}</div>
      <div style={{ fontSize: "16px", fontWeight: 700, color: expired ? "#A32D2D" : "#27500A" }}>
        {expired ? "DEADLINE PASSED" : formatDuration(seconds) + " remaining"}
      </div>
    </div>
  );
}

const pageStyle = {
  maxWidth: "600px",
  margin: "0 auto",
  padding: "40px 20px",
  fontFamily: "sans-serif",
};

const titleStyle = {
  fontSize: "28px",
  fontWeight: 700,
  textAlign: "center" as const,
  marginBottom: "8px",
};

const sectionStyle = {
  border: "1px solid #ddd",
  borderRadius: "12px",
  padding: "20px",
  marginBottom: "20px",
};

const sectionTitleStyle = {
  fontSize: "16px",
  fontWeight: 600,
  marginBottom: "16px",
};

const labelStyle = {
  display: "block",
  fontSize: "12px",
  color: "#666",
  marginBottom: "4px",
};

const inputStyle = {
  width: "100%",
  padding: "10px",
  borderRadius: "8px",
  border: "1px solid #ccc",
  fontSize: "14px",
  boxSizing: "border-box" as const,
};

const searchButtonStyle = {
  padding: "10px 20px",
  borderRadius: "8px",
  border: "none",
  background: "#4A9E6B",
  color: "white",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
};

const refreshButtonStyle = {
  width: "100%",
  padding: "12px",
  borderRadius: "8px",
  border: "1px solid #4A9E6B",
  background: "white",
  color: "#4A9E6B",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
  marginBottom: "20px",
};

const linkStyle = {
  color: "#4A9E6B",
  textDecoration: "none",
  fontSize: "14px",
};
const depositButtonStyle = {
  width: "100%",
  padding: "12px",
  borderRadius: "8px",
  border: "none",
  background: "#085041",
  color: "white",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
};

const successBoxStyle = {
  background: "#EAF3DE",
  color: "#27500A",
  padding: "12px",
  borderRadius: "8px",
  textAlign: "center" as const,
  fontSize: "13px",
};
const violationBannerStyle = {
  background: "#FCEBEB",
  color: "#791F1F",
  padding: "16px",
  borderRadius: "12px",
  marginBottom: "20px",
  border: "2px solid #A32D2D",
};
