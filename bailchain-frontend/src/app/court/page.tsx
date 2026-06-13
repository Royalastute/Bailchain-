"use client";

import { useState, useEffect } from "react";
import { useAccount, useWriteContract, useWaitForTransactionReceipt } from "wagmi";
import { BAILCHAIN_ADDRESS, BAILCHAIN_ABI } from "../../contract";

export default function CourtDashboard() {
  const { address, isConnected } = useAccount();
  const { writeContract, data: hash, isPending, error: writeError } = useWriteContract();
  const { isLoading: isConfirming, isSuccess } = useWaitForTransactionReceipt({ hash });

  const [mounted, setMounted] = useState(false);
  useEffect(() => {
    setMounted(true);
  }, []);

  useEffect(() => {
    if (writeError) {
      console.log("WRITE ERROR:", writeError);
    }
  }, [writeError]);

  const [caseId, setCaseId] = useState("");
  const [bailAmount, setBailAmount] = useState("");
  const [denyReason, setDenyReason] = useState("");
  const [releaseReason, setReleaseReason] = useState("");
  const [forfeitReason, setForfeitReason] = useState("");
  const [courtName, setCourtName] = useState("");
  const [hearingDays, setHearingDays] = useState("7");

  function handleGrantBail() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "grantBail",
      args: [BigInt(caseId), BigInt(Math.floor(Number(bailAmount) * 1e18))],
    });
  }

  function handleDenyBail() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "denyBail",
      args: [BigInt(caseId), denyReason],
    });
  }

  function handleRemand() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "remandSuspect",
      args: [BigInt(caseId)],
    });
  }

  function handleRelease() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "releaseDefendant",
      args: [BigInt(caseId), releaseReason],
    });
  }

  function handleForfeit() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "forfeitBail",
      args: [BigInt(caseId), forfeitReason],
    });
  }

  function handleScheduleHearing() {
    const futureTimestamp = Math.floor(Date.now() / 1000) + Number(hearingDays) * 24 * 60 * 60;
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "scheduleHearing",
      args: [BigInt(caseId), courtName, BigInt(futureTimestamp)],
    });
  }

  if (!mounted) {
    return null;
  }

  if (!isConnected) {
    return (
      <main style={pageStyle}>
        <h1 style={titleStyle}>Court Dashboard</h1>
        <p style={{ textAlign: "center", color: "#666" }}>
          Please connect your wallet on the home page first.
        </p>
        <div style={{ textAlign: "center", marginTop: "20px" }}>
          <a href="/" style={linkStyle}>Back to Home</a>
        </div>
      </main>
    );
  }

  return (
    <main style={pageStyle}>
      <h1 style={titleStyle}>Court Dashboard</h1>
      <p style={{ textAlign: "center", color: "#666", fontSize: "13px", marginBottom: "30px" }}>
        Connected: {address ? address.slice(0, 6) + "..." + address.slice(-4) : ""}
      </p>

      {/* Case ID input — shared across all actions */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>Select Case</h2>
        <label style={labelStyle}>Case ID</label>
        <input
          style={inputStyle}
          value={caseId}
          onChange={(e) => setCaseId(e.target.value)}
          placeholder="e.g. 1"
          type="number"
        />
      </section>

      {/* Bail Actions */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>Bail Decisions (ACJA S.158-163)</h2>

        <label style={labelStyle}>Bail Amount (ETH)</label>
        <input
          style={inputStyle}
          value={bailAmount}
          onChange={(e) => setBailAmount(e.target.value)}
          placeholder="e.g. 0.01"
          type="number"
          step="0.001"
        />
        <button style={buttonStyle} onClick={handleGrantBail} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Grant Bail"}
        </button>

        <label style={{ ...labelStyle, marginTop: "20px" }}>Denial Reason</label>
        <input
          style={inputStyle}
          value={denyReason}
          onChange={(e) => setDenyReason(e.target.value)}
          placeholder="e.g. ACJA S.161 - Capital offence, flight risk"
        />
        <button style={dangerButtonStyle} onClick={handleDenyBail} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Deny Bail"}
        </button>
      </section>

      {/* Remand */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>Remand (ACJA S.296)</h2>
        <p style={{ fontSize: "12px", color: "#666", marginBottom: "10px" }}>
          Each remand order = 14 days. Maximum 3 orders (42 days total) before mandatory discharge.
        </p>
        <button style={buttonStyle} onClick={handleRemand} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Issue Remand Order"}
        </button>
      </section>

      {/* Schedule Hearing */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>Schedule Hearing</h2>

        <label style={labelStyle}>Court Name</label>
        <input
          style={inputStyle}
          value={courtName}
          onChange={(e) => setCourtName(e.target.value)}
          placeholder="e.g. Lagos State High Court"
        />

        <label style={labelStyle}>Hearing Date (days from now)</label>
        <input
          style={inputStyle}
          value={hearingDays}
          onChange={(e) => setHearingDays(e.target.value)}
          placeholder="e.g. 7"
          type="number"
        />

        <button style={buttonStyle} onClick={handleScheduleHearing} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Schedule Hearing"}
        </button>
      </section>

      {/* Release / Forfeit */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>Conclude Case</h2>

        <label style={labelStyle}>Release Reason</label>
        <input
          style={inputStyle}
          value={releaseReason}
          onChange={(e) => setReleaseReason(e.target.value)}
          placeholder="e.g. Acquitted - no case to answer"
        />
        <button style={successButtonStyle} onClick={handleRelease} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Release Defendant (auto-refunds bail)"}
        </button>

        <label style={{ ...labelStyle, marginTop: "20px" }}>Forfeiture Reason</label>
        <input
          style={inputStyle}
          value={forfeitReason}
          onChange={(e) => setForfeitReason(e.target.value)}
          placeholder="e.g. Defendant absconded - failed to appear"
        />
        <button style={dangerButtonStyle} onClick={handleForfeit} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Forfeit Bail"}
        </button>
      </section>

      {isSuccess && (
        <div style={successBoxStyle}>
          Transaction confirmed! Check the Public Tracker to see the updated case.
        </div>
      )}

      <div style={{ textAlign: "center", marginTop: "30px" }}>
        <a href="/" style={linkStyle}>Back to Home</a>
      </div>
    </main>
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
  marginTop: "12px",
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

const buttonStyle = {
  width: "100%",
  marginTop: "20px",
  padding: "12px",
  borderRadius: "8px",
  border: "none",
  background: "#4A9E6B",
  color: "white",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
};

const dangerButtonStyle = {
  width: "100%",
  marginTop: "20px",
  padding: "12px",
  borderRadius: "8px",
  border: "1px solid #A32D2D",
  background: "white",
  color: "#A32D2D",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
};

const successButtonStyle = {
  width: "100%",
  marginTop: "20px",
  padding: "12px",
  borderRadius: "8px",
  border: "none",
  background: "#27500A",
  color: "white",
  fontWeight: 600,
  fontSize: "14px",
  cursor: "pointer",
};

const linkStyle = {
  color: "#4A9E6B",
  textDecoration: "none",
  fontSize: "14px",
};

const successBoxStyle = {
  background: "#EAF3DE",
  color: "#27500A",
  padding: "12px",
  borderRadius: "8px",
  textAlign: "center" as const,
  fontSize: "13px",
};
