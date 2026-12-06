import Link from "next/link";
import Image from "next/image";
import { GithubIcon, GithubLink } from "@/components/github-icon";

const medications = [
  ["Warfarin", "5 mg", "rose"],
  ["Aspirin", "81 mg", "sun"],
  ["Metformin", "1000 mg", "sky"],
] as const;

export const metadata = { title: "ClinDex | Prescription Safety", description: "Clinical prescription safety scanner." };

export default function HomePage() {
  return <main className="min-h-screen overflow-hidden bg-canvas text-ink">
    <div className="page-grid" aria-hidden="true" />
    <header className="relative z-10 mx-auto flex max-w-7xl items-center justify-between px-5 py-5 sm:px-8">
      <Link href="/" aria-label="ClinDex home"><Image src="/clindex-device-hero-mono.png" alt="ClinDex" width={340} height={183} priority className="h-12 w-auto object-contain sm:h-14" /></Link>
      <div className="flex items-center gap-3"><GithubLink /><Link href="/login" className="device-button device-button-light">Open app</Link></div>
    </header>
    <section className="relative z-10 mx-auto grid max-w-7xl items-center gap-10 px-5 pb-16 pt-8 sm:px-8 lg:grid-cols-[.8fr_1.2fr] lg:py-16">
      <div className="order-2 lg:order-1"><h1 className="max-w-xl text-4xl font-black leading-[.95] sm:text-6xl">Check every prescription.</h1><p className="mt-6 max-w-md text-sm leading-7 text-ink/65 sm:text-base">A clear way to review drug interactions and patient-specific risks before you prescribe.</p><div className="mt-7"><Link href="/login" className="device-button">Start checking <span>&gt;</span></Link></div></div>
      <div className="order-1 lg:order-2"><div className="pokedex-shell mx-auto max-w-[680px]"><div className="pokedex-hinge"><span /><span /><span /></div><div className="pokedex-top"><div className="lens"><i /></div><div className="flex gap-2 pt-2"><b className="indicator red" /><b className="indicator yellow" /><b className="indicator green" /></div></div><div className="pokedex-body"><div className="screen-bezel"><div className="screen-header"><span>Drug Safety Scanner</span><span>Live Scan 001</span></div><div className="screen-content"><div className="flex items-start justify-between border-b border-[#2c443a]/20 pb-3"><div><p className="screen-label">Patient profile</p><h2>Eleanor Vance <span>/ 71F</span></h2></div><b className="screen-status">Needs review</b></div><div className="grid grid-cols-3 py-3 text-center"><div><p className="screen-label">Renal</p><b>eGFR 28</b></div><div className="border-x border-[#2c443a]/20"><p className="screen-label">Alerts</p><b className="text-[#c74038]">02</b></div><div><p className="screen-label">Drugs</p><b>03</b></div></div><div className="space-y-2 border-t border-[#2c443a]/20 py-3">{medications.map(([name,dose,color]) => <div key={name} className="med-row"><i className={`med-dot ${color}`} /><b>{name}</b><span>{dose}</span></div>)}</div><div className="alert-card"><b>Warfarin + Aspirin <span>HIGH</span></b><p>Elevated bleeding risk. Consider gastroprotection and INR monitoring.</p></div><div className="alert-card caution"><b>Metformin + CKD G4 <span>AVOID</span></b><p>eGFR is below the 30 mL/min cutoff. Review alternative therapy.</p></div></div></div><div className="pokedex-controls"><div className="d-pad"><i /></div><div className="control-center"><i /><div><b>A</b><b>B</b></div><p>SELECT <span>START</span></p></div><div className="speaker"><i /><i /><i /><i /><i /></div></div></div><div className="pokedex-foot"><span>Clinical decision support only</span><span>+ live system</span></div></div></div>
    </section>
    <section id="workflow" className="relative z-10 border-y-2 border-ink bg-ink px-5 py-4 text-card"><div className="mx-auto flex max-w-7xl flex-wrap justify-between gap-3 text-xs font-bold uppercase tracking-[.14em]"><span>Interaction intelligence</span><span className="text-[#e6bd43]">Built for deliberate clinical review</span><span>Patient-specific context</span></div></section>
    <section className="relative z-10 mx-auto grid max-w-7xl gap-4 px-5 py-14 sm:grid-cols-3 sm:px-8">{[["01","Scan","Add medications and the patient profile."],["02","Triangulate","ClinDex identifies missing clinical context."],["03","Review","Receive clear risk notes and practical alternatives."]].map(([num,title,body]) => <div key={num} className="border-t-2 border-ink pt-4"><b className="text-xs text-accent">{num}</b><h2 className="mt-3 text-xl font-black">{title}</h2><p className="mt-2 max-w-xs text-sm leading-6 text-ink/65">{body}</p></div>)}</section>
    <section id="author" className="relative z-10 mx-auto max-w-3xl px-5 pb-16 sm:px-8">
      <div className="app-surface p-6 sm:p-8">
        <p className="console-label">The author&rsquo;s note</p>
        <div className="mt-4 space-y-4 text-sm leading-7 text-ink/75 sm:text-base">
          <p>I built ClinDex because checking a prescription meant juggling interaction tables, renal cutoffs and patient history across a handful of tabs &mdash; and the risky combinations were the easiest ones to miss. The data was never the hard part; putting it in front of you at the moment you prescribe was.</p>
          <p>Every alert is meant to explain itself &mdash; which drugs, which patient factor, and what to consider instead &mdash; because a safety tool that can&rsquo;t show its reasoning isn&rsquo;t one you should trust. It&rsquo;s a research and educational capstone, built to support a clinician&rsquo;s judgment, never to replace it.</p>
        </div>
        <p className="mt-6 text-lg font-black">Joanathan</p>
        <div className="mt-3 flex flex-wrap items-center gap-4">
          <a href="https://joanathan.in/" target="_blank" rel="noopener noreferrer" className="text-sm font-bold underline decoration-2 underline-offset-4 hover:text-accent">Read my r&eacute;sum&eacute; &rarr;</a>
          <a href="https://github.com/JoanathanPS/Clindex" target="_blank" rel="noopener noreferrer" className="inline-flex items-center gap-2 text-sm font-bold hover:text-accent"><GithubIcon className="h-4 w-4" />Source on GitHub</a>
        </div>
      </div>
    </section>
  </main>;
}
