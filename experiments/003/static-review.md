# Esperimento 003 — confronto statico

Baseline Main.hx 860 righe; due sessioni isolate, stesso contratto.

| Run | Durata | Righe Main.hx | Δ codice applicativo | Δ test | Righe SidebarDecisions.hx |
|---|---:|---:|---:|---:|---:|
| 01 | 278 s | 836 | +109 | +117 | 133 |
| 02 | 245 s | 826 | +84 | +113 | 118 |

Δ = righe aggiunte meno eliminate (righe fisiche, inclusi vuoti/commenti; escluse documentazione e run-evidence.json). I due run aggiungono 2 righe di documentazione e riportano build e suite superate con Haxe 4.3.7 / Node 24.22.3. Entrambi hanno corretto il checkout iniziale e predisposto Haxe in /tmp.

Entrambi introducono lo stesso confine architetturale: SidebarState → SidebarDecisions → Main; spostano knownIdle, preservano la distinzione runner disponibile/attività verificata e i controlli nativi; usano le decisioni sia nei controlli sia in requestAssignment. Non emergono nuove dipendenze esterne.

- 01 esplicita più operazioni e risultati (canStart, profilesAvailable, running), separa i motivi in funzioni per fase; costruisce hasDirectory/hasPrompt in Main. Più codice ma maggiore segmentazione. Aggiunge 15 righe alla fixture sidebar.
- 02 raccoglie più logica nel costruttore, passa directory/prompt al modello e normalizza lì; Main conserva le verifiche di disponibilità dei profili e running per altri controlli. Aggiunge 4 righe alla fixture sidebar. Il codice applicativo cresce meno, ma la catena dei motivi è meno suddivisa.

Metodo di esplorazione riportato: entrambi usano rg, sed, letture mirate e cat dell'intero Main.hx; non risultano ulteriori interrogazioni Haxe --display/dump per la scoperta nei run. Il conteggio dei comandi non misura le letture effettive né il reasoning effort; i log sono autoreport, con exit code di comandi composti. Haxe è stato usato da entrambi per compilare. Il tempo include setup e test.

Da verificare su esecuzione reale: compilazione e suite su base e candidati, fixture comune per disponibilità, livelli, priorità e azioni effettive (incluso comportamento in combinazioni di stati). Nessuna conclusione causale definitiva con una sola esecuzione per trattamento.

Commit: [01](https://github.com/Spyryto/AI-lab/commit/ab023996bcd60cf7bbcf45135f0116ec8df03c29), [02](https://github.com/Spyryto/AI-lab/commit/ef4d4ac3220856e10c5e2751ffa9e8d56648a268).
