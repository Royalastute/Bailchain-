"use client";

import { useState, useEffect } from "react";
import { useAccount, useWriteContract, useWaitForTransactionReceipt } from "wagmi";
import { BAILCHAIN_ADDRESS, BAILCHAIN_ABI } from "../../contract";

export default function OfficerDashboard() {
  const { address, isConnected } = useAccount();
  const [mounted, setMounted] = useState(false);

  useEffect(() => {
    setMounted(true);
  }, []);
  const { writeContract, data: hash, isPending, error: writeError } = useWriteContract();

  useEffect(() => {
    if (writeError) {
      console.log("WRITE ERROR:", writeError);
    }
  }, [writeError]);
  const { isLoading: isConfirming, isSuccess } = useWaitForTransactionReceipt({ hash });

  const [defendantName, setDefendantName] = useState("");
  const [defendantWallet, setDefendantWallet] = useState("");
  const [allegations, setAllegations] = useState("");
  const [policeStation, setPoliceStation] = useState("");
  const [offenceCategory, setOffenceCategory] = useState("2");
  const [locationType, setLocationType] = useState("0");

  const [caseIdForActions, setCaseIdForActions] = useState("");
  const [formalCharges, setFormalCharges] = useState("");
  const [chargeCategory, setChargeCategory] = useState("2");

  function handleLogArrest() {
    console.log("BUTTON CLICKED - Log Arrest");
    console.log("Values:", { defendantName, defendantWallet, allegations, policeStation, offenceCategory, locationType });
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "logArrest",
      args: [
        defendantName,
        defendantWallet,
        allegations,
        policeStation,
        Number(offenceCategory),
        Number(locationType),
      ],
    });
  }

  function handleConfirmRecorded() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "confirmArrestRecorded",
      args: [BigInt(caseIdForActions)],
    });
  }

  function handleRecordInformed() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "recordDefendantInformed",
      args: [BigInt(caseIdForActions)],
    });
  }

  function handleFileCharges() {
    writeContract({
      address: BAILCHAIN_ADDRESS,
      abi: BAILCHAIN_ABI,
      functionName: "fileCharges",
      args: [BigInt(caseIdForActions), formalCharges, Number(chargeCategory)],
    });
  }

if (!mounted) {
    return null;
  }

  if (!isConnected) {
    return (
      <main style={pageStyle}>
        <h1 style={titleStyle}>Officer Dashboard</h1>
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
      <h1 style={titleStyle}>Officer Dashboard</h1>
      <p style={{ textAlign: "center", color: "#666", fontSize: "13px", marginBottom: "30px" }}>
        Connected: {address ? address.slice(0, 6) + "..." + address.slice(-4) : ""}
      </p>

      {/* SECTION 1: Log Arrest */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>1. Log New Arrest (ACJA S.14)</h2>

        <label style={labelStyle}>Defendant Full Name</label>
        <input style={inputStyle} value={defendantName} onChange={(e) => setDefendantName(e.target.value)} placeholder="e.g. Emeka Okafor" />

        <label style={labelStyle}>Defendant Wallet Address</label>
        <input style={inputStyle} value={defendantWallet} onChange={(e) => setDefendantWallet(e.target.value)} placeholder="0x..." />

        <label style={labelStyle}>Allegations</label>
        <input style={inputStyle} value={allegations} onChange={(e) => setAllegations(e.target.value)} placeholder="e.g. Armed Robbery contrary to S.1 Robbery and Firearms Act" />

        <label style={labelStyle}>Police Station</label>
        <input style={inputStyle} value={policeStation} onChange={(e) => setPoliceStation(e.target.value)} placeholder="e.g. Area F Police Station, Lagos" />

        <label style={labelStyle}>Offence Category (ACJA S.161-163)</label>
        <select style={inputStyle} value={offenceCategory} onChange={(e) => setOffenceCategory(e.target.value)}>
          <option value="1">Capital Offence (S.161)</option>
          <option value="2">Over 3 Years (S.162)</option>
          <option value="3">Under 3 Years (S.163)</option>
        </select>

        <label style={labelStyle}>Location Type (Constitution S.35(5))</label>
        <select style={inputStyle} value={locationType} onChange={(e) => setLocationType(e.target.value)}>
          <option value="0">Urban - Court within 40km (1 day limit)</option>
          <option value="1">Rural - No court within 40km (2 day limit)</option>
        </select>

        <button style={buttonStyle} onClick={handleLogArrest} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "Log Arrest"}
        </button>
      </section>

      {/* SECTION 2: Case Actions */}
      <section style={sectionStyle}>
        <h2 style={sectionTitleStyle}>2. Case Actions</h2>

        <label style={labelStyle}>Case ID</label>
        <input style={inputStyle} value={caseIdForActions} onChange={(e) => setCaseIdForActions(e.target.value)} placeholder="e.g. 1" type="number" />

        <div style={{ display: "flex", gap: "10px", marginTop: "10px", flexWrap: "wrap" }}>
          <button style={smallButtonStyle} onClick={handleConfirmRecorded} disabled={isPending || isConfirming}>
            Confirm Arrest Recorded (ACJA S.15)
          </button>
          <button style={smallButtonStyle} onClick={handleRecordInformed} disabled={isPending || isConfirming}>
            Record Defendant Informed (S.35(3))
          </button>
        </div>

        <label style={{ ...labelStyle, marginTop: "20px" }}>Formal Charges</label>
        <input style={inputStyle} value={formalCharges} onChange={(e) => setFormalCharges(e.target.value)} placeholder="e.g. Armed Robbery - Charge No. LAG/HC/2024/001" />

        <label style={labelStyle}>Charge Category</label>
        <select style={inputStyle} value={chargeCategory} onChange={(e) => setChargeCategory(e.target.value)}>
          <option value="1">Capital Offence (S.161)</option>
          <option value="2">Over 3 Years (S.162)</option>
          <option value="3">Under 3 Years (S.163)</option>
        </select>

        <button style={buttonStyle} onClick={handleFileCharges} disabled={isPending || isConfirming}>
          {isPending || isConfirming ? "Processing..." : "File Formal Charges"}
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

const smallButtonStyle = {
  flex: "1",
  minWidth: "180px",
  padding: "10px",
  borderRadius: "8px",
  border: "1px solid #4A9E6B",
  background: "white",
  color: "#4A9E6B",
  fontWeight: 600,
  fontSize: "12px",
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
