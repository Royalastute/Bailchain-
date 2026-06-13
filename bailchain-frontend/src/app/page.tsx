"use client";

import { useReadContract, useAccount, useConnect, useDisconnect } from "wagmi";
import { useState, useEffect } from "react";
import { BAILCHAIN_ADDRESS, BAILCHAIN_ABI } from "../contract";

const navLinkStyle = {
  padding: "10px 20px",
  borderRadius: "8px",
  border: "1px solid #ddd",
  textDecoration: "none",
  color: "#333",
  fontSize: "14px",
  fontWeight: 500,
};

const statCardStyle = {
  borderRadius: "12px",
  padding: "20px",
  textAlign: "center" as const,
};

export default function Home() {
  const { address, isConnected } = useAccount();
  const { connect, connectors } = useConnect();
  const { disconnect } = useDisconnect();

  const [mounted, setMounted] = useState(false);
  useEffect(() => {
    setMounted(true);
  }, []);

  const { data: stats, isLoading } = useReadContract({
    address: BAILCHAIN_ADDRESS,
    abi: BAILCHAIN_ABI,
    functionName: "getDashboardStats",
  });

  const statsArray = stats as unknown as bigint[] | undefined;

  const totalCases = statsArray ? Number(statsArray[0]) : 0;
  const totalViolations = statsArray ? Number(statsArray[1]) : 0;
  const totalBailEscrowedWei = statsArray ? statsArray[2] : BigInt(0);
  const totalBailEscrowed = Number(totalBailEscrowedWei) / 1e18;
  const activeCases = statsArray ? Number(statsArray[3]) : 0;

  return (
    <main style={{ maxWidth: "900px", margin: "0 auto", padding: "40px 20px", fontFamily: "sans-serif" }}>
      <div style={{ textAlign: "center", marginBottom: "40px" }}>
        <h1 style={{ fontSize: "32px", fontWeight: 700, marginBottom: "8px" }}>
          BailChain
        </h1>
        <p style={{ color: "#666", fontSize: "14px" }}>
          On-Chain Bail Registry and Constitutional Rights Tracker for Nigeria
        </p>
      </div>

      <div style={{ textAlign: "center", marginBottom: "40px" }}>
        {!mounted ? null : isConnected ? (
          <div>
            <p style={{ fontSize: "13px", color: "#666", marginBottom: "8px" }}>
              Connected wallet active
            </p>
            <button
              onClick={() => disconnect()}
              style={{ padding: "8px 20px", borderRadius: "8px", border: "1px solid #ccc", background: "white", cursor: "pointer" }}
            >
              Disconnect
            </button>
          </div>
        ) : (
          <button
            onClick={() => {
              const connector = connectors[0];
              if (connector) {
                connect({ connector: connector });
              }
            }}
            style={{ padding: "10px 24px", borderRadius: "8px", border: "none", background: "#4A9E6B", color: "white", fontWeight: 600, cursor: "pointer" }}
          >
            Connect Wallet
          </button>
        )}
      </div>

      {isLoading ? (
        <p style={{ textAlign: "center" }}>Loading stats from blockchain...</p>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: "16px", marginBottom: "40px" }}>
          <StatCard label="Total Cases" value={totalCases} color="#3C3489" bg="#EEEDFE" />
          <StatCard label="Constitutional Violations" value={totalViolations} color="#791F1F" bg="#FCEBEB" />
          <StatCard label="Active Detainees" value={activeCases} color="#633806" bg="#FAEEDA" />
          <StatCard label="Bail in Escrow (ETH)" value={totalBailEscrowed} color="#085041" bg="#E1F5EE" />
        </div>
      )}

      <div style={{ display: "flex", gap: "12px", justifyContent: "center", flexWrap: "wrap" }}>
        <NavLink href="/officer" label="Officer Dashboard" />
        <NavLink href="/court" label="Court Dashboard" />
        <NavLink href="/tracker" label="Public Tracker" />
      </div>
    </main>
  );
}

function StatCard(props: { label: string; value: number; color: string; bg: string }) {
  const combinedStyle = Object.assign({}, statCardStyle, { background: props.bg });
  return (
    <div style={combinedStyle}>
      <div style={{ fontSize: "28px", fontWeight: 700, color: props.color }}>{props.value}</div>
      <div style={{ fontSize: "12px", color: props.color, marginTop: "4px" }}>{props.label}</div>
    </div>
  );
}

function NavLink(props: { href: string; label: string }) {
  return (
    <a href={props.href} style={navLinkStyle}>
      {props.label}
    </a>
  );
}
